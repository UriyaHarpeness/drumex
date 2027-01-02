import 'dart:async';
import 'dart:io';

import 'package:drum_notation/drum_notation.dart';
import 'package:drumex/app_settings.dart';
import 'package:drumex/library/library.dart';
import 'package:drumex/library/library_source.dart';
import 'package:drumex/library/pattern.dart';
import 'package:drumex/main.dart';
import 'package:drumex/startup.dart';
import 'package:drumex/ui/exercise_page.dart';
import 'package:drumex/ui/note_info.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Library _library() => Library.parse({
  for (final f in Directory('assets/library').listSync().whereType<File>())
    if (f.path.endsWith('.yaml')) f.uri.pathSegments.last: f.readAsStringSync(),
  'homework.yaml': _homework,
});

const _homework = '''
homework:
  - title: Lesson 2
    items:
      - exercise: grooves/funk
        variations: [No ghosts (learn the frame first)]
        tempo: 70
        note: Frame first.
  - items:
      - exercise: the-new-breed/16
        swap-hands: true
        start: swap sn with rh
        variations:
          -
          - double rh by 1/16
      - exercise: mini-monster/13, 15
''';

final _lib = _library();

Future<void> _pumpApp(WidgetTester tester, {AppSettings? settings}) async {
  tester.view.physicalSize = const Size(800, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(DrumexApp(source: LibrarySource.fixed(_lib), settings: settings));
  await tester.pumpAndSettle();
}

Future<void> _openExercise(WidgetTester tester, String collection, String exercise) async {
  await tester.scrollUntilVisible(find.text(collection), 200, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(find.text(collection));
  await tester.pumpAndSettle();
  await tester.tap(find.text(collection));
  await tester.pumpAndSettle();
  await tester.tap(find.text(exercise));
  await tester.pumpAndSettle();
}

Score _shownScore(WidgetTester tester) => tester.widget<DrumNotationView>(find.byType(DrumNotationView)).score;

void main() {
  testWidgets('home lists homework and collections; an exercise plays with a count-in', (tester) async {
    await _pumpApp(tester);
    expect(find.text('Homework'), findsOneWidget);
    expect(find.text('Lesson 2'), findsOneWidget);
    await _openExercise(tester, 'Grooves', 'Basic rock beat');
    expect(find.byType(DrumNotationView), findsOneWidget);
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Count-in'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.textContaining('Bar 1'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.stop));
    await tester.pump();
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
  });

  testWidgets('a loading screen shows each startup step, then the library', (tester) async {
    final steps = [Completer<void>(), Completer<void>()];
    final startup = Startup([
      StartupStep('Loading the library', () => steps[0].future),
      StartupStep('Preparing sounds', () => steps[1].future),
    ]);
    await tester.pumpWidget(DrumexApp(source: LibrarySource.fixed(_lib), startup: startup));
    expect(find.text('DrumEx'), findsOneWidget);
    expect(find.text('Loading the library'), findsOneWidget);
    expect(startup.progress, 0);
    steps[0].complete();
    await tester.pump();
    expect(find.text('Preparing sounds'), findsOneWidget);
    expect(startup.progress, 0.5);
    steps[1].complete();
    await tester.pumpAndSettle();
    expect(find.byType(StartupScreen), findsNothing);
    expect(find.text('Homework'), findsOneWidget);
  });

  testWidgets('a pinch zooms the notation exactly as much as the zoom setting says', (tester) async {
    Size drawn() =>
        tester.getSize(find.descendant(of: find.byType(DrumNotationView), matching: find.byType(CustomPaint)).first);

    final pinched = AppSettings();
    await _pumpApp(tester, settings: pinched);
    await _openExercise(tester, 'Grooves', 'Basic rock beat');
    final g = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    await g.panZoomStart(tester.getCenter(find.byType(DrumNotationView)));
    await g.panZoomUpdate(tester.getCenter(find.byType(DrumNotationView)), scale: 1.5);
    await g.panZoomEnd();
    await tester.pumpAndSettle();
    expect(pinched.zoom, closeTo(1.5, 1e-9));
    final afterPinch = drawn();

    await tester.pumpWidget(const SizedBox());
    await _pumpApp(tester, settings: AppSettings()..zoom = 1.5);
    await _openExercise(tester, 'Grooves', 'Basic rock beat');
    expect(drawn(), afterPinch);
  });

  testWidgets('variations stack in order and can be removed', (tester) async {
    await _pumpApp(tester);
    await _openExercise(tester, 'Grooves', 'Basic rock beat');
    expect(_shownScore(tester).timeSignature, TimeSignature.fourFour);
    await tester.tap(find.text('In 6/8'));
    await tester.pumpAndSettle();
    expect(_shownScore(tester).timeSignature, const TimeSignature(6, 8));
    await tester.tap(find.text('Ride instead of hi-hat'));
    await tester.pumpAndSettle();
    expect(_shownScore(tester).subtitle, 'In 6/8 · Ride instead of hi-hat');
    await tester.tap(find.text('In 6/8'));
    await tester.pumpAndSettle();
    expect(_shownScore(tester).timeSignature, TimeSignature.fourFour);
    expect(_shownScore(tester).subtitle, 'Ride instead of hi-hat');
  });

  testWidgets('custom changes are checked while typing', (tester) async {
    await _pumpApp(tester);
    await _openExercise(tester, 'Grooves', 'Basic rock beat');
    await tester.tap(find.text('Write your own'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'replase hh with ride');
    await tester.pump();
    expect(find.textContaining('did you mean "replace"'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'time 3/4\nflam sn on 2');
    await tester.pump();
    expect(find.text('Looks good'), findsOneWidget);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(_shownScore(tester).timeSignature, const TimeSignature(3, 4));
    expect(find.text('Your changes'), findsOneWidget);

    // Off, they are kept but do nothing.
    await tester.tap(find.byTooltip('Turn your changes off'));
    await tester.pumpAndSettle();
    expect(_shownScore(tester).timeSignature, TimeSignature.fourFour);
    await tester.tap(find.byTooltip('Turn your changes on'));
    await tester.pumpAndSettle();
    expect(_shownScore(tester).timeSignature, const TimeSignature(3, 4));
    // Applying them from the editor turns them on again.
    await tester.tap(find.byTooltip('Turn your changes off'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Your changes (off)'));
    await tester.pumpAndSettle();
    expect(find.text('time 3/4\nflam sn on 2'), findsWidgets);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.text('Your changes'), findsOneWidget);
    expect(_shownScore(tester).timeSignature, const TimeSignature(3, 4));
  });

  testWidgets('the theme button switches light, dark and system', (tester) async {
    final settings = AppSettings();
    await _pumpApp(tester, settings: settings);
    Brightness brightness() => Theme.of(tester.element(find.byType(Scaffold).first)).brightness;
    expect(settings.themeMode, ThemeMode.system);
    await tester.tap(find.byTooltip('Theme: System (tap to change)'));
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light);
    await tester.tap(find.byTooltip('Theme: Light (tap to change)'));
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.dark);
    await _openExercise(tester, 'Grooves', 'Basic rock beat');
    final view = tester.widget<DrumNotationView>(find.byType(DrumNotationView));
    expect(view.style.backgroundColor, NotationColors.dark.background);
  });

  testWidgets('homework opens with its variations, tempo and note', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.textContaining('No ghosts (learn the frame first)').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Frame first'), findsOneWidget);
    expect(_shownScore(tester).subtitle, 'No ghosts (learn the frame first)');
    expect(find.textContaining('70 bpm'), findsWidgets);
  });

  testWidgets('the homework page names the books, and lists each version with its hands swapped', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('All homework (2)'));
    await tester.pumpAndSettle();
    expect(find.text('The New Breed p. 16 · Mini-Monster Book of Rock Drumming p. 13, 15'), findsOneWidget);
    // A lesson is a line until it is opened.
    expect(find.text('The New Breed, p. 16'), findsNothing);
    await tester.tap(find.textContaining('The New Breed p. 16 ·'));
    await tester.pumpAndSettle();
    expect(find.text('The New Breed, p. 16'), findsOneWidget);
    expect(find.text('Mini-Monster Book of Rock Drumming, p. 13'), findsOneWidget);
    expect(find.text('Basic version'), findsOneWidget);
    expect(find.text('Swapped'), findsNWidgets(2));
    // Only what was found: a page number isn't part of another number, or of another page's entry.
    for (final (query, pages) in [('monster 13', 1), ('monster 3', 0), ('lesson 1 monster', 2), ('#2', 0)]) {
      await tester.enterText(find.byType(TextField), query);
      await tester.pumpAndSettle();
      expect(find.textContaining('Drumming, p.'), findsNWidgets(pages), reason: query);
      expect(find.text('The New Breed, p. 16'), findsNothing, reason: query);
    }
    await tester.enterText(find.byType(TextField), 'chester');
    await tester.pumpAndSettle();
    expect(find.text('Lesson 2'), findsNothing);
    await tester.tap(find.text('Swapped').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<ExercisePage>(find.byType(ExercisePage)).initialCustom,
      'swap sn with rh\ndouble rh by 1/16\nlead left',
    );
  });

  testWidgets('the homework page lists pages, and an exercise links to its homework', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('All homework (2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pages'));
    await tester.pumpAndSettle();
    expect(find.text('In lesson 2'), findsOneWidget);
    expect(find.text('In lesson 1'), findsNWidgets(3));
    await tester.tap(find.textContaining('Page 16'));
    await tester.pumpAndSettle();
    expect(find.text('Lesson 1'), findsOneWidget);
    await tester.tap(find.text('Basic version'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('In 1 homework lesson'));
    await tester.tap(find.text('In 1 homework lesson'));
    await tester.pumpAndSettle();
    expect(find.text('Lesson 1'), findsOneWidget);
  });

  testWidgets('practice sheet changes tempo and click timing', (tester) async {
    final settings = AppSettings();
    await _pumpApp(tester, settings: settings);
    await _openExercise(tester, 'Grooves', 'Basic rock beat');
    await tester.tap(find.byTooltip('Practice settings (P)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('5 bpm slower'));
    await tester.pump();
    expect(find.textContaining('Tempo: 85 bpm'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('Click timing'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.textContaining('in sync'), findsOneWidget);
    final slider = find.byType(Slider).last;
    await tester.drag(slider, const Offset(60, 0));
    await tester.pump();
    expect(settings.syncOffsetMs, greaterThan(0));
  });

  testWidgets('tapping a note explains it in plain words', (tester) async {
    await _pumpApp(tester);
    await _openExercise(tester, 'Grooves', 'Basic rock beat');
    final view = tester.getTopLeft(find.byType(DrumNotationView));
    final size = tester.getSize(find.byType(DrumNotationView));
    final layout = NotationLayouter(
      _shownScore(tester),
      const NotationStyle(showCounts: true, showSticking: true),
    ).layout(width: size.width);
    Future<void> tapColumn(int i) async {
      await tester.tapAt(view + Offset(layout.columns[i].x + 5, layout.systems.first.staffTop + 10));
      await tester.pumpAndSettle();
    }

    String title() => tester.widget<NoteInfoCard>(find.byType(NoteInfoCard)).description.title;

    await tapColumn(2);
    expect(find.text('Hands'), findsOneWidget);
    final first = title();

    await tapColumn(5);
    expect(find.byType(NoteInfoCard), findsOneWidget);
    expect(title(), isNot(first));

    await tester.tap(find.byTooltip('Previous note (←)'));
    await tester.pumpAndSettle();
    for (final key in [LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight]) {
      await tester.sendKeyEvent(key);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(title(), first);

    await tester.tap(find.text('Loop bar 1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bar 1 only'), findsOneWidget);
    expect(find.text('Stop looping bar 1'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(NoteInfoCard), findsNothing);
    expect(find.byType(ExercisePage), findsOneWidget);
  });

  testWidgets('drum set parts can be written on two lines, hands and feet', (tester) async {
    final settings = AppSettings();
    await _pumpApp(tester, settings: settings);
    await _openExercise(tester, 'Grooves', 'Basic rock beat');
    expect(_shownScore(tester).staffLines, 5);
    settings.drumStaff = DrumStaff.twoLines;
    await tester.pumpAndSettle();
    final score = _shownScore(tester);
    expect(score.staffLines, 2);
    expect(score.kit[Drums.snare].staffPosition, 2);
    expect(score.kit[Drums.bass].staffPosition, -3);
  });
}
