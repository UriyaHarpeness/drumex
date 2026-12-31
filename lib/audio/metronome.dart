import 'dart:async';
import 'dart:isolate';

import 'package:clock/clock.dart';
import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'click_sounds.dart';
import 'clock_match.dart';
import 'drum_sounds.dart';
import 'sound_engine.dart';
import 'synth.dart';

/// Metronome sound: a [ClickScheduler] that can be prepared ahead of playback.
abstract class ClickSound implements ClickScheduler {
  /// Prepares the audio engine. Safe to call repeatedly.
  Future<void> init();

  /// Sets how the metronome sounds, with [volume] from 0 to 1.
  void setClick(ClickTone tone, double volume);

  /// Plays [note], with its volume multiplied by [gain].
  @override
  void scheduleNote(PracticeNote note, Duration at, {double gain = 1});

  /// Says [beat] ("one", "two", ...) at [at] on the session clock, for a spoken count-in.
  void scheduleCount(int beat, Duration at);

  /// Plays [note] right away, on its own.
  void playNote(PracticeNote note);

  /// Plays [click] right away, on its own, with [tone].
  void playClick(PracticeClick click, ClickTone tone);

  void dispose();
}

/// Plays nothing (tests, or when audio is unavailable).
class SilentClickSound implements ClickSound {
  const SilentClickSound();

  @override
  Future<void> init() async {}

  @override
  void setClick(ClickTone tone, double volume) {}

  @override
  Duration get latency => Duration.zero;

  @override
  void start(Duration now) {}

  @override
  void schedule(PracticeClick click, Duration at) {}

  @override
  void scheduleNote(PracticeNote note, Duration at, {double gain = 1}) {}

  @override
  void scheduleCount(int beat, Duration at) {}

  @override
  void playNote(PracticeNote note) {}

  @override
  void playClick(PracticeClick click, ClickTone tone) {}

  @override
  bool sync(Duration now) => false;

  @override
  void cancelFrom(Duration at) {}

  @override
  void stop() {}

  @override
  void dispose() {}
}

/// The recordings of one sound, played in turn.
class _Takes {
  final List<LoadedSound> sources;
  int _next = 0;

  _Takes(this.sources);

  LoadedSound next() => sources[_next++ % sources.length];
}

typedef _ClickKey = (ClickTone, ClickPitch);
typedef _DrumKey = (DrumSound, Touch);

/// Clicks and drums through a [SoundEngine], scheduled sample-accurately on its own clock.
///
/// Sounds play a constant two output buffers after their given time, plus the device's own output
/// latency; [latency] reports that total so the player can compensate.
class EngineClickSound implements ClickSound {
  final SoundEngine _engine;

  EngineClickSound([this._engine = const SoloudEngine()]);

  static const _bufferSize = 512;

  /// The constant delay of scheduled sounds, for those issued at the last moment.
  static final _issueDelay = Duration(microseconds: (2 * _bufferSize / synthRate * 1e6).round());

  /// Sounds that can overlap, including those scheduled: long cymbals under fast notes need far
  /// more than SoLoud's 16.
  static const _maxVoices = 128;

  /// Silence that keeps the engine clock running, and how often it is played: it only runs while
  /// something plays or is about to, and slow clicks leave gaps.
  static const _anchorSeconds = 2.0;
  static const _anchorEvery = Duration(seconds: 1);

  /// How often the clocks are read until they are matched, and for how long at most.
  static const _readEvery = Duration(milliseconds: 2);
  static const _maxReads = 500;

  /// How fast closing the hi-hat silences it.
  static const _chokeTime = Duration(milliseconds: 30);

  /// Spoken numbers for the count-in, 1 to this many.
  static const countWords = 12;

  final Map<_ClickKey, LoadedSound> _clicks = {};
  final Map<_DrumKey, _Takes> _drums = {};
  final Map<int, LoadedSound> _counts = {};
  LoadedSound? _anchor;

  /// The latest sounds, and when each starts on the session clock.
  final List<(PlayingSound, Duration)> _scheduled = [];
  Future<void>? _init;
  bool _ready = false;
  Duration _latency = Duration.zero;
  ClickTone _tone = ClickTone.beep;
  double _clickVolume = 1;

  /// The hi-hat stroke still ringing, and when it was struck on the session clock.
  (PlayingSound, Duration)? _ringingHat;

  final _match = ClockMatch();
  Timer? _matching;
  Duration _anchoredAt = Duration.zero;

  @override
  Future<void> init() => _init ??= _load();

  Future<void> _load() async {
    try {
      final watch = Stopwatch()..start();
      await _engine.init(sampleRate: synthRate, bufferSize: _bufferSize, maxVoices: _maxVoices);
      final (beeps, drums) = await Isolate.run(_synthesize);
      // Together: one after another they take more than twice as long.
      await Future.wait([
        for (final pitch in ClickPitch.values)
          for (final tone in ClickTone.values) _loadClick(tone, pitch, beeps[pitch]!),
        for (final sound in DrumSound.values) _loadDrum(sound, drums[sound]),
        for (var n = 1; n <= countWords; n++) _loadCount(n),
        _loadAnchor(),
      ]);
      _ready = true;
      _measureLatency();
      debugPrint('Sounds ready in ${watch.elapsedMilliseconds} ms, output latency ${_latency.inMilliseconds} ms');
    } catch (e) {
      debugPrint('Metronome audio unavailable: $e');
    }
  }

  Future<void> _loadClick(ClickTone tone, ClickPitch pitch, Uint8List beep) async {
    _clicks[(tone, pitch)] = tone == ClickTone.beep
        ? await _engine.loadWav('click_${pitch.name}.wav', beep)
        : await _engine.loadAsset(clickAsset(tone, pitch));
  }

  /// Loads the takes of [sound]: the [synthesized] ones for every touch, or else its recordings.
  Future<void> _loadDrum(DrumSound sound, List<Uint8List>? synthesized) async {
    if (synthesized != null) {
      final takes = _Takes(
        await Future.wait([
          for (final (take, wav) in synthesized.indexed) _engine.loadWav('drum_${sound.name}_$take.wav', wav),
        ]),
      );
      for (final touch in Touch.values) {
        _drums[(sound, touch)] = takes;
      }
      return;
    }
    await Future.wait([
      for (final touch in Touch.values)
        Future.wait([for (var take = 0; take < drumTakes; take++) _engine.loadAsset(drumAsset(sound, touch, take))])
            .then((sources) => _drums[(sound, touch)] = _Takes(sources)),
    ]);
  }

  Future<void> _loadCount(int n) async {
    try {
      final bytes = await rootBundle.load('assets/sounds/count/$n.wav');
      _counts[n] = await _engine.loadWav('count_$n.wav', bytes.buffer.asUint8List());
    } catch (e) {
      debugPrint('No spoken count "$n": $e');
    }
  }

  Future<void> _loadAnchor() async {
    _anchor = await _engine.loadWav('click_anchor.wav', wavFromSamples(silence(_anchorSeconds)));
  }

  /// The beeps, and the takes of the drums that have no recordings, as WAVs.
  static (Map<ClickPitch, Uint8List>, Map<DrumSound, List<Uint8List>>) _synthesize() => (
    {for (final pitch in ClickPitch.values) pitch: beepWav(pitch)},
    {
      for (final sound in synthesizedDrums)
        sound: [for (var take = 0; take < drumTakes; take++) synthesizeDrum(sound, take: take)],
    },
  );

  @override
  void setClick(ClickTone tone, double volume) {
    _tone = tone;
    _clickVolume = volume;
  }

  @override
  Duration get latency => _latency;

  void _measureLatency() {
    _latency = _issueDelay + _engine.outputLatency;
  }

  @override
  void start(Duration now) {
    if (!_ready) return;
    _measureLatency();
    _match.start(now, _engine.time);
    _playAnchor(now);
    // Read often at first, to be matched before the first sound.
    final watch = clock.stopwatch()..start();
    _matching?.cancel();
    _matching = Timer.periodic(_readEvery, (timer) {
      _match.read(now + watch.elapsed, _engine.time);
      if (_match.isMatched || timer.tick >= _maxReads) timer.cancel();
    });
  }

  void _playAnchor(Duration now) {
    _anchoredAt = now;
    _engine.play(_anchor!, volume: 0);
  }

  /// When a sound for [at] on the session clock starts on the engine clock.
  Duration _engineTime(Duration at) => at + _match.offset + _issueDelay;

  @override
  bool sync(Duration now) {
    if (!_ready) return false;
    if (now - _anchoredAt >= _anchorEvery) _playAnchor(now);
    _match.read(now, _engine.time);
    return _match.takeChange();
  }

  @override
  void schedule(PracticeClick click, Duration at) {
    final source = _clicks[(_tone, ClickPitch.of(click))];
    if (!_ready || source == null) return;
    _play(source, at, volume: clickGain(click) * _clickVolume);
  }

  @override
  void scheduleNote(PracticeNote note, Duration at, {double gain = 1}) {
    final sound = drumSoundFor(note.instrument, note.modifiers, buzz: note.buzz);
    final takes = _drums[(sound, Touch.of(note.velocity))];
    if (!_ready || takes == null) return;
    if (hatSounds.contains(sound)) _chokeHat(at);
    final handle = _play(takes.next(), at, volume: drumGain(note.velocity) * gain, pan: panOf(note.instrument));
    if (ringingHats.contains(sound)) _ringingHat = (handle, at);
  }

  /// Silences a hi-hat stroke from before [at], when the hi-hat is played again.
  void _chokeHat(Duration at) {
    final ringing = _ringingHat;
    if (ringing == null || ringing.$2 >= at) return;
    _ringingHat = null;
    _engine.fadeOut(ringing.$1, _engineTime(at), _chokeTime);
  }

  @override
  void scheduleCount(int beat, Duration at) {
    final source = _counts[beat];
    if (!_ready || source == null) return;
    _play(source, at);
  }

  @override
  void playNote(PracticeNote note) {
    final sound = drumSoundFor(note.instrument, note.modifiers, buzz: note.buzz);
    final takes = _drums[(sound, Touch.of(note.velocity))];
    if (!_ready || takes == null) return;
    if (_ringingHat case (final handle, _) when hatSounds.contains(sound)) {
      _engine.stop(handle);
      _ringingHat = null;
    }
    final handle = _engine.play(takes.next(), volume: drumGain(note.velocity), pan: panOf(note.instrument));
    if (ringingHats.contains(sound)) _ringingHat = (handle, Duration.zero);
  }

  @override
  void playClick(PracticeClick click, ClickTone tone) {
    final source = _clicks[(tone, ClickPitch.of(click))];
    if (!_ready || source == null) return;
    _engine.play(source, volume: clickGain(click) * _clickVolume);
  }

  PlayingSound _play(LoadedSound source, Duration at, {double volume = 1, double pan = 0}) {
    final handle = _engine.schedule(source, _engineTime(at), volume: volume, pan: pan);
    _scheduled.add((handle, at));
    if (_scheduled.length > 2 * _maxVoices) _scheduled.removeAt(0);
    return handle;
  }

  @override
  void cancelFrom(Duration at) {
    if (!_ready) return;
    _scheduled.removeWhere((sound) {
      final (handle, start) = sound;
      if (start < at) return false;
      _engine.stop(handle);
      return true;
    });
    if (_ringingHat case (_, final start) when start >= at) _ringingHat = null;
  }

  @override
  void stop() {
    _matching?.cancel();
    if (!_ready) return;
    for (final (handle, _) in _scheduled) {
      _engine.stop(handle);
    }
    _scheduled.clear();
    _ringingHat = null;
  }

  @override
  void dispose() {
    _matching?.cancel();
    if (!_ready) return;
    for (final s in [
      ..._clicks.values,
      for (final takes in _drums.values.toSet()) ...takes.sources,
      ..._counts.values,
      ?_anchor,
    ]) {
      _engine.unload(s);
    }
    _clicks.clear();
    _drums.clear();
    _counts.clear();
    _ready = false;
  }
}
