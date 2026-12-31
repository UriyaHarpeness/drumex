import 'package:drum_notation/drum_notation.dart';
import 'package:drumex/library/library.dart';
import 'package:drumex/library/library_source.dart';
import 'package:drumex/library/version.dart';
import 'package:drumex/main.dart';
import 'package:drumex/practice_log.dart';
import 'package:drumex/ui/practice_history.dart';
import 'package:drumex/ui/transport_bar.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _score = Score(
  tempo: Tempo(120),
  measures: [
    for (var i = 0; i < 2; i++) Measure(up: [for (var b = 0; b < 4; b++) NoteEvent.single(Drums.snare, Dur.quarter)]),
  ],
);

const _yaml = '''
collection: Beats
exercises:
  - id: rock
    title: Rock
    tempo: 120
    tab: |
      hh | xxxxxxxx | xxxxxxxx |
      sn | ..x...x. | ..x...x. |
      bd | x...x... | x.x.x... |
    variations:
      - replace hh with ride
      - name: In 6/8
        do: time 6/8
  - id: page
    title: Page
    items:
      - sn | x... |
      - sn | x... |
''';

Exercise _exercise(String id, {String yaml = _yaml}) =>
    Library.parse({'beats.yaml': yaml}, showcase: false).exercise('beats/$id')!;

void main() {
  group('passes', () {
    List<PracticePass> run(PracticePlan plan, List<double> times) {
      final passes = <PracticePass>[];
      final tracker = PassTracker(passes.add);
      for (final t in times) {
        tracker.update(plan, plan.stateAt(t));
      }
      return passes;
    }

    test('every loop counts, at its own tempo', () {
      final plan = PracticePlan(
        _score,
        const PracticeSettings(loop: true, tempoScale: 0.5, rampStep: 0.5, rampTarget: 1, countInBars: 1),
      );
      final passes = run(plan, [0, 4.1, 12.1, 12.2, 16.1]);
      expect(passes.map((p) => (p.tempoScale, p.seconds.round(), p.whole)), [(0.5, 8, true), (1, 4, true)]);
    });

    test('playing to the end counts once', () {
      final plan = PracticePlan(_score, const PracticeSettings());
      expect(run(plan, [0, 3.9]), isEmpty);
      expect(run(plan, [0, 4.1, 4.2]), hasLength(1));
    });

    test('changing the click does not count the passes again', () {
      final plan = PracticePlan(_score, const PracticeSettings(loop: true));
      final other = plan.withSoundsOf(const PracticeSettings(click: true));
      final passes = <PracticePass>[];
      PassTracker(passes.add)
        ..update(plan, plan.stateAt(8.1))
        ..update(other, other.stateAt(8.2))
        ..update(other, other.stateAt(12.1));
      expect(passes, hasLength(3));
    });

    test('a pass joined midway does not count, and picked bars are not the whole piece', () {
      expect(run(PracticePlan(_score, const PracticeSettings(), startPosition: 0.5), [0, 5]), isEmpty);
      final bar = PracticePlan(_score, const PracticeSettings(fromMeasure: 1, toMeasure: 1));
      expect(run(bar, [0, 2.1]).single.whole, isFalse);
    });
  });

  test('the log keeps the last and fastest tempo, and is remembered', () async {
    SharedPreferences.setMockInitialValues({'practice/broken': 'not json'});
    var now = DateTime(2026, 12, 1, 20);
    final log = PracticeLog(now: () => now);
    await log.load();
    final rock = _exercise('rock');
    final plain = ExerciseVersion(rock);
    final inSix = ExerciseVersion(rock, applied: [rock.variations.last]);
    void play(int bpm, {ExerciseVersion? version, bool whole = true}) =>
        log.record(version ?? plain, bpm: bpm, seconds: 8, whole: whole);
    play(80);
    play(100);
    play(80);
    play(140, whole: false);
    expect(log.entries('beats/rock', '').map((e) => (e.bpm, e.passes)), [(100, 1), (80, 2), (140, 1)]);
    now = DateTime(2026, 12, 2, 9);
    play(90);
    play(70, version: inSix);

    final reloaded = PracticeLog();
    await reloaded.load();
    expect(reloaded.last(plain)!.bpm, 90);
    expect(reloaded.fastest(plain)!.bpm, 100);
    expect(reloaded.versions('beats/rock'), ['', 'In 6/8']);
    expect(reloaded.latest('beats/rock')!.day, DateTime(2026, 12, 2));
    expect(reloaded.latest('beats/other'), isNull);
    reloaded.clear('beats/rock');
    final cleared = PracticeLog();
    await cleared.load();
    expect(cleared.versions('beats/rock'), isEmpty);
  });

  test('homework says the tempo itself, or in its changes', () {
    final lib = Library.parse({
      'beats.yaml': _yaml,
      'homework.yaml': '''
homework:
  - items:
      - {exercise: beats/rock, tempo: 70, variations: [tempo 65]}
      - exercise: beats/rock
        variations:
          - tempo 65
          - |
            swing
            tempo 50%
          - swing
          - do: tempo fast
''',
    }, showcase: false);
    expect(lib.homework.single.items.map((i) => i.practiceTempo), [70, 65, 60, null, null]);
  });

  group('the same notes in other words', () {
    var now = DateTime(2026, 12, 1);
    late PracticeLog log;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      now = DateTime(2026, 12, 1);
      log = PracticeLog(now: () => now);
      await log.load();
    });
    void play(ExerciseVersion v, int bpm) => log.record(v, bpm: bpm, seconds: 8, whole: true);

    test('versions are identified by their notes, not their tempo', () {
      final rock = _exercise('rock');
      String? music(String custom, {int? item, Exercise? of}) =>
          ExerciseVersion(of ?? rock, custom: custom, item: item).music;
      expect(music('replace hh with ride\ntempo 75'), music('replace hh with ride'));
      expect(music('add rd on 8ths\nremove hh'), music('replace hh with ride'));
      expect(music('ghost sn'), isNot(music('')));
      expect(music('swing'), isNot(music('')));
      expect(music('time 2/4'), isNot(music('')));
      expect(music('nonsense'), isNull);
      // Two items may have the same notes and still be different things to practice.
      final page = _exercise('page');
      expect(music('', of: page, item: 0), isNot(music('', of: page, item: 1)));
    });

    test('a version is found again by its name', () {
      final yaml = _yaml.replaceFirst('items:', 'items:${'\n      - sn | x... |' * 9}');
      final page = _exercise('page', yaml: yaml);
      final rock = _exercise('rock');
      for (final v in [
        ExerciseVersion(page, item: 0),
        ExerciseVersion(page, item: 9, custom: 'accent sn\nghost sn on 2'),
        ExerciseVersion(page),
        ExerciseVersion(rock, applied: rock.variations.reversed.toList(), custom: 'accent sn'),
      ]) {
        final found = ExerciseVersion.named(v.exercise, v.name)!;
        expect([found.item, found.applied, found.custom], [v.item, v.applied, v.custom], reason: v.name);
      }
      expect(ExerciseVersion.named(rock, 'Gone'), isNull);
    });

    test('rewritten changes keep their history', () async {
      final rock = _exercise('rock');
      final before = ExerciseVersion(rock, custom: 'add rd on 8ths\nremove hh\ntempo 75');
      final after = ExerciseVersion(rock, custom: 'replace hh with ride');
      play(before, 75);
      expect(log.last(after)!.bpm, 75);
      expect(log.last(ExerciseVersion(rock)), isNull);
      play(after, 75);
      expect(log.entriesOf(after).map((e) => (e.bpm, e.passes)), [(75, 2)]);
      now = DateTime(2026, 12, 2);
      play(before, 90);
      play(ExerciseVersion(rock), 60);
      expect(log.fastest(after)!.bpm, 90);
      expect(log.history(rock, current: after).keys, [after.name, '']);
      expect(log.history(rock).keys, [before.name, '']);
      // Nothing saved was changed.
      expect(log.versions('beats/rock'), [before.name, after.name, '']);
    });

    test('so does a renamed variation, whose old name means nothing', () async {
      final rock = _exercise('rock');
      play(ExerciseVersion(rock, applied: [rock.variations.last]), 80);
      final renamed = _exercise('rock', yaml: _yaml.replaceFirst('name: In 6/8', 'name: Compound'));
      final reloaded = PracticeLog();
      await reloaded.load();
      expect(reloaded.last(ExerciseVersion(renamed, applied: [renamed.variations.last]))!.bpm, 80);
      reloaded.clear('beats/rock');
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
    });
  });

  testWidgets('practicing is logged; bars are picked on the notation; the history opens', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final log = PracticeLog();
    final library = Library.parse({'beats.yaml': _yaml}, showcase: false);
    await tester.pumpWidget(DrumexApp(source: LibrarySource.fixed(library), log: log));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beats'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rock'));
    await tester.pumpAndSettle();
    expect(find.text('History'), findsNothing);

    // Two bars at 120 bpm: a bar of count-in, then 4 seconds each time.
    final layout = tester.widget<DrumNotationView>(find.byType(DrumNotationView)).controller!.layout;
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    for (var i = 0; i < 110; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(log.entries('beats/rock', '').map((e) => (e.bpm, e.passes, e.whole)), [(120, 2, true)]);
    expect(find.text('Last: 120 bpm, today'), findsOneWidget);
    // The history line moves nothing on a wide page, so playing never laid the music out again.
    expect(tester.widget<DrumNotationView>(find.byType(DrumNotationView)).controller!.layout, same(layout));

    final second = layout!.measureBox(1);
    final staff = layout.systems[second.system];
    final view = tester.getTopLeft(find.byType(DrumNotationView));
    final y = view.dy + staff.staffTop + 10;
    await tester.dragFrom(
      Offset(view.dx + second.contentX0 + 10, y),
      Offset(second.x1 - second.contentX0 - 20, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    Finder status(String text) => find.descendant(of: find.byType(TransportBar), matching: find.textContaining(text));
    expect(status('Bar 2 only'), findsOneWidget);
    await tester.tap(find.byTooltip('Play all the bars'));
    await tester.pumpAndSettle();
    expect(status('Bar 2 only'), findsNothing);

    log.record(ExerciseVersion(library.exercise('beats/rock')!), bpm: 90, seconds: 60, whole: true);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Last: 90 bpm, today'));
    await tester.pumpAndSettle();
    expect(status('90 bpm'), findsOneWidget);
    expect(find.text('Fastest: 120 bpm'), findsOneWidget);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('120 bpm × 2, 90 bpm × 1'), findsOneWidget);
    Navigator.of(tester.element(find.byType(PracticeHistorySheet))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('replace hh with ride').first);
    await tester.pumpAndSettle();
    expect(find.text('Not practiced with these variations yet'), findsOneWidget);

    // Record another day and another version, switch between them in the sheet, then clear.
    final rock = library.exercise('beats/rock')!;
    final ride = ExerciseVersion(rock, applied: [rock.variations.first]);
    log.record(ride, bpm: 80, seconds: 45, whole: false);
    await tester.pumpAndSettle();
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('80 bpm × 1 (some bars)'), findsOneWidget);
    await tester.tap(find.text('As written'));
    await tester.pumpAndSettle();
    expect(find.text('120 bpm × 2, 90 bpm × 1'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(PracticeHistorySheet), matching: find.text('Clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Clear'));
    await tester.pumpAndSettle();
    expect(log.versions('beats/rock'), isEmpty);
    expect(find.text('History'), findsNothing);
  });
}
