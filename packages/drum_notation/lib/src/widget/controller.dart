import 'package:flutter/foundation.dart';

import '../engine/timeline.dart';
import '../layout/result.dart';
import '../model/score.dart';

/// Drives the playback cursor. Positions are in whole notes from the start of the score;
/// use [setSeconds] to follow a clock or audio player instead.
class NotationController extends ChangeNotifier {
  double? _position;
  ScoreTimeline? _timeline;

  /// Scroll the view to keep the cursor visible.
  bool followCursor;

  NotationController({this.followCursor = true});

  /// Current cursor position in whole notes, or null when hidden.
  double? get position => _position;

  set position(double? value) {
    if (value == _position) return;
    _position = value;
    notifyListeners();
  }

  void hide() => position = null;

  /// Timeline of the attached score (set by the view).
  ScoreTimeline? get timeline => _timeline;

  void attach(Score score) => _timeline = ScoreTimeline(score);

  /// The attached view's current layout (set by the view), to find notes and bars by time.
  NotationLayout? layout;

  /// The bar [column] is in, from [layout].
  MeasureBox? measureOf(ColumnBox column) {
    for (final system in layout?.systems ?? const <SystemBox>[]) {
      for (final m in system.measures) {
        if (m.index == column.measureIndex) return m;
      }
    }
    return null;
  }

  /// Moves the cursor to [seconds] from the start, following tempo changes.
  void setSeconds(double seconds) {
    final t = _timeline;
    if (t == null) return;
    position = t.positionAtSeconds(seconds);
  }

  void setElapsed(Duration elapsed) => setSeconds(elapsed.inMicroseconds / 1e6);

  /// Moves the cursor to the start of bar [index].
  void seekMeasure(int index) {
    final t = _timeline;
    if (t == null || index < 0 || index >= t.measureStarts.length) return;
    position = t.measureStarts[index].toDouble();
  }

  double? get seconds {
    final t = _timeline;
    final p = _position;
    if (t == null || p == null) return null;
    return t.secondsAt(p);
  }

  double get totalSeconds => _timeline?.totalSeconds ?? 0;
}
