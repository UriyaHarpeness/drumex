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

  test('the ramp can stay at each tempo for several loops', () {
    const settings = PracticeSettings(loop: true, tempoScale: 0.5, rampStep: 0.1, rampEvery: 3, rampTarget: 0.65);
    final plan = PracticePlan(_bars(1), settings);
    expect(
      [for (var k = 0; k < 9; k++) plan.scaleOf(k)],
      [
        for (final s in [0.5, 0.6, 0.65]) ...List.filled(3, closeTo(s, 1e-9)),
      ],
    );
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

    test('beats can be accented, soft or off, by time signature', () {
      final p = const ClickPattern()
          .withLevel(TimeSignature.fourFour, 0, BeatLevel.off)
          .withLevel(TimeSignature.fourFour, 1, BeatLevel.accent)
          .withLevel(TimeSignature.fourFour, 3, BeatLevel.soft);
      expect(levels(p), [BeatLevel.accent, BeatLevel.normal, BeatLevel.soft]);
      expect(levels(p, countInBars: 1), [BeatLevel.normal, BeatLevel.accent, BeatLevel.normal, BeatLevel.soft]);
      // The subdivisions of a silent beat still click.
      expect(levels(p, subdivision: 2), hasLength(7));
      expect(p.levelsFor(const TimeSignature(3, 4)).first, BeatLevel.accent);
    });

    group('in 7/8', () {
      const seven = TimeSignature(7, 8);

      /// The clicks of a bar, by the eighth they fall on (from 1).
      Map<double, PracticeClick> clicks(ClickPattern pattern, {int subdivision = 1, int countInBars = 0}) {
        final plan = PracticePlan(
          Score(
            tempo: Tempo(120),
            measures: [
              Measure(timeSignature: seven, up: [NoteEvent.single(Drums.snare, Fraction(7, 8))]),
            ],
          ),
          PracticeSettings(
            click: countInBars == 0,
            countInBars: countInBars,
            clickPattern: pattern,
            clickSubdivision: subdivision,
          ),
        );
        final bar = plan.duration! / (countInBars + 1);
        final list = plan.clicksBetween(0, bar - 1e-6);
        final byEighth = {for (final c in list) (c.time / bar * 7 * 100).round() / 100 + 1: c};
        expect(byEighth, hasLength(list.length), reason: 'no two clicks together');
        return byEighth;
      }

      test('only the beats click by default, and any count can be turned on', () {
        expect(clicks(const ClickPattern()).keys, [1, 3, 5]);
        final p = const ClickPattern().withLevel(seven, 1, BeatLevel.soft).withLevel(seven, 4, BeatLevel.off);
        expect(clicks(p).keys, [1, 2, 3]);
        expect(clicks(p)[2]!.isSubdivision, isFalse);
        // The count-in keeps all its beats.
        expect(clicks(p, countInBars: 1).keys, [1, 2, 3, 5]);
      });

      test('every count can click', () {
        final all = clicks(const ClickPattern(accentFirst: false, everyCount: true));
        expect(all.keys, [1, 2, 3, 4, 5, 6, 7]);
        expect(all.values.map((c) => c.level).toSet(), {BeatLevel.normal});
        expect(all.values.map((c) => c.beat), [1, null, 2, null, 3, null, null]);
      });

      test('counts and subdivisions that fall together click once', () {
        final some = clicks(const ClickPattern(), subdivision: 2);
        expect(some.keys, [1, 2, 3, 4, 5, 6.5]);
        expect(some[2]!.isSubdivision, isTrue);
        final all = clicks(const ClickPattern(everyCount: true), subdivision: 2);
        expect(all.keys, [1, 2, 3, 4, 5, 6, 6.5, 7]);
        expect(all[2]!.isSubdivision, isFalse);
      });

      test('another grouping has its own pattern', () {
        const other = TimeSignature(7, 8, grouping: [3, 2, 2]);
        final p = const ClickPattern().withLevel(seven, 1, BeatLevel.accent);
        expect(p.levelsFor(other), const ClickPattern().levelsFor(other));
      });
    });

    test('a pattern set back to the default is not custom; equality and saving', () {
      const three = TimeSignature(3, 4), seven = TimeSignature(7, 8);
      final p = const ClickPattern(everyCount: true)
          .withLevel(seven, 2, BeatLevel.soft)
          .withLevel(three, 1, BeatLevel.off);
      expect(ClickPattern.decode(p.encode()), p);
      expect(ClickPattern.decode(p.encode()).hashCode, p.hashCode);
      expect(ClickPattern.decode(ClickPattern.even.encode()), ClickPattern.even);
      expect(ClickPattern.decode('first 1+1/4=An? 1+1+1/4=An'), const ClickPattern());
      expect(ClickPattern.decode(''), const ClickPattern());
      final back = p.withLevel(seven, 2, BeatLevel.normal).withLevel(three, 1, BeatLevel.normal);
      expect(back, const ClickPattern(everyCount: true));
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

    test('flams come just before the note; buzz rolls use buzz strokes', () {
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
      // A half-note buzz roll repeats a buzz stroke every 16th (8 strokes).
      final buzzes = notes.where((n) => n.time >= 1).toList();
      expect(buzzes, hasLength(8));
      expect(buzzes.every((n) => n.buzz), isTrue);

      // A short buzzed snare note (16th or 8th) is a single buzz stroke.
      final short = PracticePlan(
        score([NoteEvent.single(Drums.snare, Dur.sixteenth, roll: const Roll.buzz())]),
        const PracticeSettings(playNotes: true),
      ).notesBetween(0, 1);
      expect(short, hasLength(1));
      expect(short.single.buzz, isTrue);
    });
  });
}
