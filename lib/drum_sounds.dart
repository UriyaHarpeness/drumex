import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drum_notation/drum_notation.dart';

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

const _rate = 44100;

/// A 16-bit mono WAV of [sound].
Uint8List drumSoundWav(DrumSound sound) {
  final samples = _synth(sound);
  final peak = samples.fold(0.0, (m, v) => math.max(m, v.abs()));
  final gain = _level(sound) / math.max(peak, 1e-9);
  return wavFromSamples([for (final v in samples) v * gain]);
}

/// Peak level of each sound, so cymbals and hi-hats sit under the drums.
double _level(DrumSound sound) => switch (sound) {
  DrumSound.hatClosed || DrumSound.tambourine => 0.5,
  DrumSound.hatFoot => 0.4,
  DrumSound.hatOpen || DrumSound.ride => 0.5,
  DrumSound.rideBell || DrumSound.splash || DrumSound.cowbell => 0.55,
  DrumSound.crash || DrumSound.china => 0.6,
  DrumSound.woodblock || DrumSound.crossStick || DrumSound.pad => 0.7,
  _ => 0.9,
};

List<double> _synth(DrumSound sound) {
  final noise = _Noise(sound.index + 1);
  return switch (sound) {
    DrumSound.kick => _render(0.35, (t) {
      final f = 45 + 90 * math.exp(-t / 0.03);
      final phase = 2 * math.pi * (45 * t + 90 * 0.03 * (1 - math.exp(-t / 0.03)));
      return math.sin(phase) * math.exp(-t / 0.12) + 0.3 * noise.next() * math.exp(-t / 0.003) * (f / 135);
    }),
    DrumSound.snare => _render(0.25, (t) {
      final tone = math.sin(2 * math.pi * 185 * t) * math.exp(-t / 0.05);
      return 0.45 * tone + 0.7 * noise.high() * math.exp(-t / 0.07);
    }),
    DrumSound.rimshot => _render(0.25, (t) {
      final tone = math.sin(2 * math.pi * 185 * t) * math.exp(-t / 0.04);
      final crack = math.sin(2 * math.pi * 1700 * t) * math.exp(-t / 0.008);
      return 0.4 * tone + 0.6 * noise.high() * math.exp(-t / 0.06) + 0.6 * crack;
    }),
    DrumSound.crossStick => _render(0.08, (t) {
      final wood = math.sin(2 * math.pi * 1250 * t) + 0.6 * math.sin(2 * math.pi * 2150 * t);
      return 0.6 * wood * math.exp(-t / 0.012) + 0.2 * noise.next() * math.exp(-t / 0.003);
    }),
    DrumSound.hatClosed => _render(0.08, (t) => 0.6 * _metal(t, noise) * math.exp(-t / 0.018)),
    DrumSound.hatOpen => _render(0.45, (t) => 0.5 * _metal(t, noise) * math.exp(-t / 0.15)),
    DrumSound.hatFoot => _render(0.07, (t) => 0.4 * _metal(t, noise) * math.exp(-t / 0.012)),
    DrumSound.ride => _render(1.2, (t) {
      final ping = math.sin(2 * math.pi * 3150 * t) * math.exp(-t / 0.15);
      return 0.25 * _metal(t, noise) * math.exp(-t / 0.4) + 0.2 * ping;
    }),
    DrumSound.rideBell => _render(1.0, (t) {
      final bell = math.sin(2 * math.pi * 1180 * t) + 0.7 * math.sin(2 * math.pi * 2480 * t);
      return 0.35 * bell * math.exp(-t / 0.3) + 0.1 * _metal(t, noise) * math.exp(-t / 0.2);
    }),
    DrumSound.crash => _render(1.6, (t) => 0.55 * _metal(t, noise, wash: 0.8) * math.exp(-t / 0.55)),
    DrumSound.china => _render(1.2, (t) => 0.55 * _metal(t, noise, wash: 1) * math.exp(-t / 0.35)),
    DrumSound.splash => _render(0.7, (t) => 0.5 * _metal(t, noise, wash: 0.8) * math.exp(-t / 0.2)),
    DrumSound.tomHigh => _tom(260, noise),
    DrumSound.tomMid => _tom(200, noise),
    DrumSound.tomLow => _tom(150, noise),
    DrumSound.tomFloor => _tom(105, noise),
    DrumSound.cowbell => _render(0.3, (t) {
      final ring = _square(540 * t) + _square(800 * t);
      return 0.25 * ring * math.exp(-t / 0.08);
    }),
    DrumSound.woodblock => _render(0.1, (t) => 0.7 * math.sin(2 * math.pi * 1000 * t) * math.exp(-t / 0.02)),
    DrumSound.tambourine => _render(0.25, (t) => 0.45 * _metal(t, noise) * math.exp(-t / 0.06)),
    DrumSound.clap => _render(0.25, (t) {
      // A few quick bursts, then a short tail.
      final bursts = [0.0, 0.009, 0.018].map((s) => t >= s ? math.exp(-(t - s) / 0.004) : 0.0).reduce(math.max);
      return 0.7 * noise.high() * math.max(bursts, 0.6 * math.exp(-t / 0.05));
    }),
    DrumSound.pad => _render(0.06, (t) {
      final thud = math.sin(2 * math.pi * 420 * t) * math.exp(-t / 0.01);
      return 0.5 * thud + 0.4 * noise.high() * math.exp(-t / 0.006);
    }),
  };
}

List<double> _tom(double f, _Noise noise) => _render(0.5, (t) {
  final phase = 2 * math.pi * (f * t + f * 0.4 * 0.04 * (1 - math.exp(-t / 0.04)));
  return 0.8 * math.sin(phase) * math.exp(-t / 0.18) + 0.15 * noise.next() * math.exp(-t / 0.004);
});

/// Cymbal-like: inharmonic square partials plus high noise; [wash] adds more noise.
double _metal(double t, _Noise noise, {double wash = 0.5}) {
  const partials = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0];
  var v = 0.0;
  for (final p in partials) {
    v += _square(p * 2.4 * t);
  }
  return 0.12 * v + wash * noise.high();
}

double _square(double cycles) => (cycles % 1) < 0.5 ? 1 : -1;

List<double> _render(double seconds, double Function(double t) f) {
  final n = (seconds * _rate).round();
  final out = List<double>.filled(n, 0);
  for (var i = 0; i < n; i++) {
    final t = i / _rate;
    // A short fade in and out avoids clicks at the ends.
    final edge = math.min(1.0, math.min(t / 0.0005, (n - i) / (_rate * 0.005)));
    out[i] = f(t) * edge;
  }
  return out;
}

/// Repeatable white noise, and a crude high-passed version of it.
class _Noise {
  final math.Random _random;
  double _last = 0;

  _Noise(int seed) : _random = math.Random(seed);

  double next() => _random.nextDouble() * 2 - 1;

  double high() {
    final v = next();
    final out = v - _last;
    _last = v;
    return out * 0.7;
  }
}

/// A 16-bit mono WAV of [samples] (−1 to 1) at 44.1 kHz.
Uint8List wavFromSamples(List<double> samples, {int sampleRate = _rate}) {
  final n = math.max(1, samples.length);
  final data = ByteData(44 + n * 2);
  void ascii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  data.setUint32(4, 36 + n * 2, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, sampleRate, Endian.little);
  data.setUint32(28, sampleRate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  data.setUint32(40, n * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(44 + i * 2, (samples[i].clamp(-1.0, 1.0) * 32000).round(), Endian.little);
  }
  return data.buffer.asUint8List();
}
