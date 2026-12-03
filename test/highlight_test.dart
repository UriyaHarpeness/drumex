import 'package:drumx/ui/variation_highlight.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final scheme = ColorScheme.fromSeed(seedColor: Colors.indigo);

  Map<String, Color?> colors(TextSpan span) {
    final out = <String, Color?>{};
    void visit(InlineSpan s, Color? inherited) {
      if (s is! TextSpan) return;
      final color = s.style?.color ?? inherited;
      if (s.text != null && s.text!.trim().isNotEmpty) out[s.text!] = color;
      for (final c in s.children ?? const <InlineSpan>[]) {
        visit(c, color);
      }
    }

    visit(span, null);
    return out;
  }

  test('changes, instruments, positions and values get their own colors', () {
    final c = colors(highlightVariation('add ghost hi-hat foot on every 3rd 16th in bars 1-2\ntempo 80%', scheme));
    expect(c['add'], scheme.primary);
    expect(c['tempo'], scheme.primary);
    expect(c['hi-hat foot'], scheme.tertiary);
    expect(c['16th'], scheme.secondary);
    expect(c['3rd'], scheme.secondary);
    expect(c['1-2'], scheme.secondary);
    expect(c['80%'], scheme.secondary);
    expect(c['on'], scheme.onSurfaceVariant);
  });

  test('the error line is underlined', () {
    final span = highlightVariation('accent on 1\nadd sn on 9', scheme, errorLine: 2);
    final lines = [
      for (final s in span.children!)
        if (s is TextSpan && s.text != '\n') s,
    ];
    expect(lines[0].style?.decoration, isNull);
    expect(lines[1].style?.decoration, TextDecoration.underline);
  });
}
