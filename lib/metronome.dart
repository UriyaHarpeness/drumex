import 'dart:isolate';
import 'dart:math' as math;

import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import 'drum_sounds.dart';

/// Metronome sound: a [ClickScheduler] that can be prepared ahead of playback.
abstract class ClickSound implements ClickScheduler {
  /// Prepares the audio engine. Safe to call repeatedly.
  Future<void> init();

  /// Says [beat] ("one", "two", ...) at [at] on the session clock, for a spoken count-in.
  void scheduleCount(int beat, Duration at);

  void dispose();
}

/// Plays nothing (tests, or when audio is unavailable).
class SilentClickSound implements ClickSound {
  const SilentClickSound();

  @override
  Future<void> init() async {}

  @override
  Duration get latency => Duration.zero;

  @override
  void start(Duration now) {}

  @override
  void schedule(PracticeClick click, Duration at) {}

  @override
  void scheduleNote(PracticeNote note, Duration at) {}

  @override
  void scheduleCount(int beat, Duration at) {}

  @override
  void stop() {}

  @override
  void dispose() {}
}

/// Synthesized clicks through SoLoud, scheduled sample-accurately with `playClocked`.
///
/// Clocked sounds play a constant two output buffers after their given time, plus the
/// device's own output latency; [latency] reports that total so the player can compensate.
class SoloudClickSound implements ClickSound {
  static const _sampleRate = 44100;
  static const _bufferSize = 512;

  /// Spoken numbers for the count-in, 1 to this many.
  static const countWords = 12;

  final Map<ClickAccent, AudioSource> _sources = {};
  final Map<DrumSound, AudioSource> _drums = {};
  final Map<int, AudioSource> _counts = {};
  AudioSource? _anchor;
  final List<SoundHandle> _pending = [];
  Future<void>? _init;
  bool _ready = false;
  Duration _latency = Duration.zero;

  @override
  Future<void> init() => _init ??= _load();

  Future<void> _load() async {
    try {
      final soloud = SoLoud.instance;
      if (!soloud.isInitialized) await soloud.init(sampleRate: _sampleRate, bufferSize: _bufferSize);
      for (final accent in ClickAccent.values) {
        final (freq, gain) = switch (accent) {
          ClickAccent.downbeat => (1760.0, 1.0),
          ClickAccent.beat => (1320.0, 0.75),
          ClickAccent.subdivision => (990.0, 0.4),
        };
        _sources[accent] = await soloud.loadMem('click_${accent.name}.wav', _wav(freq, gain));
      }
      final wavs = await Isolate.run(() => [for (final sound in DrumSound.values) drumSoundWav(sound)]);
      for (final sound in DrumSound.values) {
        _drums[sound] = await soloud.loadMem('drum_${sound.name}.wav', wavs[sound.index]);
      }
      for (var n = 1; n <= countWords; n++) {
        try {
          final bytes = await rootBundle.load('assets/sounds/count/$n.wav');
          _counts[n] = await soloud.loadMem('count_$n.wav', bytes.buffer.asUint8List());
        } catch (e) {
          debugPrint('No spoken count "$n": $e');
        }
      }
      _anchor = await soloud.loadMem('click_anchor.wav', _wav(0, 0, seconds: 0.001));
      _ready = true;
      _measureLatency();
      debugPrint('Metronome output latency: ${_latency.inMilliseconds} ms');
    } catch (e) {
      debugPrint('Metronome audio unavailable: $e');
    }
  }

  @override
  Duration get latency => _latency;

  void _measureLatency() {
    final soloud = SoLoud.instance;
    _latency =
        Duration(microseconds: (2 * _bufferSize / _sampleRate * 1e6).round()) +
        soloud.getOutputLatency() +
        soloud.getHardwareOutputLatency();
  }

  @override
  void start(Duration now) {
    if (!_ready) return;
    final soloud = SoLoud.instance;
    _measureLatency();
    soloud.resetStreamTime();
    // The first clocked sound anchors the session clock to the audio clock.
    soloud.playClocked(_anchor!, now, volume: 0);
  }

  @override
  void schedule(PracticeClick click, Duration at) {
    final source = _sources[click.accent];
    if (!_ready || source == null) return;
    _play(source, at);
  }

  @override
  void scheduleNote(PracticeNote note, Duration at) {
    final source = _drums[drumSoundFor(note.instrument, note.modifiers)];
    if (!_ready || source == null) return;
    _play(source, at, volume: note.velocity);
  }

  @override
  void scheduleCount(int beat, Duration at) {
    final source = _counts[beat];
    if (!_ready || source == null) return;
    _play(source, at);
  }

  void _play(AudioSource source, Duration at, {double volume = 1}) {
    _pending.add(SoLoud.instance.playClocked(source, at, volume: volume));
    if (_pending.length > 96) _pending.removeAt(0);
  }

  @override
  void stop() {
    if (!_ready) return;
    for (final h in _pending) {
      SoLoud.instance.stop(h);
    }
    _pending.clear();
  }

  @override
  void dispose() {
    if (!_ready) return;
    for (final s in [..._sources.values, ..._drums.values, ..._counts.values, ?_anchor]) {
      SoLoud.instance.disposeSource(s);
    }
    _sources.clear();
    _drums.clear();
    _counts.clear();
    _ready = false;
  }
}

/// A 16-bit mono WAV of a short decaying sine "tick".
Uint8List _wav(double frequency, double gain, {int sampleRate = 44100, double seconds = 0.035}) {
  final samples = math.max(1, (sampleRate * seconds).round());
  final data = ByteData(44 + samples * 2);
  void ascii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  data.setUint32(4, 36 + samples * 2, Endian.little);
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
  data.setUint32(40, samples * 2, Endian.little);
  for (var i = 0; i < samples; i++) {
    final t = i / sampleRate;
    final attack = math.min(1.0, t / 0.001);
    final v = math.sin(2 * math.pi * frequency * t) * math.exp(-t / 0.007) * attack * gain;
    data.setInt16(44 + i * 2, (v * 32000).round(), Endian.little);
  }
  return data.buffer.asUint8List();
}
