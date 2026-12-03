import '../model/fraction.dart';
import '../model/score.dart';
import '../model/time_signature.dart';

/// Maps musical positions (in whole notes from the start of the score) to seconds,
/// following tempo changes.
class ScoreTimeline {
  /// Start of each bar in whole notes.
  final List<Fraction> measureStarts;
  final List<Fraction> measureLengths;

  /// Seconds per whole note for each bar.
  final List<double> secondsPerWhole;

  /// Time signature and tempo in effect in each bar.
  final List<TimeSignature> timeSignatures;
  final List<Tempo> tempos;

  final List<double> _measureStartSeconds;

  ScoreTimeline._(
    this.measureStarts,
    this.measureLengths,
    this.secondsPerWhole,
    this.timeSignatures,
    this.tempos,
    this._measureStartSeconds,
  );

  factory ScoreTimeline(Score score, {double defaultBpm = 120}) {
    var ts = score.timeSignature;
    var tempo = score.tempo ?? Tempo(defaultBpm);
    var t = Fraction.zero;
    var seconds = 0.0;
    final starts = <Fraction>[];
    final lengths = <Fraction>[];
    final spw = <double>[];
    final startSeconds = <double>[];
    final signatures = <TimeSignature>[];
    final tempos = <Tempo>[];
    for (final m in score.measures) {
      ts = m.timeSignature ?? ts;
      tempo = m.tempo ?? tempo;
      starts.add(t);
      lengths.add(ts.measureLength);
      spw.add(tempo.secondsPerWhole);
      signatures.add(ts);
      tempos.add(tempo);
      startSeconds.add(seconds);
      t = t + ts.measureLength;
      seconds += ts.measureLength.toDouble() * tempo.secondsPerWhole;
    }
    startSeconds.add(seconds);
    return ScoreTimeline._(starts, lengths, spw, signatures, tempos, startSeconds);
  }

  /// Total length in whole notes.
  double get length => measureStarts.isEmpty ? 0 : (measureStarts.last + measureLengths.last).toDouble();

  double get totalSeconds => _measureStartSeconds.last;

  int measureAt(double position) {
    for (var i = measureStarts.length - 1; i >= 0; i--) {
      if (measureStarts[i].toDouble() <= position) return i;
    }
    return 0;
  }

  double secondsAt(double position) {
    if (measureStarts.isEmpty) return 0;
    final i = measureAt(position);
    return _measureStartSeconds[i] + (position - measureStarts[i].toDouble()) * secondsPerWhole[i];
  }

  double positionAtSeconds(double seconds) {
    if (measureStarts.isEmpty) return 0;
    var i = 0;
    for (var m = measureStarts.length - 1; m >= 0; m--) {
      if (_measureStartSeconds[m] <= seconds) {
        i = m;
        break;
      }
    }
    final pos = measureStarts[i].toDouble() + (seconds - _measureStartSeconds[i]) / secondsPerWhole[i];
    return pos.clamp(0, length).toDouble();
  }

  double measureStartSeconds(int index) => _measureStartSeconds[index];
}
