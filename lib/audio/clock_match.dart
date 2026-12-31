/// Works out how far the audio engine's clock is ahead of the session clock, from readings of both.
///
/// A single reading isn't enough: the engine's clock moves a whole buffer at a time (about 11 ms), and
/// after a silence it takes tens of milliseconds to start moving at all. So the readings are averaged,
/// from when it moves, and later ones correct the average little by little as the clocks drift.
class ClockMatch {
  /// How long to average before the first match: a few buffers.
  static const _measureTime = Duration(milliseconds: 40);

  /// How much each later reading counts: enough to follow any drift, too little to be heard.
  static const _weight = 0.01;

  /// Readings this far off mean that the output stalled, when there are [_minReadings] in a row.
  static const _maxError = Duration(milliseconds: 40);
  static const _minReadings = 5;

  /// Smaller changes aren't worth scheduling sounds again.
  static const _minChange = Duration(milliseconds: 1);

  Duration _engine = Duration.zero;
  double _offset = 0;
  bool _moving = false;
  bool _matched = false;
  bool _changed = false;

  /// The readings being averaged, and the session time of the first.
  double _sum = 0;
  int _count = 0;
  Duration _since = Duration.zero;

  /// From the session clock to the engine clock.
  Duration get offset => Duration(microseconds: _offset.round());

  /// Whether [offset] is an average already, rather than the guess of [start].
  bool get isMatched => _matched;

  /// A session starts, with the engine at [engine] and perhaps not moving yet.
  void start(Duration now, Duration engine) {
    _engine = engine;
    _offset = _between(now, engine);
    _moving = _matched = _changed = false;
    _clear();
  }

  void read(Duration now, Duration engine) {
    final moved = engine != _engine;
    _engine = engine;
    final offset = _between(now, engine);
    if (!_matched) {
      if (!_moving && !moved) return;
      _moving = true;
      _add(now, offset);
      if (now - _since >= _measureTime && _count >= _minReadings) _match();
      return;
    }
    final error = offset - _offset;
    if (error.abs() <= _maxError.inMicroseconds) {
      _clear();
      _offset += error * _weight;
    } else if (!moved) {
      // Still stalled: what it will be off by isn't known yet.
      _clear();
    } else {
      _add(now, offset);
      if (_count >= _minReadings) _match();
    }
  }

  /// Whether [offset] jumped since the last call, so that what is scheduled is out of place.
  bool takeChange() {
    final changed = _changed;
    _changed = false;
    return changed;
  }

  static double _between(Duration now, Duration engine) => (engine - now).inMicroseconds.toDouble();

  void _add(Duration now, double offset) {
    if (_count == 0) _since = now;
    _sum += offset;
    _count++;
  }

  void _clear() {
    _sum = 0;
    _count = 0;
  }

  void _match() {
    final mean = _sum / _count;
    if ((mean - _offset).abs() >= _minChange.inMicroseconds) _changed = true;
    _offset = mean;
    _matched = true;
    _clear();
  }
}
