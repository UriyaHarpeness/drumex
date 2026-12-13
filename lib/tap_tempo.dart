/// Works out a tempo from taps: the average of the last few gaps between them. A pause of
/// [reset] or more starts over.
class TapTempo {
  static const reset = Duration(seconds: 2);

  /// Gaps averaged.
  static const window = 4;

  final Duration Function() _now;
  final List<Duration> _taps = [];

  TapTempo({Duration Function()? now}) : _now = now ?? _stopwatch;

  static final _clock = Stopwatch()..start();
  static Duration _stopwatch() => _clock.elapsed;

  /// Records a tap; returns the tempo in bpm once there are two taps close enough together.
  double? tap() {
    final now = _now();
    if (_taps.isNotEmpty && now - _taps.last >= reset) _taps.clear();
    _taps.add(now);
    if (_taps.length > window + 1) _taps.removeAt(0);
    if (_taps.length < 2) return null;
    final gap = (_taps.last - _taps.first).inMicroseconds / (_taps.length - 1);
    return 60e6 / gap;
  }

  /// Taps so far in this run (shown as feedback while tapping).
  int get count => _taps.length;
}
