import 'dart:math' as math;
import 'dart:typed_data';

/// Building blocks for the synthesized drum and click sounds. Each `add…` mixes one layer into a
/// buffer of samples.

const synthRate = 44100;

/// A buffer of [seconds] of silence.
Float64List silence(double seconds) => Float64List((seconds * synthRate).round());

/// A ringing partial: [decay] is the time to fall to 1/e.
typedef Mode = ({double freq, double amp, double decay});

/// Decaying sine waves, as struck drum heads, bells and cymbals ring.
void addModes(Float64List out, Iterable<Mode> modes) {
  for (final m in modes) {
    // A two-pole resonator: far cheaper than a sine and an exponential per sample.
    final w = 2 * math.pi * m.freq / synthRate;
    final r = math.exp(-1 / (m.decay * synthRate));
    final a1 = 2 * r * math.cos(w), a2 = -r * r;
    var y1 = 0.0, y2 = -m.amp * math.sin(w) / r;
    // Below -80 dB nothing is audible.
    final n = math.min(out.length, (9.2 * m.decay * synthRate).ceil());
    for (var i = 0; i < n; i++) {
      out[i] += y1;
      final y = a1 * y1 + a2 * y2;
      y2 = y1;
      y1 = y;
    }
  }
}

/// A sine that falls from [freq] + [drop] to [freq], as a drum head does when struck.
void addSweep(
  Float64List out, {
  required double freq,
  required double drop,
  required double dropTime,
  required double decay,
  double amp = 1,
}) {
  final dropStep = math.exp(-1 / (dropTime * synthRate));
  final decayStep = math.exp(-1 / (decay * synthRate));
  var phase = 0.0, extra = drop, level = amp;
  for (var i = 0; i < out.length; i++) {
    out[i] += math.sin(phase) * level;
    phase += 2 * math.pi * (freq + extra) / synthRate;
    extra *= dropStep;
    level *= decayStep;
  }
}

/// Noise between [low] and [high] Hz that starts at [at], swells over [attack] and decays.
void addNoise(
  Float64List out,
  math.Random random, {
  required double decay,
  required double low,
  double high = 18000,
  double amp = 1,
  double attack = 0.0005,
  double at = 0,
}) {
  final start = (at * synthRate).round();
  final n = math.min(out.length - start, (9.2 * (decay + attack) * synthRate).ceil());
  if (n <= 0) return;
  final noise = Float64List(n);
  for (var i = 0; i < n; i++) {
    noise[i] = random.nextDouble() * 2 - 1;
  }
  highPass(noise, low);
  lowPass(noise, high);
  final decayStep = math.exp(-1 / (decay * synthRate));
  final attackStep = math.exp(-1 / (attack * synthRate));
  var fall = amp, rise = 1.0;
  for (var i = 0; i < n; i++) {
    out[start + i] += noise[i] * fall * (1 - rise);
    fall *= decayStep;
    rise *= attackStep;
  }
}

/// Second-order filters (RBJ cookbook), in place.
void highPass(Float64List x, double cutoff) {
  final (cosW, alpha) = _angle(cutoff);
  _biquad(x, (1 + cosW) / 2, -(1 + cosW), (1 + cosW) / 2, cosW, alpha);
}

void lowPass(Float64List x, double cutoff) {
  final (cosW, alpha) = _angle(cutoff);
  _biquad(x, (1 - cosW) / 2, 1 - cosW, (1 - cosW) / 2, cosW, alpha);
}

(double, double) _angle(double cutoff) {
  final w = 2 * math.pi * cutoff / synthRate;
  return (math.cos(w), math.sin(w) * math.sqrt1_2);
}

void _biquad(Float64List x, double n0, double n1, double n2, double cosW, double alpha) {
  final a0 = 1 + alpha;
  final b0 = n0 / a0, b1 = n1 / a0, b2 = n2 / a0;
  final a1 = -2 * cosW / a0, a2 = (1 - alpha) / a0;
  var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
  for (var i = 0; i < x.length; i++) {
    final v = x[i];
    final y = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
    x2 = x1;
    x1 = v;
    y2 = y1;
    y1 = y;
    x[i] = y;
  }
}

/// Soft clipping: adds warmth, and overtones that small speakers can play.
void saturate(Float64List x, double drive) {
  for (var i = 0; i < x.length; i++) {
    final v = x[i] * drive;
    x[i] = v / (1 + v.abs());
  }
}

/// Scales [x] so its peak is [peak], fading out its last eighth so the ring doesn't end abruptly.
void finish(Float64List x, double peak) {
  final fade = x.length ~/ 8;
  for (var i = 0; i < fade; i++) {
    x[x.length - 1 - i] *= i / fade;
  }
  var max = 1e-9;
  for (final v in x) {
    max = math.max(max, v.abs());
  }
  final gain = peak / max;
  for (var i = 0; i < x.length; i++) {
    x[i] *= gain;
  }
}

/// A 16-bit mono WAV of [samples] (−1 to 1).
Uint8List wavFromSamples(Float64List samples) {
  const header = 44;
  final size = samples.length * 2;
  final data = ByteData(header + size);
  void ascii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  data.setUint32(4, header - 8 + size, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, synthRate, Endian.little);
  data.setUint32(28, synthRate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  data.setUint32(40, size, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(header + i * 2, (samples[i].clamp(-1.0, 1.0) * 32000).round(), Endian.little);
  }
  return data.buffer.asUint8List();
}
