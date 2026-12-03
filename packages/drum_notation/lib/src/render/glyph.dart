/// A point in SMuFL glyph space: staff spaces, y pointing up.
class GlyphPoint {
  final double x;
  final double y;

  const GlyphPoint(this.x, this.y);
}

/// A SMuFL glyph with its bounding box and anchors, all in staff spaces with y pointing up.
class Glyph {
  final String name;
  final int codepoint;
  final double left;
  final double bottom;
  final double right;
  final double top;
  final Map<String, GlyphPoint> anchors;

  const Glyph(this.name, this.codepoint, this.left, this.bottom, this.right, this.top, this.anchors);

  String get char => String.fromCharCode(codepoint);

  double get width => right - left;

  double get height => top - bottom;

  GlyphPoint? anchor(String name) => anchors[name];

  @override
  String toString() => 'Glyph($name)';
}
