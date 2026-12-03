import 'package:flutter/painting.dart';

/// Measures text with a cache; layout and painting must agree on sizes.
class TextMeasurer {
  final Map<(String, TextStyle), TextPainter> _cache = {};

  TextPainter painter(String text, TextStyle style) => _cache.putIfAbsent((text, style), () {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    return tp;
  });

  Size size(String text, TextStyle style) => painter(text, style).size;

  /// Distance from the top of the text box to the alphabetic baseline.
  double baseline(String text, TextStyle style) =>
      painter(text, style).computeDistanceToActualBaseline(TextBaseline.alphabetic);

  void dispose() {
    for (final tp in _cache.values) {
      tp.dispose();
    }
    _cache.clear();
  }
}
