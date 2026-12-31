import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

/// A sound ready to play: whatever the engine knows it by.
extension type const LoadedSound(Object source) {}

/// One time a sound is played.
extension type const PlayingSound(int id) {}

/// What the app needs from an audio engine, so that tests can stand in for the real one.
abstract interface class SoundEngine {
  /// Starts the engine, for up to [maxVoices] sounds at once. Safe to call again.
  Future<void> init({required int sampleRate, required int bufferSize, required int maxVoices});

  Future<LoadedSound> loadWav(String name, Uint8List wav);
  Future<LoadedSound> loadAsset(String path);
  void unload(LoadedSound sound);

  /// The engine's clock. It moves a buffer at a time, and only while something plays or is about to.
  Duration get time;

  /// From when a sound leaves the engine to when it is heard, as far as the device tells.
  Duration get outputLatency;

  /// Plays right away.
  PlayingSound play(LoadedSound sound, {double volume = 1, double pan = 0});

  /// Plays at [at] on the engine's clock, or right away when that has passed.
  PlayingSound schedule(LoadedSound sound, Duration at, {double volume = 1, double pan = 0});

  void stop(PlayingSound playing);

  /// Silences [playing] from [at] on the engine's clock, over [length].
  void fadeOut(PlayingSound playing, Duration at, Duration length);
}

class SoloudEngine implements SoundEngine {
  const SoloudEngine();

  SoLoud get _soloud => SoLoud.instance;

  @override
  Future<void> init({required int sampleRate, required int bufferSize, required int maxVoices}) async {
    if (!_soloud.isInitialized) await _soloud.init(sampleRate: sampleRate, bufferSize: bufferSize);
    _soloud.setMaxActiveVoiceCount(maxVoices);
  }

  static AudioSource _source(LoadedSound sound) => sound.source as AudioSource;

  /// Those given out by [play] and [schedule], so never an invalid one.
  static SoundHandle _handle(PlayingSound playing) => SoundHandle(playing.id);

  @override
  Future<LoadedSound> loadWav(String name, Uint8List wav) async => LoadedSound(await _soloud.loadMem(name, wav));

  @override
  Future<LoadedSound> loadAsset(String path) async => LoadedSound(await _soloud.loadAsset(path));

  @override
  void unload(LoadedSound sound) => _soloud.disposeSource(_source(sound));

  @override
  Duration get time => _soloud.getEngineTime();

  @override
  Duration get outputLatency => _soloud.getOutputLatency() + _soloud.getHardwareOutputLatency();

  @override
  PlayingSound play(LoadedSound sound, {double volume = 1, double pan = 0}) =>
      PlayingSound(_soloud.play(_source(sound), volume: volume, pan: pan).id);

  /// Not with `playClocked`: it moves its clock whenever a time is earlier than the one before, as a
  /// note scheduled after a later click is.
  @override
  PlayingSound schedule(LoadedSound sound, Duration at, {double volume = 1, double pan = 0}) =>
      PlayingSound(_soloud.playScheduled(_source(sound), at, volume: volume, pan: pan).id);

  @override
  void stop(PlayingSound playing) => _soloud.stop(_handle(playing));

  @override
  void fadeOut(PlayingSound playing, Duration at, Duration length) =>
      _soloud.fadeScheduled(_handle(playing), at, 0, length, thenStop: true);
}
