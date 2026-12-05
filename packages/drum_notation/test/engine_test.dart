import 'package:drum_notation/drum_notation.dart';
import 'package:drum_notation/samples.dart';
import 'package:drum_notation/src/engine/beaming.dart';
import 'package:drum_notation/src/engine/normalize.dart';
import 'package:flutter_test/flutter_test.dart';

Fraction f(int n, int d) => Fraction(n, d);

List<NItem> voiceOf(Score s, int bar, Voice v) => Normalizer(s).run()[bar].voices[v]!;

String describe(List<NItem> items) => items
    .map((i) => '${i.isRest ? 'r' : 'n'}${i.base.denominator}${'.' * i.dots}${i.tiesForward.isNotEmpty ? '~' : ''}')
    .join(' ');

Score bar(List<VoiceElement> up, {TimeSignature ts = TimeSignature.fourFour, List<VoiceElement> down = const []}) =>
    Score(
      timeSignature: ts,
      measures: [Measure(up: up, down: down)],
    );

NoteEvent sn(Fraction d, {bool tie = false}) => NoteEvent.single(Drums.snare, d, tie: tie);

void main() {
  group('Fraction', () {
    test('arithmetic and normalization', () {
      expect(f(2, 4), f(1, 2));
      expect(f(1, 4) + f(1, 8), f(3, 8));
      expect(f(1, 4) * f(2, 3), f(1, 6));
      expect(f(3, 8).mod(f(1, 4)), f(1, 8));
      expect(Fraction.fromJson('3/16'), f(3, 16));
      expect(Fraction.fromJson([5, 10]), f(1, 2));
    });

    test('representable values', () {
      expect(representable(f(3, 8)), (f(1, 4), 1));
      expect(representable(f(7, 16)), (f(1, 4), 2));
      expect(representable(f(5, 16)), isNull);
      expect(largestRepresentable(f(5, 16)), f(1, 4));
    });
  });

  group('normalize', () {
    test('fills missing time with grouped rests', () {
      expect(describe(voiceOf(bar([sn(f(1, 8))]), 0, Voice.up)), 'n8 r8 r4 r2');
    });

    test('rests in the middle of a 4/4 bar are not merged across the half', () {
      expect(describe(voiceOf(bar([sn(f(1, 4)), Rest(f(1, 2)), sn(f(1, 4))]), 0, Voice.up)), 'n4 r4 r4 n4');
    });

    test('rests within a beat use aligned values', () {
      expect(describe(voiceOf(bar([Rest(f(1, 16)), sn(f(3, 16)), Rest(f(3, 4))]), 0, Voice.up)), 'r16 n8. r4 r2');
    });

    test('non-representable durations become ties', () {
      expect(describe(voiceOf(bar([sn(f(5, 16)), sn(f(11, 16))]), 0, Voice.up)), 'n4~ n16 n8.~ n2');
    });

    test('syncopated notes are split at the beat', () {
      expect(describe(voiceOf(bar([sn(f(1, 8)), sn(f(1, 4)), sn(f(5, 8))]), 0, Voice.up)), 'n8 n8~ n8 n8~ n2');
    });

    test('dotted quarter on the beat is kept', () {
      expect(describe(voiceOf(bar([sn(f(3, 8)), sn(f(1, 8)), sn(f(1, 2))]), 0, Voice.up)), 'n4. n8 n2');
    });

    test('half note on beat 2 of 4/4 is split', () {
      expect(describe(voiceOf(bar([sn(f(1, 4)), sn(f(1, 2)), sn(f(1, 4))]), 0, Voice.up)), 'n4 n4~ n4 n4');
    });

    test('compound meter uses dotted beats', () {
      final s = bar([sn(f(1, 8)), Rest(f(5, 8))], ts: const TimeSignature(6, 8));
      expect(describe(voiceOf(s, 0, Voice.up)), 'n8 r4 r4.');
    });

    test('whole-bar rest', () {
      final items = voiceOf(bar([Rest(f(1, 1))], down: [sn(f(1, 1))]), 0, Voice.up);
      expect(items.single.measureRest, isTrue);
    });

    test('notes overflowing the bar are tied into the next one', () {
      final s = Score(
        measures: [
          Measure(up: [sn(f(3, 4)), sn(f(1, 2))]),
          Measure(up: [sn(f(3, 4))]),
        ],
      );
      final m = Normalizer(s).run();
      expect(describe(m[0].voices[Voice.up]!), 'n2. n4~');
      expect(describe(m[1].voices[Voice.up]!), 'n4 n4~ n2');
      expect(m[1].voices[Voice.up]!.first.isFirstFragment, isFalse);
    });

    test('explicit ties link to the next event', () {
      final s = bar([sn(f(1, 2), tie: true), sn(f(1, 2))]);
      expect(describe(voiceOf(s, 0, Voice.up)), 'n2~ n2');
    });

    test('tuplets produce exact real time', () {
      final s = bar([
        Tuplet(5, 4, [for (var i = 0; i < 5; i++) sn(f(1, 16))]),
        Tuplet(3, 2, [
          sn(f(1, 8)),
          Tuplet(3, 2, [sn(f(1, 16)), sn(f(1, 16)), sn(f(1, 16))]),
          sn(f(1, 8)),
        ]),
      ]);
      final items = voiceOf(s, 0, Voice.up);
      expect(items[1].start, f(1, 20));
      expect(items[5].start, f(1, 4));
      // Nested triplet sixteenths inside an eighth triplet: 1/16 * 2/3 * 2/3.
      expect(items[7].duration, f(1, 36));
      expect(items[7].tuplet!.depth, 1);
      expect(items[7].tuplet!.root, items[5].tuplet);
      expect(items[9].end, f(1, 2));
    });

    test('combined bars are routed to voices', () {
      final s = Score(
        measures: [
          Measure.combined([
            NoteEvent([const Note(Drums.hihat), const Note(Drums.bass)], f(1, 4)),
            NoteEvent([const Note(Drums.hihat)], f(3, 4)),
          ]),
        ],
      );
      final m = Normalizer(s).run()[0];
      expect(describe(m.voices[Voice.up]!), 'n4 n4~ n2');
      expect(describe(m.voices[Voice.down]!), 'n4 r4 r2');
    });

    test('a rest from the beat or its middle takes one dot, others show the subdivision', () {
      String up(List<VoiceElement> e) => describe(voiceOf(bar([...e, Rest(f(3, 4))]), 0, Voice.up));
      expect(up([Rest(f(3, 16)), sn(f(1, 16))]), 'r8. n16 r4 r2');
      expect(up([sn(f(1, 16)), Rest(f(3, 16))]), 'n16 r16 r8 r4 r2');
      expect(up([Rest(f(7, 32)), sn(f(1, 32))]), 'r8 r16. n32 r4 r2');
      expect(up([sn(f(1, 8)), Rest(f(3, 32)), sn(f(1, 32))]), 'n8 r16. n32 r4 r2');
      // Across beats, no dotted quarter rest in simple time.
      expect(describe(voiceOf(bar([Rest(f(3, 8)), sn(f(1, 8)), Rest(f(1, 2))]), 0, Voice.up)), 'r4 r8 n8 r2');
    });

    test('content that does not fit throws', () {
      expect(
        () => Normalizer(
          bar([
            Tuplet(3, 2, [sn(f(1, 2)), sn(f(1, 2)), sn(f(1, 2))]),
            sn(f(1, 2)),
          ]),
        ).run(),
        throwsA(isA<NotationException>()),
      );
    });
  });

  group('beaming', () {
    List<int> groupSizes(Score s, {BeamOptions options = const BeamOptions()}) {
      final m = Normalizer(s).run()[0];
      return [for (final g in computeBeams(m, m.voices[Voice.up]!, null, options)) g.items.length];
    }

    test('sixteenths beam per beat', () {
      expect(groupSizes(bar([for (var i = 0; i < 16; i++) sn(f(1, 16))])), [4, 4, 4, 4]);
    });

    test('rests break beams unless beaming over rests', () {
      final s = bar([sn(f(1, 16)), Rest(f(1, 16)), sn(f(1, 16)), sn(f(1, 16)), Rest(f(3, 4))]);
      expect(groupSizes(s), [2]);
      expect(groupSizes(s, options: const BeamOptions(beamOverRests: true)), [4]);
    });

    test('tuplets beam as a unit', () {
      expect(
        groupSizes(
          bar([
            Tuplet(6, 4, [for (var i = 0; i < 6; i++) sn(f(1, 8))]),
            Rest(f(1, 4)),
          ]),
        ),
        [6],
      );
    });

    test('odd meter grouping', () {
      final s = bar([for (var i = 0; i < 7; i++) sn(f(1, 8))], ts: const TimeSignature(7, 8, grouping: [2, 2, 3]));
      expect(groupSizes(s), [2, 2, 3]);
    });

    test('manual beam control', () {
      final s = bar([
        sn(f(1, 8)),
        sn(f(1, 8)),
        NoteEvent.single(Drums.snare, f(1, 8), beam: BeamControl.join),
        NoteEvent.single(Drums.snare, f(1, 8), beam: BeamControl.breakBefore),
        Rest(f(1, 2)),
      ]);
      expect(groupSizes(s), [3]);
    });
  });

  group('counting', () {
    test('simple and tuplet counts', () {
      const ts = TimeSignature.fourFour;
      const l = CountLabels();
      expect(countFor(ts, f(0, 1), l), '1');
      expect(countFor(ts, f(1, 16), l), 'e');
      expect(countFor(ts, f(3, 8), l), '&');
      expect(countFor(ts, f(1, 4) + f(1, 12), l), 'trip');
      expect(countFor(const TimeSignature(6, 8), f(1, 8), l), '&');
    });
  });

  group('json', () {
    test('round trip of every sample', () {
      for (final entry in sampleScores.entries) {
        final score = entry.value();
        final json = score.toJson();
        final again = Score.fromJson(json).toJson();
        expect(again, json, reason: entry.key);
      }
    });
  });

  group('timeline', () {
    test('tempo changes', () {
      final s = Score(
        tempo: Tempo(120),
        measures: [
          Measure(up: [sn(f(1, 1))]),
          Measure(tempo: Tempo(60), up: [sn(f(1, 1))]),
        ],
      );
      final t = ScoreTimeline(s);
      expect(t.totalSeconds, closeTo(2 + 4, 1e-9));
      expect(t.positionAtSeconds(4), closeTo(1.5, 1e-9));
      expect(t.secondsAt(1.5), closeTo(4, 1e-9));
    });
  });
}
