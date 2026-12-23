import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drum_notation/drum_notation.dart';

import 'synth.dart';

/// What the metronome sounds like.
enum ClickTone {
  beep('Beep'),
  wood('Woodblock'),
  cowbell('Cowbell'),
  stick('Sticks');

  final String label;

  const ClickTone(this.label);
}

/// The three pitches of a click: accents higher, subdivisions lower.
enum ClickPitch {
  accent(4 / 3),
  beat(1),
  subdivision(3 / 4);

  final double ratio;

  const ClickPitch(this.ratio);

  static ClickPitch of(PracticeClick click) => switch (click) {
    _ when click.isSubdivision => subdivision,
    PracticeClick(level: BeatLevel.accent) => accent,
    _ => beat,
  };
}

/// How loud [click] is, from 0 to 1.
double clickGain(PracticeClick click) => switch (click.level) {
  BeatLevel.accent => 1,
  BeatLevel.normal => 0.75,
  BeatLevel.soft => 0.4,
  BeatLevel.off => 0,
};

/// A WAV of [tone] at [pitch], at full level.
Uint8List clickWav(ClickTone tone, ClickPitch pitch) {
  final r = pitch.ratio;
  final out = silence(tone == ClickTone.cowbell ? 0.12 : 0.06);
  switch (tone) {
    case ClickTone.beep:
      addModes(out, [(freq: 1320 * r, amp: 1, decay: 0.008)]);
    case ClickTone.wood:
      addModes(out, [(freq: 900 * r, amp: 1, decay: 0.012), (freq: 2270 * r, amp: 0.5, decay: 0.005)]);
    case ClickTone.cowbell:
      addModes(out, [
        (freq: 587 * r, amp: 0.8, decay: 0.025),
        (freq: 845 * r, amp: 1, decay: 0.03),
        (freq: 1990 * r, amp: 0.4, decay: 0.012),
      ]);
    case ClickTone.stick:
      addModes(out, [(freq: 2100 * r, amp: 1, decay: 0.004), (freq: 3400 * r, amp: 0.7, decay: 0.003)]);
      addNoise(out, math.Random(1), decay: 0.002, low: 2500, amp: 0.8);
  }
  finish(out, 0.95);
  return wavFromSamples(out);
}
