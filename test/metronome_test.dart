import 'package:clock/clock.dart';
import 'package:drum_notation/drum_notation.dart';
import 'package:drumex/audio/click_sounds.dart';
import 'package:drumex/audio/drum_sounds.dart';
import 'package:drumex/audio/metronome.dart';
import 'package:drumex/audio/sound_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

Duration _ms(num ms) => Duration(microseconds: (ms * 1000).round());

/// A sound given to the engine: when it plays on the engine's clock, and until when.
class _Played {
  final String name;
  final double at;
  final double volume;
  double? stoppedAt;
  _Played(this.name, this.at, this.volume);
}

/// An engine like the real one: its clock moves 11.6 ms at a time, starts 35 ms after the first
/// sound, and stops half a second after the last.
class _Engine implements SoundEngine {
  static const _step = 11.6, _startDelay = 35.0, _runsOn = 500.0;

  final Stopwatch _watch = clock.stopwatch()..start();
  final List<_Played> _all = [];
  int _forgotten = 0;

  /// Everything played since [forget].
  List<_Played> get sounds => _all.sublist(_forgotten);

  void forget() => _forgotten = _all.length;

  final Set<String> _loaded = {};
  bool broken = false;
  Duration latency = Duration.zero;

  double _ran = 0;
  double _since = 0;
  double _until = -1;

  double get _now => _watch.elapsedMicroseconds / 1000;

  /// The exact time on the engine's clock.
  double get exact => _ran + (_now.clamp(_since, _until < _since ? _since : _until) - _since);

  /// The output stands still for [ms].
  void stall(double ms) {
    _ran = exact;
    _since = _now + ms;
    _until += ms;
  }

  /// Keeps the clock running until [end] on it.
  void _keepRunning(double end) {
    if (_now > _until) {
      _ran = exact;
      _since = _now + _startDelay;
    }
    final until = _since + (end - _ran) + _runsOn;
    if (until > _until) _until = until;
  }

  /// What was heard, without the silence that keeps the clock running.
  List<_Played> get heard => [
    for (final s in sounds)
      if (s.volume > 0 && (s.stoppedAt == null || s.stoppedAt! > s.at)) s,
  ];

  @override
  Future<void> init({required int sampleRate, required int bufferSize, required int maxVoices}) async {
    if (broken) throw StateError('no device');
  }

  LoadedSound _load(String name) {
    _loaded.add(name);
    return LoadedSound(name);
  }

  @override
  Future<LoadedSound> loadWav(String name, Uint8List wav) async => _load(name);

  @override
  Future<LoadedSound> loadAsset(String path) async => _load(path);

  @override
  void unload(LoadedSound sound) => _loaded.remove(sound.source);

  int get loaded => _loaded.length;

  @override
  Duration get time => _ms((exact / _step).floor() * _step);

  @override
  Duration get outputLatency => latency;

  @override
  PlayingSound play(LoadedSound sound, {double volume = 1, double pan = 0}) =>
      _add(sound, exact, volume, length: (sound.source as String).contains('anchor') ? 2000 : 0);

  @override
  PlayingSound schedule(LoadedSound sound, Duration at, {double volume = 1, double pan = 0}) {
    final ms = at.inMicroseconds / 1000;
    return _add(sound, ms < exact ? exact : ms, volume);
  }

  PlayingSound _add(LoadedSound sound, double at, double volume, {double length = 0}) {
    _keepRunning(at + length);
    _all.add(_Played(sound.source as String, at, volume));
    return PlayingSound(_all.length);
  }

  @override
  void stop(PlayingSound playing) => _all[playing.id - 1].stoppedAt = exact;

  @override
  void fadeOut(PlayingSound playing, Duration at, Duration length) =>
      _all[playing.id - 1].stoppedAt = at.inMicroseconds / 1000;
}

const _click = PracticeClick(0, BeatLevel.normal, beat: 1);
PracticeNote _hat({bool open = false}) => PracticeNote(0, Drums.hihat, 0.75, modifiers: {if (open) NoteModifier.open});

void main() {
  late _Engine engine;
  late EngineClickSound sound;
  late Stopwatch session;

  Future<void> prepare(WidgetTester tester) async {
    engine = _Engine();
    sound = EngineClickSound(engine);
    await tester.runAsync(sound.init);
    addTearDown(sound.dispose);
  }

  /// Starts a session and lets [ms] of it pass, checking the clocks as the player does.
  void start() {
    session = clock.stopwatch()..start();
    sound.start(Duration.zero);
  }

  Future<int> run(WidgetTester tester, int ms) async {
    var changes = 0;
    for (var t = 0; t < ms; t += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      if (sound.sync(session.elapsed)) changes++;
    }
    return changes;
  }

  /// How far the engine's clock is ahead of the session's.
  double ahead() => engine.exact - session.elapsedMicroseconds / 1000;

  testWidgets('sounds are on time though the engine starts late', (tester) async {
    await prepare(tester);
    for (var round = 0; round < 3; round++) {
      start();
      expect(await run(tester, 100), 1);
      engine.forget();
      sound.schedule(_click, _ms(500));
      await run(tester, 700);
      // Two buffers of delay, less half a step of the clock.
      expect(engine.heard.single.at - ahead(), closeTo(500 + 23.2 - 5.8, 4));
      sound.stop();
      await tester.pump(const Duration(seconds: 5));
    }
  });

  testWidgets('the clock keeps running through long gaps between sounds', (tester) async {
    await prepare(tester);
    start();
    await run(tester, 200);
    final before = ahead();
    expect(await run(tester, 10000), 0);
    expect(ahead(), closeTo(before, 0.01));
    sound.stop();
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a stalled output is noticed once, and matched again', (tester) async {
    await prepare(tester);
    start();
    await run(tester, 1000);
    engine.stall(400);
    expect(await run(tester, 1500), 1);
    engine.forget();
    sound.schedule(_click, _ms(3000));
    expect(engine.heard.single.at - ahead(), closeTo(3000 + 23.2 - 5.8, 7));
    sound.stop();
  });

  testWidgets('scheduling again after a new match drops and doubles nothing', (tester) async {
    await prepare(tester);
    start();
    for (var t = 0; t < 1000; t += 20) {
      sound.schedule(_click, _ms(t));
    }
    await run(tester, 100);
    // As the player does when the clocks were matched.
    sound.cancelFrom(session.elapsed);
    for (var t = 100; t < 1000; t += 20) {
      sound.schedule(_click, _ms(t));
    }
    expect(engine.heard, hasLength(50));
    sound.stop();
  });

  testWidgets('the hi-hat closes over an open stroke, but not over a later one', (tester) async {
    await prepare(tester);
    start();
    await run(tester, 200);
    engine.forget();
    sound.scheduleNote(_hat(open: true), _ms(300));
    sound.scheduleNote(_hat(), _ms(600));
    final [open, closed] = engine.heard;
    expect(open.stoppedAt! - open.at, closeTo(300, 1));
    expect(closed.stoppedAt, isNull);

    engine.forget();
    sound.scheduleNote(_hat(open: true), _ms(900));
    sound.scheduleNote(_hat(), _ms(800));
    expect(engine.heard.first.stoppedAt, isNull);

    // By hand, it closes at once.
    engine.forget();
    sound.playNote(_hat(open: true));
    sound.playNote(_hat());
    expect(engine.sounds.first.stoppedAt, isNotNull);
    sound.stop();
  });

  testWidgets('takes alternate, volumes multiply, and stop silences what is left', (tester) async {
    await prepare(tester);
    start();
    await run(tester, 200);
    engine.forget();
    const snare = PracticeNote(0, Drums.snare, 1);
    for (var i = 0; i <= drumTakes; i++) {
      sound.scheduleNote(snare, _ms(1000 + i), gain: 0.5);
    }
    final names = [for (final s in engine.sounds) s.name];
    expect(names.toSet(), hasLength(drumTakes));
    expect(names.last, names.first);
    expect(engine.sounds.first.volume, closeTo(drumGain(1) * 0.5, 1e-9));

    sound.setClick(ClickTone.beep, 0.5);
    sound.schedule(_click, _ms(1100));
    expect(engine.sounds.last.volume, closeTo(clickGain(_click) * 0.5, 1e-9));
    sound.scheduleCount(3, _ms(1200));
    expect(engine.sounds.last.name, 'count_3.wav');
    final count = engine.sounds.length;
    sound.scheduleCount(EngineClickSound.countWords + 1, _ms(1200));
    expect(engine.sounds, hasLength(count));
    sound.stop();
    expect(engine.heard, isEmpty);
  });

  testWidgets('without a device everything is silent, and nothing fails', (tester) async {
    engine = _Engine()..broken = true;
    sound = EngineClickSound(engine);
    await tester.runAsync(sound.init);
    start();
    expect(await run(tester, 200), 0);
    sound
      ..schedule(_click, Duration.zero)
      ..scheduleNote(_hat(), Duration.zero)
      ..scheduleCount(1, Duration.zero)
      ..playNote(_hat())
      ..playClick(_click, ClickTone.beep)
      ..cancelFrom(Duration.zero)
      ..stop()
      ..dispose();
    expect(engine.sounds, isEmpty);
    expect(sound.latency, Duration.zero);
  });

  testWidgets('every sound is unloaded in the end', (tester) async {
    engine = _Engine()..latency = _ms(20);
    sound = EngineClickSound(engine);
    await tester.runAsync(sound.init);
    expect(sound.latency, greaterThan(_ms(40)));
    expect(engine.loaded, greaterThan(50));
    sound.dispose();
    expect(engine.loaded, 0);
  });
}
