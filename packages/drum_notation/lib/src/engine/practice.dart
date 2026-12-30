import 'dart:math' as math;

import '../model/elements.dart';
import '../model/fraction.dart';
import '../model/instrument.dart';
import '../model/score.dart';
import '../model/time_signature.dart';
import 'click_pattern.dart';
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

  /// After every [rampEvery] completed loops, raise [tempoScale] by this much (0 disables the
  /// ramp).
  final double rampStep;

  /// Loops played at each tempo of the ramp.
  final int rampEvery;

  /// The ramp stops rising at this tempo scale.
  final double rampTarget;

  /// Bars of clicks before playback starts.
  final int countInBars;

  /// Click along with the music (the count-in always clicks).
  final bool click;

  /// Clicks per beat: 1 for beats only, 2 for eighths in 4/4, 3 for triplets...
  final int clickSubdivision;

  /// Which counts click, and which are accented or softer.
  final ClickPattern clickPattern;

  /// Gap click: the click plays for [gapClickBars] bars, then is silent for [gapSilentBars],
  /// counting bars from the start of playback and on through every loop (so a one-bar loop
  /// clicks some passes and is silent for others). Off when either is 0.
  final int gapClickBars;
  final int gapSilentBars;

  /// Play the notes themselves, through [ClickScheduler.scheduleNote].
  final bool playNotes;

  const PracticeSettings({
    this.fromMeasure,
    this.toMeasure,
    this.loop = false,
    this.tempoScale = 1,
    this.rampStep = 0,
    this.rampEvery = 1,
    this.rampTarget = 1,
    this.countInBars = 0,
    this.click = false,
    this.clickSubdivision = 1,
    this.clickPattern = const ClickPattern(),
    this.gapClickBars = 0,
    this.gapSilentBars = 0,
    this.playNotes = false,
  });

  bool get hasGap => gapClickBars > 0 && gapSilentBars > 0;

  bool get hasRange => fromMeasure != null || toMeasure != null;

  PracticeSettings copyWith({
    int? Function()? fromMeasure,
    int? Function()? toMeasure,
    bool? loop,
    double? tempoScale,
    double? rampStep,
    int? rampEvery,
    double? rampTarget,
    int? countInBars,
    bool? click,
    int? clickSubdivision,
    ClickPattern? clickPattern,
    int? gapClickBars,
    int? gapSilentBars,
    bool? playNotes,
  }) => PracticeSettings(
    fromMeasure: fromMeasure != null ? fromMeasure() : this.fromMeasure,
    toMeasure: toMeasure != null ? toMeasure() : this.toMeasure,
    loop: loop ?? this.loop,
    tempoScale: tempoScale ?? this.tempoScale,
    rampStep: rampStep ?? this.rampStep,
    rampEvery: rampEvery ?? this.rampEvery,
    rampTarget: rampTarget ?? this.rampTarget,
    countInBars: countInBars ?? this.countInBars,
    click: click ?? this.click,
    clickSubdivision: clickSubdivision ?? this.clickSubdivision,
    clickPattern: clickPattern ?? this.clickPattern,
    gapClickBars: gapClickBars ?? this.gapClickBars,
    gapSilentBars: gapSilentBars ?? this.gapSilentBars,
    playNotes: playNotes ?? this.playNotes,
  );

  /// These settings with what [other] sounds like: its click and notes, but not its bars or tempo.
  PracticeSettings withSoundsOf(PracticeSettings other) => copyWith(
    click: other.click,
    clickSubdivision: other.clickSubdivision,
    clickPattern: other.clickPattern,
    gapClickBars: other.gapClickBars,
    gapSilentBars: other.gapSilentBars,
    playNotes: other.playNotes,
  );

  @override
  bool operator ==(Object other) =>
      other is PracticeSettings &&
      other.fromMeasure == fromMeasure &&
      other.toMeasure == toMeasure &&
      other.loop == loop &&
      other.tempoScale == tempoScale &&
      other.rampStep == rampStep &&
      other.rampEvery == rampEvery &&
      other.rampTarget == rampTarget &&
      other.countInBars == countInBars &&
      other.click == click &&
      other.clickSubdivision == clickSubdivision &&
      other.clickPattern == clickPattern &&
      other.gapClickBars == gapClickBars &&
      other.gapSilentBars == gapSilentBars &&
      other.playNotes == playNotes;

  @override
  int get hashCode => Object.hash(
    fromMeasure,
    toMeasure,
    loop,
    tempoScale,
    rampStep,
    rampEvery,
    rampTarget,
    countInBars,
    click,
    clickSubdivision,
    clickPattern,
    gapClickBars,
    gapSilentBars,
    playNotes,
  );
}

enum PracticePhase { countIn, playing, finished }

/// A metronome click at [time] seconds after playback started.
class PracticeClick {
  final double time;

  /// Never [BeatLevel.off]; subdivisions are [BeatLevel.soft].
  final BeatLevel level;
  final bool countIn;

  /// 1-based beat in the bar, for clicks on a beat.
  final int? beat;

  /// Whether this only divides a beat, rather than being a count of its own.
  final bool isSubdivision;

  const PracticeClick(this.time, this.level, {this.countIn = false, this.beat, bool? isSubdivision})
    : isSubdivision = isSubdivision ?? beat == null;

  @override
  String toString() =>
      'PracticeClick(${time.toStringAsFixed(3)}, ${isSubdivision ? 'subdivision' : level.name}${countIn ? ', count-in' : ''})';
}

/// A note to play at [time] seconds after playback started.
class PracticeNote {
  final double time;
  final String instrument;

  /// 0 to 1: about 0.3 for a ghost note, 0.75 for a plain one, 1 for an accent.
  final double velocity;

  /// The instrument's modifiers (rimshot, cross stick, open, bell...), for choosing a sound.
  final Set<NoteModifier> modifiers;

  /// Whether this is a buzz (multiple-bounce) stroke.
  final bool buzz;

  const PracticeNote(this.time, this.instrument, this.velocity, {this.modifiers = const {}, this.buzz = false});

  @override
  String toString() => 'PracticeNote(${time.toStringAsFixed(3)}, $instrument, ${velocity.toStringAsFixed(2)})';
}

/// A note in the score: [position] in whole notes, [lead] seconds early (grace notes).
class _Onset {
  final double position;
  final double lead;
  final String instrument;
  final double velocity;
  final Set<NoteModifier> modifiers;
  final bool buzz;

  const _Onset(this.position, this.instrument, this.velocity, this.modifiers, {this.lead = 0, this.buzz = false});
}

/// Every note in [score] in time order, with grace notes and rolls written out.
List<_Onset> _onsets(Score score, ScoreTimeline timeline) {
  final out = <_Onset>[];
  for (var m = 0; m < score.measures.length; m++) {
    final measure = score.measures[m];
    final start = timeline.measureStarts[m];
    final voices = measure.combined != null ? [measure.combined!] : [measure.up, measure.down];
    for (final voice in voices) {
      final tied = <String>{};
      void walk(List<VoiceElement> elements, Fraction at, Fraction ratio) {
        for (final e in elements) {
          switch (e) {
            case Rest():
              tied.clear();
              at = at + e.duration * ratio;
            case Tuplet():
              walk(e.children, at, ratio * e.ratio);
              at = at + e.duration * ratio;
            case NoteEvent():
              final pos = (start + at).toDouble();
              final length = (e.duration * ratio).toDouble();
              final accented =
                  e.articulations.contains(Articulation.accent) || e.articulations.contains(Articulation.marcato);
              for (final n in e.notes) {
                if (tied.contains(n.instrument)) continue;
                final velocity = n.has(NoteModifier.ghost) ? 0.3 : (accented ? 1.0 : 0.75);
                final roll = e.roll;
                if (roll == null) {
                  out.add(_Onset(pos, n.instrument, velocity, n.modifiers));
                } else if (roll.type == RollType.buzz && n.instrument == Drums.snare) {
                  // A short buzzed snare note is a single press stroke; longer ones repeat every 16th.
                  if (length <= 1 / 8 + 1e-9) {
                    out.add(_Onset(pos, n.instrument, velocity, n.modifiers, buzz: true));
                  } else {
                    for (var t = 0.0; t < length - 1e-9; t += 1 / 16) {
                      out.add(
                        _Onset(pos + t, n.instrument, t == 0 ? velocity : velocity * 0.8, n.modifiers, buzz: true),
                      );
                    }
                  }
                } else {
                  // Measured rolls by their slashes (one slash is 8ths); non-snare buzzes as 32nds.
                  final step = roll.type == RollType.buzz ? 1 / 32 : 1 / (4 << roll.strokes.clamp(1, 4));
                  for (var t = 0.0; t < length - 1e-9; t += step) {
                    out.add(_Onset(pos + t, n.instrument, t == 0 ? velocity : velocity * 0.6, n.modifiers));
                  }
                }
              }
              final grace = e.grace;
              if (grace != null && e.notes.isNotEmpty) {
                final instrument = grace.instrument ?? e.notes.first.instrument;
                for (var i = 0; i < grace.count; i++) {
                  // Grace notes just before the beat: a flam about 30 ms early, drags closer together.
                  final lead = (grace.count - i) * (grace.count == 1 ? 0.03 : 0.045);
                  out.add(_Onset(pos, instrument, 0.35, const {}, lead: lead));
                }
              }
              tied
                ..clear()
                ..addAll(e.tie ? e.notes.map((n) => n.instrument) : const <String>[]);
              at = at + e.duration * ratio;
          }
        }
      }

      walk(voice, Fraction.zero, Fraction.one);
    }
  }
  out.sort((a, b) => (a.position - a.lead).compareTo(b.position - b.lead));
  return out;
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

  /// Identifies the run: plans made by [withSoundsOf] share it, as they are the same music at the
  /// same times.
  final Object run;

  final List<double> _passStarts = [];

  final Score _score;
  List<_Onset>? _notes;

  /// First and last bar of the range, and the bar the first pass starts in.
  final int _fromBar;
  final int _toBar;
  final int _firstBar;

  PracticePlan._(
    this._score,
    this.timeline,
    this.settings,
    this.rangeStart,
    this.rangeEnd,
    this.firstPosition,
    this.countInSeconds,
    this._fromBar,
    this._toBar,
    this._firstBar, {
    Object? run,
  }) : run = run ?? Object();

  factory PracticePlan(Score score, PracticeSettings settings, {double? startPosition, ScoreTimeline? timeline}) {
    final t = timeline ?? ScoreTimeline(score);
    final n = t.measureStarts.length;
    if (n == 0) return PracticePlan._(score, t, settings, 0, 0, 0, 0, 0, 0, 0);
    final from = (settings.fromMeasure ?? 0).clamp(0, n - 1);
    final to = (settings.toMeasure ?? n - 1).clamp(from, n - 1);
    final start = t.measureStarts[from].toDouble();
    final end = (t.measureStarts[to] + t.measureLengths[to]).toDouble();
    var first = startPosition ?? start;
    if (first < start || first >= end - 1e-9) first = start;
    final m = t.measureAt(first);
    final countIn =
        settings.countInBars * t.measureLengths[m].toDouble() * t.secondsPerWhole[m] / _clampScale(settings.tempoScale);
    return PracticePlan._(score, t, settings, start, end, first, countIn, from, to, m);
  }

  /// The same run with the click and notes of [other].
  PracticePlan withSoundsOf(PracticeSettings other) => PracticePlan._(
    _score,
    timeline,
    settings.withSoundsOf(other),
    rangeStart,
    rangeEnd,
    firstPosition,
    countInSeconds,
    _fromBar,
    _toBar,
    _firstBar,
    run: run,
  ).._notes = _notes;

  static double _clampScale(double s) => math.max(s, 0.05);

  /// Tempo scale of pass [k].
  double scaleOf(int k) {
    final s = settings;
    if (s.rampStep <= 0 || !s.loop) return _clampScale(s.tempoScale);
    final raises = k ~/ math.max(1, s.rampEvery);
    return _clampScale(math.min(math.max(s.rampTarget, s.tempoScale), s.tempoScale + raises * s.rampStep));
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
        for (final (offset, level, beat, isSubdivision) in _beatGrid(ts)) {
          final t = (bar * barLength + offset) * secondsPerWhole;
          if (t < from || t >= to) continue;
          // Beats that are off still count in, so the count-in is always complete.
          final heard = level == BeatLevel.off ? BeatLevel.normal : level;
          out.add(PracticeClick(t, heard, countIn: true, beat: beat, isSubdivision: isSubdivision));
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
        if (isSilentBar(k, m)) continue;
        final ts = timeline.timeSignatures[m];
        for (final (offset, level, beat, isSubdivision) in _beatGrid(ts)) {
          if (level == BeatLevel.off) continue;
          final pos = barStart + offset;
          if (pos < passFrom - 1e-9 || pos >= rangeEnd - 1e-9) continue;
          final t = start + (timeline.secondsAt(pos) - passSeconds) / scale;
          if (t >= to) break;
          if (t >= from) out.add(PracticeClick(t, level, beat: beat, isSubdivision: isSubdivision));
        }
      }
      if (passStart(k + 1) <= start) break;
    }
    return out;
  }

  /// Bars played before bar [measure] of pass [pass], counting from the start of playback.
  int barsBefore(int pass, int measure) {
    if (pass == 0) return measure - _firstBar;
    return (_toBar - _firstBar + 1) + (pass - 1) * (_toBar - _fromBar + 1) + (measure - _fromBar);
  }

  /// Whether the gap click is silent in bar [measure] of pass [pass].
  bool isSilentBar(int pass, int measure) {
    final s = settings;
    if (!s.hasGap) return false;
    final cycle = s.gapClickBars + s.gapSilentBars;
    return barsBefore(pass, measure) % cycle >= s.gapClickBars;
  }

  /// Notes with `from <= time < to`, in order (none unless [PracticeSettings.playNotes]).
  List<PracticeNote> notesBetween(double from, double to) {
    final out = <PracticeNote>[];
    if (!settings.playNotes || to <= from || to <= countInSeconds - 0.1) return out;
    final notes = _notes ??= _onsets(_score, timeline);
    for (var k = _passAt(math.max(from, countInSeconds)); ; k++) {
      final start = passStart(k);
      if (start - 0.1 >= to || (!settings.loop && k > 0)) break;
      final scale = scaleOf(k);
      final passFrom = _passFrom(k);
      final passSeconds = timeline.secondsAt(passFrom);
      for (final n in notes) {
        if (n.position < passFrom - 1e-9 || n.position >= rangeEnd - 1e-9) continue;
        final t = start + (timeline.secondsAt(n.position) - passSeconds) / scale - n.lead;
        if (t >= from && t < to) {
          out.add(PracticeNote(t, n.instrument, n.velocity, modifiers: n.modifiers, buzz: n.buzz));
        }
      }
      if (passStart(k + 1) <= start) break;
    }
    out.sort((a, b) => a.time.compareTo(b.time));
    return out;
  }

  /// The clicks of a bar: offset in whole notes, level, 1-based beat (null between beats), and
  /// whether it is only a subdivision. Beats that are off are included, for the count-in.
  Iterable<(double, BeatLevel, int?, bool)> _beatGrid(TimeSignature ts) sync* {
    final sub = math.max(1, settings.clickSubdivision);
    final levels = settings.clickPattern.levelsFor(ts);
    var first = 0;
    for (final (b, length) in ts.groups.indexed) {
      // Ticks fine enough for both the beat's counts and its subdivisions, which may coincide.
      for (var tick = 0; tick < length * sub; tick++) {
        final level = tick % sub == 0 ? levels[first + tick ~/ sub] : BeatLevel.off;
        final offset = (first + tick / sub) / ts.beatValue;
        if (tick == 0 || level != BeatLevel.off) {
          yield (offset, level, tick == 0 ? b + 1 : null, false);
        } else if (tick % length == 0) {
          yield (offset, BeatLevel.soft, null, true);
        }
      }
      first += length;
    }
  }
}
