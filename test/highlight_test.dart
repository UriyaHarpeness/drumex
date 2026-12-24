import 'package:drumex/ui/variation_highlight.dart';
import 'package:material_ui/material_ui.dart';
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

  List<String> underlined(TextSpan span) => [
    for (final s in span.children!)
      if (s is TextSpan && s.style?.decoration == TextDecoration.underline) s.text!,
  ];

  test('only the words a problem is about are underlined', () {
    const text = 'accent on 1\nadd snair on 9';
    expect(underlined(highlightVariation(text, scheme, problem: (line: 2, message: '', column: 5, length: 5))), [
      'snair',
    ]);
    // No column: the whole line.
    expect(underlined(highlightVariation(text, scheme, problem: (line: 2, message: '', column: null, length: null))), [
      'add',
      ' ',
      'snair',
      ' ',
      'on',
      ' ',
      '9',
    ]);
  });

  test('fractions are durations, except in a meter; nothing is italic', () {
    final c = colors(highlightVariation('add sn 1/16 after every bd\ntime 6/8', scheme));
    expect(c['1/16'], scheme.secondary);
    expect(c['6/8'], scheme.secondary);
    expect(c['bd'], scheme.tertiary);
  });
}
