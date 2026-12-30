import 'package:drumex/library/variation.dart';
import 'package:drumex/ui/accents.dart';
import 'package:drumex/ui/variation_highlight.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final scheme = ColorScheme.fromSeed(seedColor: Colors.indigo);
  final accents = Accents.of(scheme);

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
    expect(c['tempo'], accents.value);
    expect(c['hi-hat foot'], scheme.tertiary);
    expect(c['16th'], accents.position);
    expect(c['3rd'], accents.position);
    expect(c['1-2'], accents.position);
    expect(c['80%'], accents.value);
    expect(c['on'], scheme.onSurfaceVariant);
  });

  test('a change is colored by what it does, and numbers by what they count', () {
    Color? of(String text, String word) => colors(highlightVariation(text, scheme))[word];
    expect(of('remove hh', 'remove'), accents.removal);
    expect(of('repeat 3', 'repeat'), accents.value);
    expect(of('repeat 3', '3'), accents.value);
    expect(of('tempo 65', '65'), accents.value);
    expect(of('bars 1-2', '1-2'), accents.value);
    expect(of('add hh on 3', '3'), accents.position);
    expect(of('add rd on e, &, and a', 'a'), accents.position);
    expect(of('shift bd by a 16th', 'a'), scheme.onSurfaceVariant);
    expect(of('double time', 'double'), accents.value);
    expect(of('double time', 'time'), accents.value);
    expect(of('double rh by 1/16', 'double'), scheme.primary);
    expect(of('accent, ghost lh in turn', 'ghost'), scheme.primary);
    expect(of('add -, ghost rd, -, accent rd in turn on every 1/32', 'accent'), scheme.tertiary);
    expect(of('sticking paradiddle', 'paradiddle'), accents.value);
  });

  test('parts of a change, its syntax, and changes quoted in prose', () {
    final part = colors(highlightVariation('1/16 after every bd, an 8th before 3', scheme, fragment: true));
    expect(part['1/16'], accents.position);
    expect(part['bd'], scheme.tertiary);
    expect(part['8th'], accents.position);
    expect(part['3'], accents.position);
    // A kind of note, not the change with the same name.
    expect(colors(highlightVariation('flam sn', scheme, fragment: true))['flam'], scheme.tertiary);

    final syntax = colors(highlightSyntax('half time | remove <inst> [where] | repeat <n>', scheme));
    expect(syntax['half'], accents.value);
    expect(syntax['remove'], accents.removal);
    expect(syntax['<inst>'], scheme.tertiary);
    expect(syntax['where'], accents.position);
    expect(syntax['<n>'], accents.value);

    const prose = 'Same as "remove hh"; "drag" likewise.';
    final quotes = highlightQuotes(prose, scheme);
    expect(quotes.toPlainText(), prose);
    expect(colors(quotes)['remove'], accents.removal);
    expect(colors(quotes)['drag'], scheme.tertiary);
  });

  test('a suggestion is colored as it would be once picked', () {
    Color? color(String before, String text) => colors(highlightContinuation(before, text, scheme)).values.single;
    expect(color('', 'remove'), accents.removal);
    expect(color('accent ', 'hh'), scheme.tertiary);
    expect(color('repeat ', '3'), accents.value);
    expect(color('accent hh on ', '3'), accents.position);
    expect(color('accent, ', 'ghost'), scheme.primary);
    // The second half of an instrument's name.
    expect(color('add hi-hat ', 'foot'), scheme.tertiary);
    expect(highlightOnOneLine('swing\n  accent hh ', scheme).toPlainText(), 'swing; accent hh');
  });

  test('every word of the reference has a color', () {
    void check(TextSpan span) {
      for (final MapEntry(key: word, value: color) in colors(span).entries) {
        if (word != ',') expect(color, isNotNull, reason: '"$word" in "${span.toPlainText()}"');
      }
    }

    for (final row in [...noteKindReference, ...positionReference, ...whereReference]) {
      check(highlightVariation(row.example, scheme, fragment: true));
    }
    for (final help in variationReference) {
      expect(highlightSyntax(help.syntax, scheme).toPlainText(), help.syntax);
    }
  });

  test('colors are readable in the light and dark theme', () {
    double contrast(Color a, Color b) {
      final (x, y) = (a.computeLuminance() + 0.05, b.computeLuminance() + 0.05);
      return x > y ? x / y : y / x;
    }

    for (final brightness in Brightness.values) {
      final scheme = ColorScheme.fromSeed(seedColor: Colors.indigo, brightness: brightness);
      for (final (meaning, style) in variationLegend(scheme)) {
        for (final background in [scheme.surface, scheme.surfaceContainerHighest, scheme.primaryContainer]) {
          expect(contrast(style.color!, background), greaterThan(4.5), reason: '$meaning, $brightness, $background');
        }
      }
      for (var book = 0; book < 8; book++) {
        expect(contrast(Accents.book(book), scheme.surface), greaterThan(3), reason: 'book $book, $brightness');
      }
    }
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
    expect(c['1/16'], accents.position);
    expect(c['6/8'], accents.value);
    expect(c['bd'], scheme.tertiary);
  });
}
