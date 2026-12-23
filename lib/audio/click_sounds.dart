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

  final double beepRatio;

  const ClickPitch(this.beepRatio);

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

/// The recording of [tone] at [pitch], built by tool/build_drum_samples.dart; beeps have none.
String clickAsset(ClickTone tone, ClickPitch pitch) => 'assets/sounds/clicks/${tone.name}_${pitch.name}.flac';

/// A WAV of [ClickTone.beep] at [pitch], at full level.
Uint8List beepWav(ClickPitch pitch) {
  final out = silence(0.06);
  addModes(out, [(freq: 1320 * pitch.beepRatio, amp: 1, decay: 0.008)]);
  finish(out, 0.95);
  return wavFromSamples(out);
}
