import 'package:drum_notation/drum_notation.dart';
import 'package:drumex/library/library.dart';
import 'package:drumex/library/library_source.dart';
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
''';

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
    void play(int bpm, {String version = '', bool whole = true}) =>
        log.record('beats/rock', version, bpm: bpm, seconds: 8, whole: whole);
    play(80);
    play(100);
    play(80);
    play(140, whole: false);
    expect(log.entries('beats/rock', '').map((e) => (e.bpm, e.passes)), [(100, 1), (80, 2), (140, 1)]);
    now = DateTime(2026, 12, 2, 9);
    play(90);
    play(70, version: 'In 6/8');

    final reloaded = PracticeLog();
    await reloaded.load();
    expect(reloaded.last('beats/rock', '')!.bpm, 90);
    expect(reloaded.fastest('beats/rock', '')!.bpm, 100);
    expect(reloaded.versions('beats/rock'), ['', 'In 6/8']);
    expect(reloaded.latest('beats/rock')!.day, DateTime(2026, 12, 2));
    expect(reloaded.latest('beats/other'), isNull);
    reloaded.clear('beats/rock');
    final cleared = PracticeLog();
    await cleared.load();
    expect(cleared.versions('beats/rock'), isEmpty);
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

    log.record('beats/rock', '', bpm: 90, seconds: 60, whole: true);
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
  });
}
