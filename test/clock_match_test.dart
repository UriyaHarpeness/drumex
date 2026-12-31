import 'package:drumex/audio/clock_match.dart';
import 'package:flutter_test/flutter_test.dart';

/// An audio engine whose clock starts [delay] ms late, moves [_step] ms at a time, and runs [ppm] fast.
class _Engine {
  static const _step = 11.6;
  final double delay;
  final double ppm;

  /// Milliseconds the output stood still so far.
  double stalled = 0;

  _Engine({this.delay = 0, this.ppm = 0});

  /// How far the clock really is ahead of the session's, on average over its steps.
  double offsetAt(double ms) => _exact(ms) - _step / 2 - ms;

  double _exact(double ms) => 1000 + (ms - delay - stalled) * (1 + ppm / 1e6);

  Duration read(double ms) {
    final ran = ms < delay ? 0.0 : _exact(ms) - 1000;
    return _ms(1000 + (ran / _step).floor() * _step);
  }
}

Duration _ms(double ms) => Duration(microseconds: (ms * 1000).round());

void main() {
  late ClockMatch match;
  double offset() => match.offset.inMicroseconds / 1000;

  void read(_Engine engine, {required double from, required double to, required double every}) {
    for (var t = from; t < to; t += every) {
      match.read(_ms(t), engine.read(t));
    }
  }

  setUp(() => match = ClockMatch());

  test('waits for the engine to start, and evens out the steps of its clock', () {
    for (final delay in [0.0, 17.0, 29.0, 41.0, 90.0]) {
      final engine = _Engine(delay: delay);
      match.start(Duration.zero, engine.read(0));
      read(engine, from: 2, to: delay, every: 2);
      expect(match.isMatched, isFalse);
      read(engine, from: delay, to: delay + 60, every: 2);
      expect(match.isMatched, isTrue, reason: '$delay');
      expect(offset(), closeTo(engine.offsetAt(0), 2.5), reason: '$delay');
      expect(match.takeChange(), isTrue);
      expect(match.takeChange(), isFalse);
    }
  });

  test('follows a drift without a jump', () {
    // Far more than real clocks differ by.
    final engine = _Engine(delay: 30, ppm: 200);
    match.start(Duration.zero, engine.read(0));
    read(engine, from: 2, to: 100, every: 2);
    match.takeChange();
    var last = offset();
    for (var t = 100.0; t < 20 * 60 * 1000; t += 50) {
      match.read(_ms(t), engine.read(t));
      expect((offset() - last).abs(), lessThan(0.2));
      last = offset();
    }
    expect(match.takeChange(), isFalse);
    // After 20 minutes the clocks are 240 ms apart.
    expect(offset(), closeTo(engine.offsetAt(20 * 60 * 1000), 2.5));
  });

  test('matches again after a stall, once the engine moves', () {
    final engine = _Engine();
    match.start(Duration.zero, engine.read(0));
    read(engine, from: 2, to: 100, every: 2);
    read(engine, from: 100, to: 2000, every: 50);
    match.takeChange();
    final stuck = engine.read(2000);
    for (var t = 2000.0; t < 2500; t += 50) {
      match.read(_ms(t), stuck);
      expect(match.takeChange(), isFalse);
    }
    engine.stalled = 500;
    read(engine, from: 2500, to: 2850, every: 50);
    expect(match.takeChange(), isTrue);
    expect(offset(), closeTo(engine.offsetAt(2850), 6));
  });

  test('one odd reading changes nothing', () {
    final engine = _Engine();
    match.start(Duration.zero, engine.read(0));
    read(engine, from: 2, to: 100, every: 2);
    match.takeChange();
    final before = offset();
    match.read(_ms(150), engine.read(400));
    expect(offset(), before);
    read(engine, from: 200, to: 1000, every: 50);
    expect(match.takeChange(), isFalse);
    expect(offset(), closeTo(before, 1));
  });
}
