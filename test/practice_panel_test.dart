import 'dart:async';

import 'package:drum_notation/drum_notation.dart';
import 'package:drumex/audio/metronome.dart';
import 'package:drumex/library/library.dart';
import 'package:drumex/library/library_source.dart';
import 'package:drumex/main.dart';
import 'package:drumex/practice_panel.dart';
import 'package:drumex/ui/practice_history.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Its sounds are ready when [ready] completes.
class _SlowSound extends SilentClickSound {
  final ready = Completer<void>();

  @override
  Future<void> init() => ready.future;
}

void main() {
  late PracticeSettings settings;

  Future<void> pumpSheet(WidgetTester tester, PracticeSettings initial, {int bars = 4}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    settings = initial;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PracticeSheet(
            settings: initial,
            measureCount: bars,
            tempo: const PracticeTempo(100),
            onChanged: (s) => settings = s,
          ),
        ),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder toggle(String title) => find.widgetWithText(SwitchListTile, title);

  testWidgets('speeding up needs a loop, and says what it will do', (tester) async {
    await pumpSheet(tester, const PracticeSettings());
    expect(tester.widget<SwitchListTile>(toggle('Speed up while looping')).onChanged, isNull);
    await tap(tester, toggle('Loop'));
    await tap(tester, toggle('Speed up while looping'));
    expect(find.text('+4 bpm every loop, up to 120 bpm'), findsOneWidget);
    await tap(tester, find.descendant(of: find.widgetWithText(Row, 'Every').last, matching: find.text('4')));
    expect(find.text('+4 bpm every 4 loops, up to 120 bpm'), findsOneWidget);
    expect(settings.rampEvery, 4);
    expect(settings.rampStep, closeTo(0.04, 1e-9));
    expect(settings.rampTarget, closeTo(1.2, 1e-9));
    await tap(tester, toggle('Speed up while looping'));
    expect(settings.rampStep, 0);
  });

  testWidgets('speeding up from the highest tempo has nowhere to go, and does not fail', (tester) async {
    await pumpSheet(tester, const PracticeSettings(loop: true, tempoScale: PracticeSheet.maxBpm / 100));
    await tap(tester, toggle('Speed up while looping'));
    expect(find.text('+4 bpm every loop, up to ${PracticeSheet.maxBpm} bpm'), findsOneWidget);
    await tap(tester, find.byTooltip('5 bpm faster'));
    expect(settings.tempoScale, PracticeSheet.maxBpm / 100);
    await tap(tester, find.text('Reset').first);
    expect(settings.tempoScale, 1);
  });

  testWidgets('the gap click needs the click, and its bars are chosen', (tester) async {
    await pumpSheet(tester, const PracticeSettings());
    expect(tester.widget<SwitchListTile>(toggle('Gap click')).onChanged, isNull);
    await tap(tester, toggle('Metronome click'));
    await tap(tester, toggle('Gap click'));
    expect(find.text('Click for 2 bars, then silent for 2 bars'), findsOneWidget);
    await tap(tester, find.descendant(of: find.widgetWithText(Row, 'Silent').last, matching: find.text('1')));
    expect(find.text('Click for 2 bars, then silent for 1 bar'), findsOneWidget);
    expect((settings.gapClickBars, settings.gapSilentBars), (2, 1));
  });

  testWidgets('bars are picked with the slider, and a single bar has none', (tester) async {
    await pumpSheet(tester, const PracticeSettings());
    final slider = tester.getRect(find.byType(RangeSlider));
    await tester.dragFrom(Offset(slider.left + 24, slider.center.dy), Offset(slider.width / 3, 0));
    await tester.pumpAndSettle();
    expect((settings.fromMeasure, settings.toMeasure), (1, 3));
    expect(find.text('Bars 2 to 4'), findsOneWidget);
    await tap(tester, find.text('Whole score'));
    expect(settings.hasRange, isFalse);

    await tester.pumpWidget(const SizedBox());
    await pumpSheet(tester, const PracticeSettings(), bars: 1);
    expect(find.byType(RangeSlider), findsNothing);
  });

  testWidgets('the tempo chart draws any days and tempos', (tester) async {
    final day = DateTime(2026, 12, 1);
    for (final points in [
      [(day: day, bpm: 80), (day: day.add(const Duration(days: 9)), bpm: 120)],
      [(day: day, bpm: 100), (day: day.add(const Duration(days: 1)), bpm: 100)],
      [(day: day, bpm: 30), (day: day.add(const Duration(days: 400)), bpm: 260)],
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TempoChart(points: points)),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        find.bySemanticsLabel(RegExp('From ${points.first.bpm} bpm on .* to ${points.last.bpm} bpm on ')),
        findsOneWidget,
      );
    }
  });

  group('while the sounds are getting ready', () {
    final library = Library.parse({
      'beats.yaml': '''
collection: Beats
exercises:
  - id: rock
    title: Rock
    tab: |
      sn | x...x... |
''',
    }, showcase: false);

    Future<_SlowSound> open(WidgetTester tester) async {
      final sound = _SlowSound();
      await tester.pumpWidget(DrumexApp(source: LibrarySource.fixed(library), clickSound: sound));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Beats'));
      await tap(tester, find.text('Rock'));
      return sound;
    }

    testWidgets('pressing play twice starts once', (tester) async {
      final sound = await open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(find.byIcon(Icons.pause), findsNothing);
      sound.ready.complete();
      await tester.pump();
      await tester.pump();
      expect(find.byIcon(Icons.pause), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    });

    testWidgets('leaving the page starts nothing', (tester) async {
      final sound = await open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpWidget(const SizedBox());
      sound.ready.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('a device that never answers leaves it silent, but playing', (tester) async {
      await open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.byIcon(Icons.pause), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    });
  });
}
