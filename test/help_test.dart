import 'package:drum_notation/drum_notation.dart';
import 'package:drumex/app_settings.dart';
import 'package:drumex/library/demos.dart';
import 'package:drumex/library/library.dart';
import 'package:drumex/library/library_source.dart';
import 'package:drumex/library/variation.dart';
import 'package:drumex/library/version.dart';
import 'package:drumex/main.dart';
import 'package:drumex/practice_log.dart';
import 'package:drumex/ui/exercise_page.dart';
import 'package:drumex/ui/figures.dart';
import 'package:drumex/ui/help_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _files = {
  'lingo.yaml': '''
lingo:
  var 2: add <inst> on 2, 3, and 4 of every 4/16
  135 every 7: add <inst> on 1, 3, and 5 of every 7/16
  7s with 135: |
    repeat 7
    135 every 7 on <inst>
''',
  'beats.yaml': '''
collection: Beats
exercises:
  - id: rock
    title: Rock
    tab: sn | x.x. |
''',
};

final _library = Library.parse(_files, showcase: false);

Future<PracticeLog> _openHelp(WidgetTester tester, {double width = 1000, String tab = 'Writing changes'}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final log = PracticeLog();
  await tester.pumpWidget(DrumexApp(source: LibrarySource.fixed(_library), log: log));
  await tester.pumpAndSettle();
  await tester.sendKeyEvent(LogicalKeyboardKey.f1);
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(Tab, tab));
  await tester.pumpAndSettle();
  return log;
}

Finder get _content => find.descendant(of: find.byType(HelpColumn), matching: find.byType(SingleChildScrollView)).first;

Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pumpAndSettle();
}

void main() {
  test('every example changes the beat it is shown on, on every line', () {
    for (final (:example, syntax: _, meaning: _) in variationReference) {
      final demo = demoFor(example);
      final check = demo.checkCustom(example);
      expect(check.error, isNull, reason: example);
      expect(check.idle, isEmpty, reason: example);
      final before = demo.patterns().single, after = demo.patterns(custom: example).single;
      expect(
        ExerciseVersion.write(after.fitted()) != ExerciseVersion.write(before.fitted()) || after.tempo != before.tempo,
        isTrue,
        reason: example,
      );
    }
  });

  test('a rhythm is shown as short as it can be', () {
    (String, int, String) shown(String source) {
      final p = rhythmOf(Term(name: 'x', source: source), 'sn')!;
      final time = p.bars.first.time;
      return ('${time.beats}/${time.beatValue}', p.barCount, p.hits.map((h) => '${h.time}').join(' '));
    }

    // One group, whatever it is repeated for.
    expect(shown('repeat 7\nremove hh\nadd <inst> on 1, 3, and 5 of every 7/16'), ('7/16', 1, '0 1/8 1/4'));
    // Groups that fit a bar of 4/4 stay in one.
    expect(shown('add <inst> on 2 of every 4/16'), ('4/4', 1, '1/16 5/16 9/16 13/16'));
    // Bars that differ are all shown.
    expect(shown('repeat 2\nadd <inst> on 1 in bar 2').$2, 2);
    // Changes to notes that are there get some notes to change.
    expect(shown('accent <inst> on 1').$3.split(' '), hasLength(16));
    expect(rhythmOf(const Term(name: 'x', source: 'nonsense <inst>'), 'sn'), isNull);
  });

  testWidgets('the search keeps what matches, and the links go to the sections', (tester) async {
    await _openHelp(tester);
    final position = tester
        .state<ScrollableState>(find.descendant(of: _content, matching: find.byType(Scrollable)).first)
        .position;
    final positions = find.descendant(of: _content, matching: find.text('Positions'));
    expect(tester.getTopLeft(positions).dy, greaterThan(900));
    await tester.tap(find.widgetWithText(ActionChip, 'Positions'));
    await tester.pumpAndSettle();
    expect(positions.hitTestable(), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Positions').hitTestable(), findsOneWidget);

    await _search(tester, 'GHOST');
    expect(position.pixels, 0);
    expect(find.text('ghost sn'), findsOneWidget);
    expect(find.text('Hi-Hat'), findsNothing);
    expect(find.widgetWithText(ActionChip, 'Instruments'), findsNothing);
    // Any of an instrument's names finds it, and every word has to match.
    await _search(tester, 'rd');
    expect(find.text('Ride'), findsOneWidget);
    await _search(tester, 'names 135 repeat');
    expect(find.byType(NameFigure), findsOneWidget);
    await _search(tester, 'zzz');
    expect(find.text('Nothing matches "zzz"'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(find.byType(ChangeFigure), findsNWidgets(variationReference.length));
    expect(find.byType(NameFigure), findsNWidgets(3));
  });

  for (final width in [390.0, 1000.0]) {
    testWidgets('an example can be tried, and leaves nothing behind, $width wide', (tester) async {
      final log = await _openHelp(tester, width: width);
      await _search(tester, 'names 7s with');
      await tester.tap(find.text('Try it'));
      await tester.pumpAndSettle();
      final page = tester.widget<ExercisePage>(find.byType(ExercisePage));
      expect(page.initialCustom, '7s with 135 on sn');
      expect(find.text('Your changes'), findsOneWidget);
      // The drums are heard here, though the setting is off and stays off.
      expect(find.byTooltip('Drum sounds on (D)'), findsOneWidget);
      await tester.tap(find.byTooltip('Drum sounds on (D)'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Drum sounds off (D)'), findsOneWidget);
      expect(AppScope.read(tester.element(find.byType(ExercisePage))).playNotes, isFalse);
      expect(tester.widget<DrumNotationView>(find.byType(DrumNotationView)).score.measures, hasLength(7));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      for (var i = 0; i < 260; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byIcon(Icons.pause), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ExercisePage), findsNothing);
      expect(find.byType(HelpPage), findsOneWidget);
      expect(log.versions(page.exercise.fullId), isEmpty);
    });
  }

  testWidgets('the guide opens a topic at a time', (tester) async {
    await _openHelp(tester, tab: 'Guide');
    final point = find.textContaining('starts after a bar of count-in');
    expect(point, findsNothing);
    await tester.tap(find.text('Play along'));
    await tester.pumpAndSettle();
    expect(point, findsOneWidget);
  });
}
