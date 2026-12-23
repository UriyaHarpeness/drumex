import 'package:drum_notation/drum_notation.dart';
import 'package:flutter_test/flutter_test.dart';

Score _bars(int n, {double bpm = 120}) => Score(
  tempo: Tempo(bpm),
  measures: [
    for (var i = 0; i < n; i++) Measure(up: [for (var b = 0; b < 4; b++) NoteEvent.single(Drums.snare, Dur.quarter)]),
  ],
);

void main() {
  // At 120 bpm a 4/4 bar lasts 2 seconds and a beat 0.5 seconds.
  test('plays the range once at the written tempo', () {
    final plan = PracticePlan(_bars(3), const PracticeSettings(fromMeasure: 1, toMeasure: 1));
    expect(plan.duration, closeTo(2, 1e-9));
    expect(plan.stateAt(0).position, closeTo(1, 1e-9));
    expect(plan.stateAt(1).position, closeTo(1.5, 1e-9));
    expect(plan.stateAt(2.5).phase, PracticePhase.finished);
  });

  test('tempo scale slows playback down', () {
    final plan = PracticePlan(_bars(1), const PracticeSettings(tempoScale: 0.5));
    expect(plan.duration, closeTo(4, 1e-9));
    expect(plan.stateAt(2).position, closeTo(0.5, 1e-9));
  });

  test('count-in clicks a full bar before the music', () {
    final plan = PracticePlan(_bars(2), const PracticeSettings(countInBars: 1, click: true));
    expect(plan.countInSeconds, closeTo(2, 1e-9));
    final countIn = plan.stateAt(0.6);
    expect(countIn.phase, PracticePhase.countIn);
    expect(countIn.countInBeat, 2);
    expect(countIn.position, 0);
    final clicks = plan.clicksBetween(0, 3);
    expect(clicks.map((c) => c.time), [0, 0.5, 1, 1.5, 2, 2.5]);
    expect(clicks.where((c) => c.countIn), hasLength(4));
    expect(clicks.first.level, BeatLevel.accent);
    expect(clicks[1].level, BeatLevel.normal);
    expect(clicks[4].level, BeatLevel.accent);
    expect(plan.stateAt(3).position, closeTo(0.5, 1e-9));
  });

  test('loops the range and ramps the tempo up to the target', () {
    final plan = PracticePlan(
      _bars(4),
      const PracticeSettings(
        fromMeasure: 1,
        toMeasure: 2,
        loop: true,
        tempoScale: 0.5,
        rampStep: 0.25,
        rampTarget: 0.75,
      ),
    );
    expect(plan.duration, isNull);
    // Pass 0 at half speed: 2 bars take 8 s. Pass 1 at 0.75: 16/3 s. Pass 2 stays at 0.75.
    expect(plan.passStart(1), closeTo(8, 1e-9));
    expect(plan.passStart(2), closeTo(8 + 16 / 3, 1e-9));
    expect(plan.scaleOf(5), 0.75);
    final second = plan.stateAt(9);
    expect(second.loop, 1);
    expect(second.position, closeTo(1 + 0.75 / 2, 1e-9));
    expect(plan.stateAt(14).loop, 2);
  });

  test('a start position inside the range is used for the first pass only', () {
    final plan = PracticePlan(_bars(2), const PracticeSettings(loop: true), startPosition: 1.5);
    expect(plan.stateAt(0).position, closeTo(1.5, 1e-9));
    expect(plan.passStart(1), closeTo(1, 1e-9));
    expect(plan.stateAt(1.5).position, closeTo(0.25, 1e-9));
  });

  test('subdivided clicks and compound meters', () {
    final plan = PracticePlan(_bars(1), const PracticeSettings(click: true, clickSubdivision: 2));
    final clicks = plan.clicksBetween(0, 1);
    expect(clicks.map((c) => c.time), [0, 0.25, 0.5, 0.75]);
    expect(clicks[1].isSubdivision, isTrue);

    final sixEight = Score(
      tempo: Tempo(60, beatUnit: Dur.dotted(Dur.quarter, 1)),
      timeSignature: const TimeSignature(6, 8),
      measures: [
        Measure(up: [for (var i = 0; i < 6; i++) NoteEvent.single(Drums.snare, Dur.eighth)]),
      ],
    );
    final compound = PracticePlan(sixEight, const PracticeSettings(click: true));
    expect(compound.clicksBetween(0, 2).map((c) => c.time), [0, 1]);
  });

  testWidgets('player drives the controller and the click callback', (tester) async {
    final controller = NotationController()..attach(_bars(2));
    final clicks = <PracticeClick>[];
    final player = PracticePlayer(
      vsync: const TestVSync(),
      controller: controller,
      settings: const PracticeSettings(click: true),
      onClick: clicks.add,
      displayLatency: Duration.zero,
    )..score = _bars(2);
    addTearDown(player.dispose);
    player.play();
    expect(player.isPlaying, isTrue);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    await tester.pump(const Duration(milliseconds: 100));
    // 1.1 s minus the 50 ms start delay, at 2 beats per second.
    expect(controller.position, closeTo(0.525, 0.01));
    expect(clicks.length, greaterThanOrEqualTo(2));
    player.pause();
    expect(player.isPlaying, isFalse);
    final paused = controller.position;
    player.seek(1.0);
    expect(controller.position, 1.0);
    expect(paused, isNotNull);
    player.stop();
    expect(controller.position, isNull);
  });

  test('count-in clicks carry their beat number', () {
    final plan = PracticePlan(_bars(1), const PracticeSettings(countInBars: 1, clickSubdivision: 2));
    final clicks = plan.clicksBetween(0, 2);
    expect(clicks.map((c) => c.beat), [1, null, 2, null, 3, null, 4, null]);
  });

  group('click pattern', () {
    List<BeatLevel> levels(ClickPattern pattern, {int countInBars = 0, int subdivision = 1}) => [
      for (final c in PracticePlan(
        _bars(1),
        PracticeSettings(
          click: countInBars == 0,
          countInBars: countInBars,
          clickPattern: pattern,
          clickSubdivision: subdivision,
        ),
      ).clicksBetween(0, 2))
        c.level,
    ];

    test('all beats can sound the same', () {
      expect(levels(ClickPattern.even), List.filled(4, BeatLevel.normal));
      expect(levels(ClickPattern.even, countInBars: 1), List.filled(4, BeatLevel.normal));
    });

    test('beats can be accented, soft or off, by the number of beats in the bar', () {
      final p = const ClickPattern()
          .withLevel(0, 4, BeatLevel.off)
          .withLevel(1, 4, BeatLevel.accent)
          .withLevel(3, 4, BeatLevel.soft);
      expect(levels(p), [BeatLevel.accent, BeatLevel.normal, BeatLevel.soft]);
      expect(levels(p, countInBars: 1), [BeatLevel.normal, BeatLevel.accent, BeatLevel.normal, BeatLevel.soft]);
      // The subdivisions of a silent beat still click.
      expect(levels(p, subdivision: 2), hasLength(7));
      expect(p.levelAt(0, 3), BeatLevel.accent);
    });

    test('a pattern set back to the default is not custom; equality and saving', () {
      final p = const ClickPattern().withLevel(2, 4, BeatLevel.soft).withLevel(1, 3, BeatLevel.off);
      expect(ClickPattern.decode(p.encode()), p);
      expect(ClickPattern.decode(p.encode()).hashCode, p.hashCode);
      expect(ClickPattern.decode(ClickPattern.even.encode()), ClickPattern.even);
      expect(ClickPattern.decode('first An?'), const ClickPattern());
      expect(ClickPattern.decode(''), const ClickPattern());
      final back = p.withLevel(2, 4, BeatLevel.normal).withLevel(1, 3, BeatLevel.normal);
      expect(back, const ClickPattern());
      expect(p == back, isFalse);
    });
  });

  test('the gap click counts bars from the start of playback', () {
    final plan = PracticePlan(
      _bars(6),
      const PracticeSettings(click: true, gapClickBars: 2, gapSilentBars: 1, fromMeasure: 1),
    );
    final bars = {for (final c in plan.clicksBetween(0, 100)) (c.time / 2).floor() + 1};
    // Bar indexes 1 and 2 click, 3 is silent, 4 and 5 click.
    expect(bars, {1, 2, 4, 5});
    expect([for (var m = 1; m < 6; m++) plan.isSilentBar(0, m)], [false, false, true, false, false]);
  });

  test('the gap click carries on through a short loop', () {
    // A one-bar loop, two bars on and two off: passes 0 and 1 click, 2 and 3 are silent, ...
    final plan = PracticePlan(
      _bars(3),
      const PracticeSettings(click: true, loop: true, gapClickBars: 2, gapSilentBars: 2, fromMeasure: 1, toMeasure: 1),
    );
    final passes = {for (final c in plan.clicksBetween(0, 16)) (c.time / 2).floor()};
    expect(passes, {0, 1, 4, 5});
    // Two bars looped, one on and one off: the second bar of every pass is silent.
    final two = PracticePlan(
      _bars(2),
      const PracticeSettings(click: true, loop: true, gapClickBars: 1, gapSilentBars: 1),
    );
    expect({for (final c in two.clicksBetween(0, 8)) (c.time / 2).floor()}, {0, 2});
  });

  group('notes', () {
    Score score(List<VoiceElement> up) => Score(
      tempo: Tempo(120),
      measures: [Measure(up: up)],
    );

    test('are silent unless asked for', () {
      expect(PracticePlan(_bars(1), const PracticeSettings()).notesBetween(0, 10), isEmpty);
    });

    test('accents, ghosts, ties and loops', () {
      final plan = PracticePlan(
        score([
          NoteEvent.single(Drums.snare, Dur.quarter, articulations: {Articulation.accent}),
          NoteEvent.single(Drums.snare, Dur.quarter, modifiers: {NoteModifier.ghost}),
          NoteEvent.single(Drums.snare, Dur.quarter, tie: true),
          NoteEvent.single(Drums.snare, Dur.quarter),
        ]),
        const PracticeSettings(playNotes: true, loop: true),
      );
      final notes = plan.notesBetween(0, 3.9);
      expect(notes.map((n) => n.time), [0, 0.5, 1, 2, 2.5, 3]);
      expect(notes.take(3).map((n) => n.velocity), [1.0, 0.3, 0.75]);
    });

    test('flams come just before the note; buzz rolls are written out', () {
      final plan = PracticePlan(
        score([
          Rest(Dur.quarter),
          NoteEvent.single(Drums.snare, Dur.quarter, grace: GraceNotes.flam()),
          NoteEvent.single(Drums.snare, Dur.half, roll: const Roll.buzz()),
        ]),
        const PracticeSettings(playNotes: true),
      );
      final notes = plan.notesBetween(0, 2);
      expect(notes.first.time, closeTo(0.47, 1e-9));
      expect(notes[1].time, closeTo(0.5, 1e-9));
      // A half note at 120 bpm is 1 second: sixteen 32nds.
      expect(notes.where((n) => n.time >= 1), hasLength(16));
    });
  });
}
