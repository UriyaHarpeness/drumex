import 'package:flutter/material.dart';

import '../library/instruments.dart';
import '../library/variation.dart';

enum _Kind { verb, instrument, position, value, word, other }

const _words = {
  'on', 'at', 'with', 'without', 'except', 'but', 'not', 'in', 'bar', 'bars', 'by', 'as', 'and', 'of', //
  'the', 'to', 'for', 'last', 'first', 'odd', 'even', 'earlier', 'later', 'continuous', 'left', 'right',
  'only', 'every', 'a', 'an',
};

const _positionWords = {
  '&', '+', 'e', 'trip', 'let', 'ands', 'offbeats', 'upbeats', 'beat', 'beats', 'downbeats', //
  'backbeat', 'backbeats', 'everywhere', 'all', 'note', 'notes', 'hit', 'hits', 'other', 'dotted',
};

final _beatLabel = RegExp(r'^\d+(e|&|\+|and|a|trip|let)?$');
final _ordinal = RegExp(r'^\d+(st|nd|rd|th)$');
final _value = RegExp(r'^([+-]?\d+%?|\d+/\d+|\(.*\)|\d+-\d+|[RLBrlb]+)$');

/// Colors variation text: the change, instruments, positions and values. [errorLine]
/// (1-based) gets a wavy underline.
TextSpan highlightVariation(String text, ColorScheme scheme, {TextStyle? style, int? errorLine}) {
  final colors = {
    _Kind.verb: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600),
    _Kind.instrument: TextStyle(color: scheme.tertiary),
    _Kind.position: TextStyle(color: scheme.secondary),
    _Kind.value: TextStyle(color: scheme.secondary, fontStyle: FontStyle.italic),
    _Kind.word: TextStyle(color: scheme.onSurfaceVariant),
    _Kind.other: const TextStyle(),
  };
  final lines = text.split('\n');
  final children = <InlineSpan>[];
  for (var l = 0; l < lines.length; l++) {
    final spans = <InlineSpan>[
      for (final (token, kind) in _classify(lines[l])) TextSpan(text: token, style: kind == null ? null : colors[kind]),
    ];
    children.add(
      l + 1 == errorLine
          ? TextSpan(
              children: spans,
              style: TextStyle(
                decoration: TextDecoration.underline,
                decorationStyle: TextDecorationStyle.wavy,
                decorationColor: scheme.error,
              ),
            )
          : TextSpan(children: spans),
    );
    if (l + 1 < lines.length) children.add(const TextSpan(text: '\n'));
  }
  return TextSpan(style: style, children: children);
}

/// Splits a line into tokens (keeping spaces) with their kind; null for spaces.
List<(String, _Kind?)> _classify(String line) {
  final tokens = [for (final m in RegExp(r'\s+|,|[^\s,]+').allMatches(line)) m[0]!];
  final out = <(String, _Kind?)>[];
  var first = true;
  for (var i = 0; i < tokens.length; i++) {
    final token = tokens[i];
    if (token.trim().isEmpty || token == ',') {
      out.add((token, null));
      continue;
    }
    final word = token.toLowerCase();
    if (first) {
      first = false;
      if (variationVerbs.contains(word)) {
        out.add((token, _Kind.verb));
        continue;
      }
    }
    // Instrument names can be up to three words ("hi-hat foot").
    final span = _instrumentSpan(tokens, i);
    if (span > 0) {
      out.add((tokens.sublist(i, i + span).join(), _Kind.instrument));
      i += span - 1;
      continue;
    }
    final kind =
        parseGrid(word) != null || _positionWords.contains(word) || _beatLabel.hasMatch(word) || _ordinal.hasMatch(word)
        ? _Kind.position
        : _value.hasMatch(token)
        ? _Kind.value
        : _words.contains(word)
        ? _Kind.word
        : _Kind.other;
    out.add((token, kind));
  }
  return out;
}

/// How many tokens (including the spaces between words) starting at [i] name an instrument.
int _instrumentSpan(List<String> tokens, int i) {
  for (var words = 3; words >= 1; words--) {
    final parts = <String>[];
    var j = i;
    while (j < tokens.length && parts.length < words) {
      if (tokens[j].trim().isNotEmpty && tokens[j] != ',') parts.add(tokens[j].toLowerCase());
      j++;
    }
    if (parts.length == words && instrumentFor(parts.join(' ')) != null) return j - i;
  }
  return 0;
}

/// A text field controller that highlights variation text as it's typed.
class VariationTextController extends TextEditingController {
  final ColorScheme Function() scheme;
  int? errorLine;

  VariationTextController({super.text, required this.scheme});

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    if (withComposing && value.isComposingRangeValid) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    return highlightVariation(text, scheme(), style: style, errorLine: errorLine);
  }
}
