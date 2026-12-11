import 'dart:async';
import 'dart:io';

import 'package:drum_notation/drum_notation.dart';
import 'package:drumex/app_settings.dart';
import 'package:drumex/library/library.dart';
import 'package:drumex/library/library_source.dart';
import 'package:drumex/main.dart';
import 'package:drumex/startup.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Library _library() => Library.parse({
  for (final f in Directory('assets/library').listSync().whereType<File>())
    if (f.path.endsWith('.yaml')) f.uri.pathSegments.last: f.readAsStringSync(),
});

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
    expect(find.text('Lesson 2 — ghost notes'), findsOneWidget);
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
    await tester.tap(find.text('Ghost-note funk').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Frame first'), findsOneWidget);
    expect(_shownScore(tester).subtitle, 'No ghosts (learn the frame first)');
    expect(find.textContaining('70 bpm'), findsWidgets);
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
    final col = layout.columns[2];
    await tester.tapAt(view + Offset(col.x + 5, layout.systems.first.staffTop + 10));
    await tester.pump();
    expect(find.text('Hands'), findsOneWidget);
  });
}
