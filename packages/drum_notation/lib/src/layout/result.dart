import 'dart:math' as math;

import 'dart:ui';

import '../engine/normalize.dart';
import '../engine/timeline.dart';
import '../model/elements.dart';
import '../model/fraction.dart';
import '../model/instrument.dart';
import '../model/time_signature.dart';
import 'commands.dart';

/// An event drawn at a column, identifying its source in the score.
class EventRef {
  final int measureIndex;
  final Voice voice;

  /// Index path into the voice element list (through tuplet children). For
  /// `Measure.combined` bars this indexes the combined list.
  final List<int> path;

  /// The source event, or null for rests.
  final NoteEvent? event;

  /// Written note value drawn at this column (e.g. 1/16) and its augmentation dots.
  final Fraction writtenValue;
  final int dots;

  /// Enclosing tuplets from outermost to innermost, as (actual, normal).
  final List<(int, int)> tuplets;

  /// True when this is a tied continuation of an event that started earlier.
  final bool tiedFromPrevious;

  EventRef(
    this.measureIndex,
    this.voice,
    this.path,
    this.event, {
    required this.writtenValue,
    this.dots = 0,
    this.tuplets = const [],
    this.tiedFromPrevious = false,
  });

  bool get isRest => event == null;

  @override
  String toString() => 'EventRef(bar $measureIndex, ${voice.name}, $path)';
}

/// All events starting at the same time in a bar.
class ColumnBox {
  /// Global id; also the highlight key of the column's draw commands.
  final int id;
  final int measureIndex;

  /// Time within the bar and from the start of the score (whole notes).
  final Fraction localTime;
  final Fraction time;

  /// Notehead reference x (left edge of a normal notehead) in layout coordinates.
  double x = 0;

  /// Index of the system the column is drawn in.
  int system = 0;
  final List<EventRef> events = [];
  final List<NItem> items = [];

  ColumnBox(this.id, this.measureIndex, this.localTime, this.time);

  /// Whether any note (not only rests) starts here.
  bool get hasNotes => items.any((i) => !i.isRest);
}

class MeasureBox {
  final int index;
  final Fraction start;
  final Fraction length;
  double x0 = 0;
  double x1 = 0;

  /// x where the first column may start (after clef/time signature).
  double contentX0 = 0;
  final List<ColumnBox> columns;
  final TimeSignature timeSignature;
  int system = 0;

  MeasureBox(this.index, this.start, this.length, this.columns, this.timeSignature);
}

class SystemBox {
  /// Full vertical extent including everything drawn above/below the staff.
  Rect rect;

  /// y of the top staff line.
  double staffTop;
  final double staffSpace;
  final List<MeasureBox> measures;

  SystemBox(this.rect, this.staffTop, this.staffSpace, this.measures);

  double get staffBottom => staffTop + 4 * staffSpace;
}

/// The result of laying out a score at a given width.
class NotationLayout {
  final Size size;
  final double staffSpace;
  final List<DrawCommand> commands;
  final List<SystemBox> systems;
  final List<ColumnBox> columns;
  final ScoreTimeline timeline;

  /// Height of the header (title, tempo, legend) above the first system.
  final double headerBottom;

  NotationLayout({
    required this.size,
    required this.staffSpace,
    required this.commands,
    required this.systems,
    required this.columns,
    required this.timeline,
    required this.headerBottom,
  });

  /// Locates [position] (whole notes from the start). Returns the system index and x.
  ///
  /// The x passes through every column exactly at its time and moves smoothly in between,
  /// across barlines too, even where notes are spaced unevenly (a wide flam among plain
  /// 16ths). It never moves backwards.
  ({int system, double x})? locate(double position) {
    for (var s = 0; s < systems.length; s++) {
      final path = _paths[s];
      if (path.isEmpty) continue;
      final last = s == systems.length - 1;
      if (position < path.first.t || position > path.last.t || (position == path.last.t && !last)) continue;
      return (system: s, x: _evaluate(path, position));
    }
    return null;
  }

  /// Per system: (time, x, slope) anchors of the cursor path.
  late final List<List<({double t, double x, double m})>> _paths = [for (final s in systems) _path(s)];

  static List<({double t, double x, double m})> _path(SystemBox system) {
    final points = <(double, double)>[];
    for (final m in system.measures) {
      final start = m.start.toDouble();
      if (points.isEmpty && (m.columns.isEmpty || !m.columns.first.localTime.isZero)) {
        points.add((start, m.contentX0));
      }
      for (final c in m.columns) {
        final t = start + c.localTime.toDouble();
        if (points.isNotEmpty && t <= points.last.$1) continue;
        points.add((t, c.x));
      }
    }
    if (system.measures.isEmpty) return const [];
    final lastMeasure = system.measures.last;
    final end = (lastMeasure.start + lastMeasure.length).toDouble();
    if (points.isEmpty || end > points.last.$1) points.add((end, math.max(lastMeasure.x1, points.last.$2)));
    // Monotone cubic (Fritsch-Carlson) slopes: smooth speed changes, no overshoot.
    final n = points.length;
    final d = [for (var k = 0; k + 1 < n; k++) (points[k + 1].$2 - points[k].$2) / (points[k + 1].$1 - points[k].$1)];
    final slopes = List<double>.filled(n, 0);
    if (d.isNotEmpty) {
      slopes[0] = d.first;
      slopes[n - 1] = d.last;
      for (var k = 1; k + 1 < n; k++) {
        final a = d[k - 1];
        final b = d[k];
        slopes[k] = a <= 0 || b <= 0 ? 0 : 2 * a * b / (a + b);
      }
    }
    return [for (var k = 0; k < n; k++) (t: points[k].$1, x: points[k].$2, m: slopes[k])];
  }

  static double _evaluate(List<({double t, double x, double m})> path, double t) {
    if (path.length == 1) return path.first.x;
    var k = 0;
    while (k + 2 < path.length && path[k + 1].t <= t) {
      k++;
    }
    final a = path[k];
    final b = path[k + 1];
    final h = b.t - a.t;
    if (h <= 0) return a.x;
    final u = ((t - a.t) / h).clamp(0.0, 1.0);
    final u2 = u * u;
    final u3 = u2 * u;
    return (2 * u3 - 3 * u2 + 1) * a.x + (u3 - 2 * u2 + u) * h * a.m + (-2 * u3 + 3 * u2) * b.x + (u3 - u2) * h * b.m;
  }

  /// The column sounding at [position] (the last onset at or before it), if any.
  ColumnBox? activeColumn(double position) {
    ColumnBox? best;
    for (final c in columns) {
      if (c.time.toDouble() <= position + 1e-9) {
        best = c;
      } else {
        break;
      }
    }
    if (best == null) return null;
    // Only highlight while the onset's shortest note is still sounding.
    var shortest = double.infinity;
    for (final i in best.items) {
      if (!i.isRest) shortest = shortest < i.duration.toDouble() ? shortest : i.duration.toDouble();
    }
    if (shortest == double.infinity) return null;
    return position - best.time.toDouble() <= shortest + 1e-9 ? best : null;
  }

  /// The last column with notes starting at or before [position]. Unlike [activeColumn]
  /// it stays active until the next onset.
  ColumnBox? onsetAt(double position) {
    ColumnBox? best;
    for (final c in columns) {
      if (c.time.toDouble() > position + 1e-9) break;
      if (c.hasNotes) best = c;
    }
    return best;
  }

  /// The column with notes preceding [c], if any.
  ColumnBox? previousOnset(ColumnBox c) {
    for (var i = columns.indexOf(c) - 1; i >= 0; i--) {
      if (columns[i].hasNotes) return columns[i];
    }
    return null;
  }

  /// The column with notes following [c], if any.
  ColumnBox? nextOnset(ColumnBox c) {
    for (var i = columns.indexOf(c) + 1; i < columns.length; i++) {
      if (columns[i].hasNotes) return columns[i];
    }
    return null;
  }

  MeasureBox measureBox(int index) {
    for (final s in systems) {
      for (final m in s.measures) {
        if (m.index == index) return m;
      }
    }
    throw RangeError.index(index, systems, 'measure');
  }

  /// Horizontal extent of column [c]: from just before its notes to the next onset in the
  /// same bar (or the barline).
  ({int system, double left, double right}) columnSpan(ColumnBox c) {
    final m = measureBox(c.measureIndex);
    final i = m.columns.indexOf(c);
    var right = m.x1;
    for (var j = i + 1; j < m.columns.length; j++) {
      if (m.columns[j].hasNotes) {
        right = m.columns[j].x;
        break;
      }
    }
    return (system: m.system, left: c.x - staffSpace * 0.35, right: right - staffSpace * 0.35);
  }

  /// Horizontal extent of the beat containing [position].
  ({int system, double left, double right})? beatSpan(double position) {
    final bar = timeline.measureAt(position);
    final m = measureBox(bar);
    final local = position - m.start.toDouble();
    final starts = m.timeSignature.beatStarts;
    final lengths = m.timeSignature.beatLengths;
    for (var i = 0; i < starts.length; i++) {
      final a = starts[i].toDouble();
      final b = a + lengths[i].toDouble();
      if (local < a - 1e-9 || local >= b - 1e-9 && i < starts.length - 1) continue;
      final left = i == 0 ? m.contentX0 - staffSpace * 0.5 : locate(m.start.toDouble() + a)!.x - staffSpace * 0.35;
      final right = i == starts.length - 1 ? m.x1 : locate(m.start.toDouble() + b)!.x - staffSpace * 0.35;
      return (system: m.system, left: left, right: right);
    }
    return null;
  }

  SystemBox? systemAt(Offset p) {
    for (final s in systems) {
      if (p.dy >= s.rect.top && p.dy <= s.rect.bottom) return s;
    }
    return null;
  }

  /// The bar closest to [p], which may be outside every system. Null when there are no bars.
  MeasureBox? measureNear(Offset p) {
    double away(double v, double from, double to) => v < from ? from - v : (v > to ? v - to : 0);
    SystemBox? system;
    for (final s in systems) {
      if (s.measures.isEmpty) continue;
      if (system == null || away(p.dy, s.rect.top, s.rect.bottom) < away(p.dy, system.rect.top, system.rect.bottom)) {
        system = s;
      }
    }
    MeasureBox? measure;
    for (final m in system?.measures ?? const <MeasureBox>[]) {
      if (measure == null || away(p.dx, m.x0, m.x1) < away(p.dx, measure.x0, measure.x1)) measure = m;
    }
    return measure;
  }

  /// Finds the closest column to [p] within a system.
  NotationHit? hitTest(Offset p) {
    final s = systemAt(p);
    if (s == null) return null;
    for (final m in s.measures) {
      if (p.dx < m.x0 || p.dx > m.x1) continue;
      ColumnBox? best;
      var bestDist = double.infinity;
      for (final c in m.columns) {
        final d = (c.x + staffSpace * 0.6 - p.dx).abs();
        if (d < bestDist) {
          bestDist = d;
          best = c;
        }
      }
      return NotationHit(m.index, best != null && bestDist < staffSpace * 2 ? best : null, m);
    }
    return null;
  }
}

class NotationHit {
  final int measureIndex;

  /// The column under the pointer, if it was close enough to one.
  final ColumnBox? column;

  final MeasureBox measure;

  NotationHit(this.measureIndex, this.column, this.measure);
}
