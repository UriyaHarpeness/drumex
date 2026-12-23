import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drum_notation/drum_notation.dart';

import 'synth.dart';

/// The drum sounds playback can make. Most are recordings of a real kit, built by
/// tool/build_drum_samples.dart; [synthesizedDrums] have none and are made at startup.
enum DrumSound {
  kick,
  snare,
  snareBuzz,
  rimshot,
  crossStick,
  hatClosed,
  hatHalf,
  hatOpen,
  hatFoot,
  hatSplash,
  ride,
  rideBell,
  crash,
  china,
  splash,
  tomHigh,
  tomMid,
  tomLow,
  tomFloor,
  tomFloor2,
  cowbell,
  woodblock,
  tambourine,
  clap,
  pad,
}

/// The sound for [instrument] played with [modifiers].
DrumSound drumSoundFor(String instrument, Set<NoteModifier> modifiers, {bool buzz = false}) => switch (instrument) {
  Drums.bass || Drums.bass2 => DrumSound.kick,
  Drums.snare when buzz => DrumSound.snareBuzz,
  Drums.snare when modifiers.contains(NoteModifier.rimshot) => DrumSound.rimshot,
  Drums.snare when modifiers.contains(NoteModifier.crossStick) => DrumSound.crossStick,
  Drums.snare => DrumSound.snare,
  Drums.highTom => DrumSound.tomHigh,
  Drums.midTom => DrumSound.tomMid,
  Drums.lowTom => DrumSound.tomLow,
  Drums.floorTom => DrumSound.tomFloor,
  Drums.floorTom2 => DrumSound.tomFloor2,
  Drums.hihat when modifiers.contains(NoteModifier.open) => DrumSound.hatOpen,
  Drums.hihat when modifiers.contains(NoteModifier.halfOpen) => DrumSound.hatHalf,
  Drums.hihat => DrumSound.hatClosed,
  Drums.hihatFoot => DrumSound.hatFoot,
  Drums.hihatFootSplash => DrumSound.hatSplash,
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

/// The hi-hat sounds that ring until the hi-hat is played again.
const ringingHats = {DrumSound.hatHalf, DrumSound.hatOpen, DrumSound.hatSplash};

/// Every sound of the hi-hat; each cuts off one of the [ringingHats].
const hatSounds = {DrumSound.hatClosed, DrumSound.hatFoot, ...ringingHats};

/// How hard a note is played. Each has its own recordings, since a harder stroke has another
/// tone, not just more volume.
enum Touch {
  soft,
  normal,
  hard;

  /// The touch for a note's [PracticeNote.velocity].
  static Touch of(double velocity) => switch (velocity) {
    < 0.5 => soft,
    < 0.9 => normal,
    _ => hard,
  };
}

/// The volume of a note: about -17 dB for a ghost note, -4 dB for a plain one, and full for an
/// accent. The recordings of all touches are equally loud, so this alone sets the dynamics.
double drumGain(double velocity) => math.pow(velocity, 1.6).toDouble();

/// Recordings of each sound at each touch, played in turn so repeated notes aren't identical.
const drumTakes = 2;

/// The recording of [sound] played with [touch].
String drumAsset(DrumSound sound, Touch touch, int take) =>
    'assets/sounds/drums/${sound.name}_${touch.name}_$take.flac';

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

/// The sounds without recordings.
const synthesizedDrums = {DrumSound.tambourine, DrumSound.clap, DrumSound.pad};

/// A WAV of [sound], one of [synthesizedDrums]; [take] picks one of the [drumTakes].
Uint8List synthesizeDrum(DrumSound sound, {int take = 0}) {
  final random = math.Random(10 * sound.index + take);
  final out = silence(0.4);
  switch (sound) {
    case DrumSound.tambourine:
      // The hit, then the jingles settling.
      for (final (at, amp) in const [(0.0, 1.0), (0.018, 0.5), (0.041, 0.4)]) {
        addNoise(out, random, decay: 0.045, low: 6500, amp: amp, at: at);
      }
      finish(out, 0.4);
    case DrumSound.clap:
      // Hands never land together: three quick bursts, then the room.
      for (final at in [0.0, 0.009 + 0.002 * random.nextDouble(), 0.019 + 0.002 * random.nextDouble()]) {
        addNoise(out, random, decay: 0.004, low: 900, high: 5000, at: at);
      }
      addNoise(out, random, decay: 0.045, low: 1000, high: 4500, amp: 0.6, at: 0.02);
      finish(out, 0.75);
    case DrumSound.pad:
      addSweep(out, freq: 260, drop: 120, dropTime: 0.006, decay: 0.014, amp: 0.8);
      addModes(out, const [(freq: 1450, amp: 0.3, decay: 0.006)]);
      addNoise(out, random, decay: 0.004, low: 1500, high: 8000, amp: 0.35);
      finish(out, 0.65);
    default:
      throw ArgumentError('$sound is a recording');
  }
  return wavFromSamples(out);
}
