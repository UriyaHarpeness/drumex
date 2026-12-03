import 'package:flutter/painting.dart';

import '../render/glyph.dart';

/// A positioned drawing primitive in logical pixels. [key] links it to a time column so it
/// can be highlighted during playback (-1 for none).
sealed class DrawCommand {
  final int key;

  const DrawCommand(this.key);

  DrawCommand translate(Offset by);

  Rect get bounds;
}

/// A SMuFL glyph whose origin (baseline-left) is at [x], [y].
class GlyphCommand extends DrawCommand {
  final Glyph glyph;
  final double x;
  final double y;

  /// Staff space in pixels times any extra scale (e.g. grace notes).
  final double staffSpace;

  const GlyphCommand(this.glyph, this.x, this.y, this.staffSpace, {int key = -1}) : super(key);

  @override
  GlyphCommand translate(Offset by) => GlyphCommand(glyph, x + by.dx, y + by.dy, staffSpace, key: key);

  @override
  Rect get bounds => Rect.fromLTRB(
    x + glyph.left * staffSpace,
    y - glyph.top * staffSpace,
    x + glyph.right * staffSpace,
    y - glyph.bottom * staffSpace,
  );
}

class LineCommand extends DrawCommand {
  final Offset a;
  final Offset b;
  final double width;
  final StrokeCap cap;

  const LineCommand(this.a, this.b, this.width, {this.cap = StrokeCap.butt, int key = -1}) : super(key);

  @override
  LineCommand translate(Offset by) => LineCommand(a + by, b + by, width, cap: cap, key: key);

  @override
  Rect get bounds => Rect.fromPoints(a, b).inflate(width / 2);
}

class PolygonCommand extends DrawCommand {
  final List<Offset> points;

  const PolygonCommand(this.points, {int key = -1}) : super(key);

  @override
  PolygonCommand translate(Offset by) => PolygonCommand([for (final p in points) p + by], key: key);

  @override
  Rect get bounds {
    var r = Rect.fromPoints(points.first, points.first);
    for (final p in points) {
      r = r.expandToInclude(Rect.fromPoints(p, p));
    }
    return r;
  }
}

/// A closed outline of cubic curves (ties, slurs), filled or stroked. Kept as plain data so
/// vector backends (PDF) can draw it too.
class PathCommand extends DrawCommand {
  final Offset start;

  /// Consecutive curves as (control 1, control 2, end).
  final List<(Offset, Offset, Offset)> curves;
  final bool stroke;
  final double strokeWidth;

  const PathCommand(this.start, this.curves, {this.stroke = false, this.strokeWidth = 1, int key = -1}) : super(key);

  Path toPath() {
    final p = Path()..moveTo(start.dx, start.dy);
    for (final (c1, c2, end) in curves) {
      p.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
    }
    return p..close();
  }

  @override
  PathCommand translate(Offset by) => PathCommand(
    start + by,
    [for (final (a, b, c) in curves) (a + by, b + by, c + by)],
    stroke: stroke,
    strokeWidth: strokeWidth,
    key: key,
  );

  @override
  Rect get bounds {
    var r = Rect.fromPoints(start, start);
    for (final (a, b, c) in curves) {
      r = r.expandToInclude(Rect.fromPoints(a, b)).expandToInclude(Rect.fromPoints(c, c));
    }
    return r;
  }
}

/// Text whose top edge is at [y]; [x] is the left, center or right edge according to [align].
class TextCommand extends DrawCommand {
  final String text;
  final double x;
  final double y;
  final TextStyle style;
  final TextAlign align;
  final Size size;

  const TextCommand(this.text, this.x, this.y, this.style, this.size, {this.align = TextAlign.left, int key = -1})
    : super(key);

  double get left => switch (align) {
    TextAlign.center => x - size.width / 2,
    TextAlign.right || TextAlign.end => x - size.width,
    _ => x,
  };

  @override
  TextCommand translate(Offset by) => TextCommand(text, x + by.dx, y + by.dy, style, size, align: align, key: key);

  @override
  Rect get bounds => Rect.fromLTWH(left, y, size.width, size.height);
}
