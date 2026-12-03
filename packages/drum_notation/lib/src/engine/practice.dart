import 'dart:math' as math;

import '../model/score.dart';
import '../model/time_signature.dart';
import 'timeline.dart';

/// Options for practicing a score: bar range, looping, tempo, count-in and click.
class PracticeSettings {
  /// First bar to play (0-based); null for the start of the score.
  final int? fromMeasure;

  /// Last bar to play (0-based, inclusive); null for the end of the score.
  final int? toMeasure;

  /// Repeat the bar range until stopped.
  final bool loop;

  /// Playback tempo as a fraction of the written tempo (0.5 plays at half speed).
  final double tempoScale;

  /// After every completed loop, raise [tempoScale] by this much (0 disables the ramp).
  final double rampStep;

  /// The ramp stops rising at this tempo scale.
  final double rampTarget;

  /// Bars of clicks before playback starts.
  final int countInBars;

  /// Click along with the music (the count-in always clicks).
  final bool click;

  /// Clicks per beat: 1 for beats only, 2 for eighths in 4/4, 3 for triplets...
  final int clickSubdivision;

  const PracticeSettings({
    this.fromMeasure,
    this.toMeasure,
    this.loop = false,
    this.tempoScale = 1,
    this.rampStep = 0,
    this.rampTarget = 1,
    this.countInBars = 0,
    this.click = false,
    this.clickSubdivision = 1,
  });

  bool get hasRange => fromMeasure != null || toMeasure != null;

  PracticeSettings copyWith({
    int? Function()? fromMeasure,
    int? Function()? toMeasure,
    bool? loop,
    double? tempoScale,
    double? rampStep,
    double? rampTarget,
    int? countInBars,
    bool? click,
    int? clickSubdivision,
  }) => PracticeSettings(
    fromMeasure: fromMeasure != null ? fromMeasure() : this.fromMeasure,
    toMeasure: toMeasure != null ? toMeasure() : this.toMeasure,
    loop: loop ?? this.loop,
    tempoScale: tempoScale ?? this.tempoScale,
    rampStep: rampStep ?? this.rampStep,
    rampTarget: rampTarget ?? this.rampTarget,
    countInBars: countInBars ?? this.countInBars,
    click: click ?? this.click,
    clickSubdivision: clickSubdivision ?? this.clickSubdivision,
  );

  @override
  bool operator ==(Object other) =>
      other is PracticeSettings &&
      other.fromMeasure == fromMeasure &&
      other.toMeasure == toMeasure &&
      other.loop == loop &&
      other.tempoScale == tempoScale &&
      other.rampStep == rampStep &&
      other.rampTarget == rampTarget &&
      other.countInBars == countInBars &&
      other.click == click &&
      other.clickSubdivision == clickSubdivision;

  @override
  int get hashCode =>
      Object.hash(fromMeasure, toMeasure, loop, tempoScale, rampStep, rampTarget, countInBars, click, clickSubdivision);
}

enum PracticePhase { countIn, playing, finished }

enum ClickAccent { downbeat, beat, subdivision }

/// A metronome click at [time] seconds after playback started.
class PracticeClick {
  final double time;
  final ClickAccent accent;
  final bool countIn;

  const PracticeClick(this.time, this.accent, {this.countIn = false});

  @override
  String toString() => 'PracticeClick(${time.toStringAsFixed(3)}, ${accent.name}${countIn ? ', count-in' : ''})';
}

/// Where playback is at some moment.
class PracticeState {
  final PracticePhase phase;

  /// Cursor position in whole notes (the start position during the count-in).
  final double position;

  /// 0 for the first pass through the range.
  final int loop;

  /// Tempo scale of the current pass.
  final double tempoScale;

  /// 1-based count-in beat, during the count-in.
  final int? countInBeat;

  const PracticeState(this.phase, this.position, this.loop, this.tempoScale, {this.countInBeat});
}

/// The schedule of one practice run, as a pure function of the time since it started.
///
/// The first pass starts at [startPosition] (clamped into the bar range); later passes start
/// at the beginning of the range.
class PracticePlan {
  final ScoreTimeline timeline;
  final PracticeSettings settings;

  /// Range in whole notes.
  final double rangeStart;
  final double rangeEnd;
  final double firstPosition;

  /// Seconds of count-in before the music starts.
  final double countInSeconds;

  final List<double> _passStarts = [];

  PracticePlan._(this.timeline, this.settings, this.rangeStart, this.rangeEnd, this.firstPosition, this.countInSeconds);

  factory PracticePlan(Score score, PracticeSettings settings, {double? startPosition, ScoreTimeline? timeline}) {
    final t = timeline ?? ScoreTimeline(score);
    final n = t.measureStarts.length;
    if (n == 0) return PracticePlan._(t, settings, 0, 0, 0, 0);
    final from = (settings.fromMeasure ?? 0).clamp(0, n - 1);
    final to = (settings.toMeasure ?? n - 1).clamp(from, n - 1);
    final start = t.measureStarts[from].toDouble();
    final end = (t.measureStarts[to] + t.measureLengths[to]).toDouble();
    var first = startPosition ?? start;
    if (first < start || first >= end - 1e-9) first = start;
    final m = t.measureAt(first);
    final countIn =
        settings.countInBars * t.measureLengths[m].toDouble() * t.secondsPerWhole[m] / _clampScale(settings.tempoScale);
    return PracticePlan._(t, settings, start, end, first, countIn);
  }

  static double _clampScale(double s) => math.max(s, 0.05);

  /// Tempo scale of pass [k].
  double scaleOf(int k) {
    final s = settings;
    if (s.rampStep <= 0 || !s.loop) return _clampScale(s.tempoScale);
    return _clampScale(math.min(math.max(s.rampTarget, s.tempoScale), s.tempoScale + k * s.rampStep));
  }

  double _passFrom(int k) => k == 0 ? firstPosition : rangeStart;

  double _passSeconds(int k) => (timeline.secondsAt(rangeEnd) - timeline.secondsAt(_passFrom(k))) / scaleOf(k);

  /// Wall time at which pass [k] starts.
  double passStart(int k) {
    if (_passStarts.isEmpty) _passStarts.add(countInSeconds);
    while (_passStarts.length <= k) {
      final i = _passStarts.length - 1;
      _passStarts.add(_passStarts[i] + _passSeconds(i));
    }
    return _passStarts[k];
  }

  /// Total wall time, or null when looping forever.
  double? get duration => settings.loop ? null : passStart(1);

  int _passAt(double time) {
    if (!settings.loop) return 0;
    if (_passSeconds(0) <= 0 || _passSeconds(1) <= 0) return 0;
    var k = 0;
    while (passStart(k + 1) <= time) {
      k++;
    }
    return k;
  }

  PracticeState stateAt(double time) {
    if (time < countInSeconds) {
      final m = timeline.measureAt(firstPosition);
      final beats = timeline.timeSignatures[m].beatStarts.length;
      final beatSeconds = countInSeconds / math.max(1, settings.countInBars * beats);
      return PracticeState(
        PracticePhase.countIn,
        firstPosition,
        0,
        scaleOf(0),
        countInBeat: (time / beatSeconds).floor() % beats + 1,
      );
    }
    final k = _passAt(time);
    final scale = scaleOf(k);
    if (!settings.loop && time >= passStart(1)) {
      return PracticeState(PracticePhase.finished, rangeEnd, 0, scale);
    }
    final seconds = timeline.secondsAt(_passFrom(k)) + (time - passStart(k)) * scale;
    final pos = math.min(timeline.positionAtSeconds(seconds), rangeEnd);
    return PracticeState(PracticePhase.playing, pos, k, scale);
  }

  /// The written tempo (in its beat unit) at [position] times [scale].
  double bpmAt(double position, double scale) => timeline.tempos[timeline.measureAt(position)].bpm * scale;

  /// Clicks with `from <= time < to`, in order.
  List<PracticeClick> clicksBetween(double from, double to) {
    final out = <PracticeClick>[];
    if (to <= from) return out;
    // Count-in: full bars in the time signature and tempo of the starting bar.
    if (from < countInSeconds && settings.countInBars > 0) {
      final m = timeline.measureAt(firstPosition);
      final ts = timeline.timeSignatures[m];
      final secondsPerWhole = timeline.secondsPerWhole[m] / scaleOf(0);
      final barLength = timeline.measureLengths[m].toDouble();
      for (var bar = 0; bar < settings.countInBars; bar++) {
        for (final (offset, accent) in _beatGrid(ts)) {
          final t = (bar * barLength + offset) * secondsPerWhole;
          if (t >= from && t < to) out.add(PracticeClick(t, accent, countIn: true));
        }
      }
    }
    if (!settings.click || to <= countInSeconds) return out;
    final n = timeline.measureStarts.length;
    for (var k = _passAt(math.max(from, countInSeconds)); ; k++) {
      final start = passStart(k);
      if (start >= to || (!settings.loop && k > 0)) break;
      final scale = scaleOf(k);
      final passFrom = _passFrom(k);
      final passSeconds = timeline.secondsAt(passFrom);
      for (var m = timeline.measureAt(passFrom); m < n; m++) {
        final barStart = timeline.measureStarts[m].toDouble();
        if (barStart >= rangeEnd - 1e-9) break;
        final ts = timeline.timeSignatures[m];
        for (final (offset, accent) in _beatGrid(ts)) {
          final pos = barStart + offset;
          if (pos < passFrom - 1e-9 || pos >= rangeEnd - 1e-9) continue;
          final t = start + (timeline.secondsAt(pos) - passSeconds) / scale;
          if (t >= to) break;
          if (t >= from) out.add(PracticeClick(t, accent));
        }
      }
      if (passStart(k + 1) <= start) break;
    }
    return out;
  }

  Iterable<(double, ClickAccent)> _beatGrid(TimeSignature ts) sync* {
    final sub = math.max(1, settings.clickSubdivision);
    final starts = ts.beatStarts;
    final lengths = ts.beatLengths;
    for (var b = 0; b < starts.length; b++) {
      final s = starts[b].toDouble();
      final len = lengths[b].toDouble();
      for (var i = 0; i < sub; i++) {
        yield (s + len * i / sub, i > 0 ? ClickAccent.subdivision : (b == 0 ? ClickAccent.downbeat : ClickAccent.beat));
      }
    }
  }
}
