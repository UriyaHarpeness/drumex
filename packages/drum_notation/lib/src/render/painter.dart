import 'package:flutter/painting.dart';

import '../layout/commands.dart';
import '../layout/text.dart';

const bravuraFamily = 'Bravura';
const bravuraPackage = 'drum_notation';

/// Paints [DrawCommand]s. Keeps glyph and text caches; reuse one instance per view.
class CommandPainter {
  final Map<(int, double, Color), (TextPainter, double)> _glyphs = {};
  final TextMeasurer _text = TextMeasurer();

  /// Paints [commands] in [color]. When [onlyKeys] is given, only commands with those keys
  /// are painted (used to overlay highlighted notes).
  void paint(Canvas canvas, List<DrawCommand> commands, Color color, {Set<int>? onlyKeys, Rect? clip}) {
    final fill = Paint()
      ..color = color
      ..isAntiAlias = true;
    for (final c in commands) {
      if (onlyKeys != null && !onlyKeys.contains(c.key)) continue;
      if (clip != null && !clip.overlaps(c.bounds.inflate(2))) continue;
      switch (c) {
        case GlyphCommand():
          final (tp, baseline) = _glyph(c.glyph.codepoint, c.staffSpace, color);
          tp.paint(canvas, Offset(c.x, c.y - baseline));
        case LineCommand():
          canvas.drawLine(
            c.a,
            c.b,
            Paint()
              ..color = color
              ..strokeWidth = c.width
              ..strokeCap = c.cap,
          );
        case PolygonCommand():
          canvas.drawPath(Path()..addPolygon(c.points, true), fill);
        case PathCommand():
          canvas.drawPath(
            c.toPath(),
            c.stroke
                ? (Paint()
                    ..color = color
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = c.strokeWidth)
                : fill,
          );
        case TextCommand():
          final style = onlyKeys != null ? c.style.copyWith(color: color) : c.style;
          _text.painter(c.text, style).paint(canvas, Offset(c.left, c.y));
      }
    }
  }

  (TextPainter, double) _glyph(int codepoint, double staffSpace, Color color) =>
      _glyphs.putIfAbsent((codepoint, staffSpace, color), () {
        final tp = TextPainter(
          text: TextSpan(
            text: String.fromCharCode(codepoint),
            style: TextStyle(
              fontFamily: bravuraFamily,
              package: bravuraPackage,
              fontSize: staffSpace * 4,
              color: color,
              height: 1,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        return (tp, tp.computeDistanceToActualBaseline(TextBaseline.alphabetic));
      });

  void dispose() {
    for (final (tp, _) in _glyphs.values) {
      tp.dispose();
    }
    _glyphs.clear();
    _text.dispose();
  }
}
