import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drum_notation/drum_notation.dart';

import 'synth.dart';

/// The drum sounds playback can make, synthesized at startup (no sample files).
enum DrumSound {
  kick,
  snare,
  rimshot,
  crossStick,
  hatClosed,
  hatOpen,
  hatFoot,
  ride,
  rideBell,
  crash,
  china,
  splash,
  tomHigh,
  tomMid,
  tomLow,
  tomFloor,
  cowbell,
  woodblock,
  tambourine,
  clap,
  pad,
}

/// The sound for [instrument] played with [modifiers].
DrumSound drumSoundFor(String instrument, Set<NoteModifier> modifiers) => switch (instrument) {
  Drums.bass || Drums.bass2 => DrumSound.kick,
  Drums.snare when modifiers.contains(NoteModifier.rimshot) => DrumSound.rimshot,
  Drums.snare when modifiers.contains(NoteModifier.crossStick) => DrumSound.crossStick,
  Drums.snare => DrumSound.snare,
  Drums.highTom => DrumSound.tomHigh,
  Drums.midTom => DrumSound.tomMid,
  Drums.lowTom => DrumSound.tomLow,
  Drums.floorTom || Drums.floorTom2 => DrumSound.tomFloor,
  Drums.hihat when modifiers.contains(NoteModifier.open) || modifiers.contains(NoteModifier.halfOpen) =>
    DrumSound.hatOpen,
  Drums.hihat => DrumSound.hatClosed,
  Drums.hihatFoot => DrumSound.hatFoot,
  Drums.hihatFootSplash => DrumSound.hatOpen,
  Drums.ride when modifiers.contains(NoteModifier.bell) => DrumSound.rideBell,
  Drums.ride => DrumSound.ride,
  Drums.rideBell => DrumSound.rideBell,
  Drums.crash || Drums.crash2 => DrumSound.crash,
  Drums.splash => DrumSound.splash,
  Drums.china || Drums.stack => DrumSound.china,
  Drums.cowbell => DrumSound.cowbell,
  Drums.woodblock => DrumSound.woodblock,
  Drums.tambourine => DrumSound.tambourine,
  Drums.clap => DrumSound.clap,
  Drums.rightHand || Drums.leftHand => DrumSound.pad,
  _ => DrumSound.snare,
};

/// The sounds the hi-hat makes; each one cuts off an open hi-hat still ringing.
const hatSounds = {DrumSound.hatClosed, DrumSound.hatOpen, DrumSound.hatFoot};

/// How hard a note is played. Each has its own recordings, since a harder stroke is brighter,
/// not just louder.
enum Touch {
  soft(0.3),
  normal(0.65),
  hard(1);

  /// From 0 (dull) to 1.
  final double brightness;

  const Touch(this.brightness);

  /// The touch for a note's [PracticeNote.velocity].
  static Touch of(double velocity) => switch (velocity) {
    < 0.5 => soft,
    < 0.9 => normal,
    _ => hard,
  };
}

/// Recordings of each sound at each touch, played in turn so repeated notes aren't identical.
const drumTakes = 2;

/// Where [instrument] sits from left (−1) to right (1), as the drummer hears the kit.
double panOf(String instrument) => switch (instrument) {
  Drums.hihat || Drums.hihatFoot || Drums.hihatFootSplash => -0.35,
  Drums.crash || Drums.splash => -0.3,
  Drums.leftHand => -0.2,
  Drums.highTom || Drums.cowbell => -0.15,
  Drums.midTom || Drums.woodblock => 0.05,
  Drums.lowTom || Drums.rightHand => 0.2,
  Drums.tambourine => 0.25,
  Drums.floorTom || Drums.ride || Drums.rideBell => 0.35,
  Drums.floorTom2 || Drums.crash2 || Drums.china || Drums.stack => 0.4,
  _ => 0,
};

/// A WAV of [sound] played with [touch]; [take] picks one of the [drumTakes].
Uint8List drumSoundWav(DrumSound sound, {Touch touch = Touch.normal, int take = 0}) {
  final out = _synth(sound, touch.brightness, math.Random(1000 * sound.index + 10 * touch.index + take));
  finish(out, _level(sound));
  return wavFromSamples(out);
}

/// Peak level of each sound, so cymbals and hi-hats sit under the drums.
double _level(DrumSound sound) => switch (sound) {
  DrumSound.hatFoot => 0.4,
  DrumSound.hatClosed || DrumSound.hatOpen || DrumSound.ride || DrumSound.tambourine => 0.5,
  DrumSound.rideBell || DrumSound.splash || DrumSound.cowbell => 0.55,
  DrumSound.crash || DrumSound.china => 0.6,
  DrumSound.woodblock || DrumSound.crossStick || DrumSound.pad => 0.7,
  _ => 0.9,
};

/// Synthesizes [sound]; [b] is the brightness of the stroke, and [random] differs by take.
Float64List _synth(DrumSound sound, double b, math.Random random) {
  switch (sound) {
    case DrumSound.kick:
      final out = silence(0.6);
      addSweep(out, freq: 50, drop: 60 + 70 * b, dropTime: 0.018, decay: 0.13);
      addSweep(out, freq: 88, drop: 60, dropTime: 0.012, decay: 0.04, amp: 0.35);
      saturate(out, 1 + b);
      // The beater against the head.
      addNoise(out, random, decay: 0.005, low: 1200, high: 5500, amp: 0.35 * b);
      return out;
    case DrumSound.snare:
      return _snare(b, random);
    case DrumSound.rimshot:
      final out = _snare(b, random);
      addModes(out, const [
        (freq: 510, amp: 0.5, decay: 0.035),
        (freq: 1130, amp: 0.45, decay: 0.022),
        (freq: 1760, amp: 0.4, decay: 0.014),
      ]);
      return out;
    case DrumSound.crossStick:
      final out = silence(0.12);
      addModes(out, const [
        (freq: 410, amp: 0.3, decay: 0.012),
        (freq: 1180, amp: 0.8, decay: 0.014),
        (freq: 1910, amp: 0.6, decay: 0.009),
        (freq: 3050, amp: 0.35, decay: 0.005),
      ]);
      addNoise(out, random, decay: 0.003, low: 2000, amp: 0.4 * b);
      return out;
    case DrumSound.hatClosed:
      return _cymbal(sound, b, random, seconds: 0.2, ring: 0.03, wash: 0.022 + 0.014 * b, low: 6000);
    case DrumSound.hatOpen:
      return _cymbal(sound, b, random, seconds: 1.2, ring: 0.3, wash: 0.26, low: 5200);
    case DrumSound.hatFoot:
      // The "chick" of the two cymbals closing: short and lower than a stick.
      return _cymbal(sound, b, random, seconds: 0.12, ring: 0.02, wash: 0.014, low: 3200);
    case DrumSound.ride:
      final out = _cymbal(sound, b, random, seconds: 2.2, ring: 0.7, wash: 0.4, low: 3800, washAmp: 0.35);
      _stickPing(out, random, amp: 0.5 + 0.3 * b);
      return out;
    case DrumSound.rideBell:
      final out = _cymbal(sound, b, random, seconds: 2, ring: 0.5, wash: 0.25, low: 4000, washAmp: 0.2);
      addModes(out, const [
        (freq: 1046, amp: 0.5, decay: 0.4),
        (freq: 1573, amp: 0.45, decay: 0.45),
        (freq: 2480, amp: 0.4, decay: 0.3),
        (freq: 3790, amp: 0.25, decay: 0.2),
      ]);
      _stickPing(out, random, amp: 0.4);
      return out;
    case DrumSound.crash:
      return _cymbal(sound, b, random, seconds: 3, ring: 0.9, wash: 0.6, low: 3000, bloom: 0.006);
    case DrumSound.china:
      return _cymbal(sound, b, random, seconds: 1.8, ring: 0.5, wash: 0.4, low: 2200, bloom: 0.004, washAmp: 0.9);
    case DrumSound.splash:
      return _cymbal(sound, b, random, seconds: 1, ring: 0.3, wash: 0.2, low: 4200, bloom: 0.002);
    case DrumSound.tomHigh:
      return _tom(196, 0.2, b, random);
    case DrumSound.tomMid:
      return _tom(155, 0.23, b, random);
    case DrumSound.tomLow:
      return _tom(120, 0.27, b, random);
    case DrumSound.tomFloor:
      return _tom(84, 0.34, b, random);
    case DrumSound.cowbell:
      final out = silence(0.45);
      addModes(out, const [
        (freq: 562, amp: 0.8, decay: 0.07),
        (freq: 845, amp: 1, decay: 0.09),
        (freq: 1690, amp: 0.35, decay: 0.05),
        (freq: 2540, amp: 0.3, decay: 0.03),
        (freq: 3870, amp: 0.2, decay: 0.015),
      ]);
      addNoise(out, random, decay: 0.002, low: 2500, amp: 0.4 * b);
      return out;
    case DrumSound.woodblock:
      final out = silence(0.15);
      addModes(out, const [
        (freq: 1000, amp: 1, decay: 0.02),
        (freq: 1540, amp: 0.4, decay: 0.012),
        (freq: 2650, amp: 0.35, decay: 0.006),
      ]);
      addNoise(out, random, decay: 0.002, low: 1500, amp: 0.3 * b);
      return out;
    case DrumSound.tambourine:
      // The hit, then the jingles settling.
      final out = _cymbal(sound, b, random, seconds: 0.45, ring: 0.09, wash: 0.05, low: 7000);
      for (final at in const [0.018, 0.041]) {
        addNoise(out, random, decay: 0.03, low: 7500, amp: 0.35, at: at);
      }
      return out;
    case DrumSound.clap:
      // Hands never land together: three quick bursts, then the room.
      final out = silence(0.3);
      for (final at in [0.0, 0.009 + 0.002 * random.nextDouble(), 0.019 + 0.002 * random.nextDouble()]) {
        addNoise(out, random, decay: 0.004, low: 900, high: 5000, at: at);
      }
      addNoise(out, random, decay: 0.045, low: 1000, high: 4500, amp: 0.6, at: 0.02);
      return out;
    case DrumSound.pad:
      final out = silence(0.12);
      addSweep(out, freq: 260, drop: 120, dropTime: 0.006, decay: 0.014, amp: 0.8);
      addModes(out, const [(freq: 1450, amp: 0.3, decay: 0.006)]);
      addNoise(out, random, decay: 0.004, low: 1500, high: 8000, amp: 0.5 * b);
      return out;
  }
}

/// The two lowest modes of the shell, the wires rattling under it, and the stick.
Float64List _snare(double b, math.Random random) {
  final out = silence(0.4);
  addSweep(out, freq: 184, drop: 45 * b, dropTime: 0.012, decay: 0.055, amp: 0.6);
  addSweep(out, freq: 331, drop: 50 * b, dropTime: 0.01, decay: 0.035, amp: 0.35);
  // Quiet strokes leave the wires darker and shorter.
  addNoise(out, random, decay: 0.05 + 0.04 * b, low: 1500, high: 5000 + 6000 * b, amp: 0.75, attack: 0.001);
  addNoise(out, random, decay: 0.004, low: 2500, amp: 0.7 * b);
  return out;
}

/// A tom tuned to [freq]: the overtones of a round head over a falling fundamental.
Float64List _tom(double freq, double decay, double b, math.Random random) {
  final out = silence(5 * decay);
  addSweep(out, freq: freq, drop: freq * (0.1 + 0.25 * b), dropTime: 0.03, decay: decay);
  addModes(out, [
    (freq: freq * 1.59, amp: 0.3 * b, decay: decay * 0.4),
    (freq: freq * 2.14, amp: 0.2 * b, decay: decay * 0.25),
    (freq: freq * 2.65, amp: 0.12 * b, decay: decay * 0.15),
  ]);
  addNoise(out, random, decay: 0.006, low: 700, high: 5000, amp: 0.3 * b);
  return out;
}

/// A cymbal: many unrelated partials ringing, the high ones dying first, under a wash of noise.
///
/// [ring] and [wash] are the decays of the two, [low] cuts what is below it, and [bloom] is how
/// long the wash takes to open up.
Float64List _cymbal(
  DrumSound sound,
  double b,
  math.Random random, {
  required double seconds,
  required double ring,
  required double wash,
  required double low,
  double bloom = 0.0005,
  double washAmp = 0.6,
}) {
  const partials = 48;
  const from = 700.0, to = 14000.0;
  final out = silence(seconds);
  // The partials belong to the cymbal, so every stroke has the same ones; how much each rings
  // depends on where the stick lands.
  final shape = math.Random(sound.index);
  addModes(out, [
    for (var i = 0; i < partials; i++)
      if (from * math.pow(to / from, (i + shape.nextDouble()) / partials) case final num freq)
        (
          freq: freq.toDouble(),
          amp: (0.3 + 0.7 * random.nextDouble()) * (random.nextBool() ? 1 : -1) * 4 / partials,
          decay: ring * math.pow(from / freq, 0.35),
        ),
  ]);
  addNoise(out, random, decay: wash, low: low, high: 9000 + 9000 * b, amp: washAmp, attack: bloom);
  highPass(out, low);
  return out;
}

/// The stick on a ride: a clear, short attack over the wash.
void _stickPing(Float64List out, math.Random random, {required double amp}) {
  addModes(out, [
    (freq: 3150, amp: amp * 0.5, decay: 0.06),
    (freq: 4870, amp: amp * 0.4, decay: 0.035),
    (freq: 6900, amp: amp * 0.3, decay: 0.02),
  ]);
  addNoise(out, random, decay: 0.003, low: 4000, amp: amp * 0.6);
}
