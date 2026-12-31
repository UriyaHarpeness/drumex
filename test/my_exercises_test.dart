import 'package:drumex/library/library_source.dart';
import 'package:drumex/library/tab.dart';
import 'package:drumex/library/user_library.dart';
import 'package:drumex/main.dart';
import 'package:drumex/ui/exercise_editor.dart';
import 'package:drumex/ui/exercise_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _beats = '''
collection: Beats
exercises:
  - id: rock
    title: Rock
    tempo: 90
    tab: |
      hh | xxxxxxxx |
      sn | ..x...x. |
      bd | x...x... |
    variations:
      - replace hh with ride
''';

Future<LibrarySource> _pumpApp(WidgetTester tester, {Size size = const Size(1200, 900)}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final source = LibrarySource.withFiles(() async => {'beats.yaml': _beats}, showcase: false, user: UserLibrary());
  await tester.runAsync(source.load);
  await tester.pumpWidget(DrumexApp(source: source));
  await tester.pumpAndSettle();
  return source;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openRock(WidgetTester tester) async {
  await _tap(tester, find.text('Beats'));
  await _tap(tester, find.text('Rock'));
}

Finder _field(String label) => find.widgetWithText(TextField, label);

void main() {
  test('the starter tab fits every meter', () {
    for (final meter in ['2/4', '3/4', '4/4', '5/4', '6/8', '7/8', '7/8 (2+2+3)', '9/8', '12/8']) {
      final time = parseMeter(meter);
      final p = parseTab(starterTab(time), time: time);
      expect((p.barCount, p.length), (1, time.measureLength), reason: meter);
    }
  });

  testWidgets('trying an example from the help offers nothing to save', (tester) async {
    await _pumpApp(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.f1);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Writing changes'));
    await _tap(tester, find.text('Try it').first);
    expect(find.text('Your changes'), findsOneWidget);
    expect(find.text('Save…'), findsNothing);
  });

  testWidgets('changes are saved as a variation, edited and deleted', (tester) async {
    final source = await _pumpApp(tester);
    await _openRock(tester);
    expect(find.text('Save…'), findsNothing);
    await _tap(tester, find.text('Write your own'));
    await tester.enterText(find.byType(TextField), 'accent hh on beats');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Apply'));
    await _tap(tester, find.text('Save…'));
    await tester.enterText(_field('Name'), 'Replace hh with ride');
    await tester.pumpAndSettle();
    expect(find.text('There is already a variation with this name'), findsOneWidget);
    await tester.enterText(_field('Name'), 'Pulse');
    await tester.pumpAndSettle();
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));

    // It takes the place of the text, and stays picked.
    expect(find.text('Write your own'), findsOneWidget);
    expect(find.text('Pulse'), findsOneWidget);
    ExercisePage page() => tester.widget<ExercisePage>(find.byType(ExercisePage));
    expect(page().exercise.title, 'Rock');
    expect(find.text('1'), findsOneWidget);
    expect(source.library!.exercise('beats/rock')!.variations.last.name, 'Pulse');

    await _tap(tester, find.byTooltip('Edit or delete "Pulse"'));
    await _tap(tester, find.text('Edit variation'));
    await tester.enterText(_field('Name'), 'Loud');
    await tester.pumpAndSettle();
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.text('Loud'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    await _tap(tester, find.byTooltip('Edit or delete "Loud"'));
    await _tap(tester, find.text('Delete variation'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(find.text('Loud'), findsNothing);
    expect(source.user!.isEmpty, isTrue);
  });

  testWidgets('picked variations are saved as an exercise of its own', (tester) async {
    final source = await _pumpApp(tester);
    await _openRock(tester);
    await _tap(tester, find.text('replace hh with ride').first);
    await _tap(tester, find.text('Save…'));
    await tester.enterText(_field('Name'), 'Rock on the ride');
    await tester.pumpAndSettle();
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    final saved = source.library!.exercise('my-exercises/rock-on-the-ride')!;
    expect(saved.pattern().hits.first.instrument, 'ride');
    await _tap(tester, find.text('Open'));
    expect(find.text('Rock on the ride'), findsWidgets);

    await _tap(tester, find.text('Edit'));
    await tester.enterText(_field('Changes to "Rock"'), 'replace hh with cowbell');
    await tester.pumpAndSettle();
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(
      source.library!.exercise('my-exercises/rock-on-the-ride')!.pattern().hits.map((h) => h.instrument),
      contains('cowbell'),
    );
    await _tap(tester, find.text('Delete'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(source.user!.isEmpty, isTrue);
    expect(find.byType(ExercisePage), findsOneWidget);
  });

  testWidgets('an exercise is written, exported, and found on the home page', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final source = await _pumpApp(tester, size: const Size(420, 900));
    await _tap(tester, find.byTooltip('My exercises'));
    await _tap(tester, find.text('Write a new exercise…'));
    bool canSave() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed != null;
    expect(canSave(), isFalse);
    await tester.enterText(_field('Title'), 'Mine');
    await tester.enterText(_field('Tab'), 'hh | xxxxxxxx |\nsnn | ..x...x. |');
    await tester.pumpAndSettle();
    expect(find.textContaining('Line 2: unknown instrument "snn"'), findsOneWidget);
    expect(canSave(), isFalse);
    await tester.enterText(_field('Tab'), 'hh | xxxxxxxx |\nsn | ..x...x. |');
    await tester.pumpAndSettle();
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(source.library!.exercise('my-exercises/mine')!.pattern().hits, hasLength(10));
    expect(find.text('My exercises'), findsWidgets);

    await _tap(tester, find.byTooltip('My exercises'));
    await _tap(tester, find.text('Export my exercises and homework…'));
    await _tap(tester, find.text('Copy'));
    expect(copied, source.user!.toYaml());
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving with unsaved writing asks first', (tester) async {
    await _pumpApp(tester);
    await _tap(tester, find.byTooltip('My exercises'));
    await _tap(tester, find.text('Write a new exercise…'));
    await tester.enterText(_field('Title'), 'Half done');
    await tester.pumpAndSettle();
    await _tap(tester, find.byType(BackButton));
    await _tap(tester, find.text('Keep editing'));
    expect(find.byType(ExerciseEditor), findsOneWidget);
    await _tap(tester, find.byType(BackButton));
    await _tap(tester, find.text('Leave'));
    expect(find.byType(ExerciseEditor), findsNothing);
  });
}
