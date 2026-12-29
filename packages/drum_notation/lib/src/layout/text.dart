import 'package:flutter/painting.dart';

/// Measures text with a cache; layout and painting must agree on sizes.
class TextMeasurer {
  final Map<TextStyle, Map<String, TextPainter>> _cache = {};

  /// The same maps by style instance: hashing a whole [TextStyle] costs more than the lookup.
  final Expando<Map<String, TextPainter>> _byInstance = Expando();

  TextPainter painter(String text, TextStyle style) =>
      (_byInstance[style] ??= _cache.putIfAbsent(style, () => {})).putIfAbsent(
        text,
        () => TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
        )..layout(),
      );

  Size size(String text, TextStyle style) => painter(text, style).size;

  /// Distance from the top of the text box to the alphabetic baseline.
  double baseline(String text, TextStyle style) =>
      painter(text, style).computeDistanceToActualBaseline(TextBaseline.alphabetic);

  void dispose() {
    for (final texts in _cache.values) {
      for (final painter in texts.values) {
        painter.dispose();
      }
      texts.clear();
    }
  }
}
