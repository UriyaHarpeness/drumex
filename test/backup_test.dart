import 'dart:convert';

import 'package:drumex/backup.dart';
import 'package:drumex/library/library.dart';
import 'package:drumex/library/library_source.dart';
import 'package:drumex/library/user_library.dart';
import 'package:drumex/library/version.dart';
import 'package:drumex/main.dart';
import 'package:drumex/practice_log.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _beats = '''
collection: Beats
exercises:
  - id: rock
    title: Rock
    tab: |
      sn | x...x... |
''';

final _rock = ExerciseVersion(Library.parse({'beats.yaml': _beats}, showcase: false).exercise('beats/rock')!);

SavedLesson _lesson(String id, String title, {bool older = false}) => SavedLesson(
  id: id,
  title: title,
  date: DateTime(2026, 12, 30),
  entries: const [
    SavedEntry(exercise: 'beats/rock', tempo: 80, versions: [(name: null, changes: 'accent sn')]),
  ],
  older: older,
);

UserLibrary _user() => UserLibrary()
  ..saveExercise(const SavedExercise(id: 'mine', title: 'Mine', tempo: 90, tab: 'sn | x... |'))
  ..saveVariation('beats/rock', (name: 'Loud', source: 'accent sn'))
  ..saveLesson(_lesson('lesson-1', 'First'));

class _Picker extends FileSelectorPlatform {
  final String text;
  _Picker(this.text);

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async => XFile.fromData(utf8.encode(text), name: 'backup.json');
}

void main() {
  var now = DateTime(2026, 12, 1);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 1);
  });

  PracticeLog log() => PracticeLog(now: () => now);
  void play(PracticeLog log, int bpm, {int times = 1}) {
    for (var i = 0; i < times; i++) {
      log.record(_rock, bpm: bpm, seconds: 8, whole: true);
    }
  }

  List<(int, int, int)> played(PracticeLog log) => [
    for (final e in log.entries('beats/rock', '')) (e.day.day, e.bpm, e.passes),
  ];

  test('a new device gets everything, and keeps it', () async {
    final before = log();
    play(before, 80, times: 2);
    now = DateTime(2026, 12, 2);
    play(before, 90);
    final text = Backup.write(_user(), before);

    final user = UserLibrary();
    final after = PracticeLog();
    await user.load();
    await after.load();
    final restored = Backup.restore(text, user, after);
    expect((restored.library.exercises, restored.library.variations, restored.library.lessons), (1, 1, 1));
    expect(restored.practiced, 1);
    expect(restored.library.kept, isEmpty);

    final savedUser = UserLibrary();
    final savedLog = PracticeLog();
    await savedUser.load();
    await savedLog.load();
    expect(Backup.write(savedUser, savedLog), text);
  });

  test('restoring again, or an older backup, changes nothing', () {
    final user = _user();
    final history = log();
    play(history, 80, times: 2);
    final text = Backup.write(user, history);
    expect(Backup.restore(text, user, history).nothing, isTrue);
    play(history, 80);
    play(history, 100);
    expect(Backup.restore(text, user, history).nothing, isTrue);
    expect(played(history), [(1, 80, 3), (1, 100, 1)]);
  });

  test('two devices are joined, without losing or changing what is here', () {
    final here = _user(), there = _user();
    here
      ..saveExercise(const SavedExercise(id: 'mine', title: 'Mine', tempo: 100, tab: 'sn | x... |'))
      ..saveLesson(_lesson('lesson-2', 'Here'))
      ..saveLesson(_lesson('lesson-3', 'Old', older: true));
    there
      ..saveExercise(const SavedExercise(id: 'other', title: 'Other', tab: 'sn | x.x. |'))
      ..saveVariation('beats/rock', (name: 'Loud', source: 'accent sn on 2'), replacing: 'Loud')
      ..saveVariation('beats/rock', (name: 'Soft', source: 'ghost sn'))
      ..saveLesson(_lesson('lesson-2', 'There'));
    final mine = log(), theirs = log();
    now = DateTime(2026, 12, 3);
    play(mine, 90);
    play(theirs, 90, times: 3);
    play(theirs, 120);
    now = DateTime(2026, 12, 5);
    play(mine, 95);
    now = DateTime(2026, 12, 4);
    play(theirs, 70);

    final restored = Backup.restore(Backup.write(there, theirs), here, mine);
    expect((restored.library.exercises, restored.library.variations, restored.library.lessons), (1, 1, 1));
    expect(restored.library.kept, ['Mine', 'Loud (beats/rock)']);
    expect(here.exercise('mine')!.tempo, 100);
    expect(here.lessons.map((l) => l.title), ['Here', 'First', 'There', 'Old']);
    expect(here.lessons.map((l) => l.id).toSet(), hasLength(4));
    expect(played(mine), [(3, 120, 1), (3, 90, 3), (4, 70, 1), (5, 95, 1)]);
  });

  test('a long history keeps its end and its fastest', () {
    final mine = log(), theirs = log();
    now = DateTime(2025);
    play(theirs, 250);
    for (var i = 0; i < 200; i++) {
      now = DateTime(2025, 2, 1 + i);
      play(theirs, 100);
      now = DateTime(2026, 1, 1 + i);
      play(mine, 100);
    }
    final text = Backup.write(UserLibrary(), theirs);
    Backup.restore(text, UserLibrary(), mine);
    final entries = mine.entries('beats/rock', '');
    expect(entries, hasLength(300));
    expect(entries.first.bpm, 250);
    expect(entries.last.day, now);
    expect(Backup.restore(text, UserLibrary(), mine).nothing, isTrue);
  });

  test('a file that is no backup says so and adds nothing', () {
    final good = jsonDecode(Backup.write(_user(), log())) as Map<String, Object?>;
    for (final (text, message) in [
      ('', 'not a DrumEx backup'),
      ('[1]', 'not a DrumEx backup'),
      ('{"format": "other"}', 'not a DrumEx backup'),
      (jsonEncode({...good, 'version': 99}), 'newer version'),
      (jsonEncode({...good, 'library': 3}), 'damaged'),
      (jsonEncode({...good, 'practice': null}), 'damaged'),
      (
        jsonEncode({
          ...good,
          'practice': {
            'beats/rock': {'versions': <Object>[]},
          },
        }),
        'damaged',
      ),
      (
        jsonEncode({
          ...good,
          'practice': {
            'beats/rock': {
              'versions': <String, Object>{},
              'music': {'': 1},
            },
          },
        }),
        'damaged',
      ),
    ]) {
      final user = UserLibrary();
      final history = log();
      expect(
        () => Backup.restore(text, user, history),
        throwsA(isA<FormatException>().having((e) => e.message, 'message', contains(message))),
        reason: text,
      );
      expect(user.isEmpty && history.isEmpty, isTrue);
    }
  });

  testWidgets('a backup is made and restored from the home page', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final picker = FileSelectorPlatform.instance;
    addTearDown(() => FileSelectorPlatform.instance = picker);
    final source = LibrarySource.withFiles(() async => {'beats.yaml': _beats}, showcase: false, user: UserLibrary());
    await tester.runAsync(source.load);
    final history = log();
    await tester.pumpWidget(DrumexApp(source: source, log: history));
    await tester.pumpAndSettle();

    Future<void> choose(String item) async {
      await tester.tap(find.byTooltip('My exercises'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }

    Future<void> close(String button) async {
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
    }

    final other = log();
    play(other, 80);
    FileSelectorPlatform.instance = _Picker(Backup.write(_user(), other));
    await choose('Restore a backup…');
    expect(
      find.text('Added:\n• 1 exercise\n• 1 variation\n• 1 homework lesson\n• practice history of 1 exercise'),
      findsOneWidget,
    );
    await close('OK');
    expect(source.library!.exercise('my-exercises/mine'), isNotNull);
    expect(source.library!.issues, isEmpty);
    expect(find.text('First'), findsWidgets);

    await choose('Restore a backup…');
    expect(find.text('Nothing to restore'), findsOneWidget);
    await close('OK');

    FileSelectorPlatform.instance = _Picker('hello');
    await choose('Restore a backup…');
    expect(find.text('This is not a DrumEx backup.'), findsOneWidget);
    await close('OK');

    await choose('Back up everything…');
    expect(find.text('Back up'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    await close('Close');
    expect(tester.takeException(), isNull);
  });
}
