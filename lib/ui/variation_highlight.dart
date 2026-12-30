import 'package:drum_notation/drum_notation.dart' show Dynamic;
import 'package:material_ui/material_ui.dart';

import '../library/instruments.dart';
import '../library/variation.dart';

/// A problem in variation text: 1-based [line], and the 1-based [column] and [length] of
/// the words it's about when known (otherwise the whole line).
typedef VariationProblem = ({int line, String message, int? column, int? length});

enum _Kind { verb, instrument, position, value, word, comment, other }

const _words = {
  'on', 'at', 'with', 'without', 'except', 'but', 'not', 'in', 'bar', 'bars', 'by', 'as', 'and', 'of', //
  'the', 'to', 'for', 'last', 'first', 'odd', 'even', 'earlier', 'later', 'continuous', 'left', 'right',
  'only', 'every', 'a', 'an', 'after', 'before', 'from', 'times', 'x', 'between', 'natural', 'turn', '-',
};

const _positionWords = {
  '&', '+', 'e', 'trip', 'let', 'ands', 'offbeats', 'upbeats', 'beat', 'beats', 'downbeats', //
  'backbeat', 'backbeats', 'everywhere', 'all', 'note', 'notes', 'hit', 'hits', 'other', 'dotted',
};

final _beatLabel = RegExp(r'^\d+(e|&|\+|and|a|trip|let)?$');
final _ordinal = RegExp(r'^\d+(st|nd|rd|th)$');
final _fraction = RegExp(r'^\d+/\d+s?$');
final _value = RegExp(r'^([+-]?\d+%?|\(.*\)|\d+-\d+|[RLBrlb]+)$');
final _dynamics = {for (final d in Dynamic.values) d.name};

/// Colors variation text: the change, instruments, positions and values. The words a
/// [problem] is about (or its whole line) get a wavy underline in the error color; the lines of
/// [hints] get a dotted one.
TextSpan highlightVariation(
  String text,
  ColorScheme scheme, {
  TextStyle? style,
  VariationProblem? problem,
  List<VariationProblem> hints = const [],
}) {
  final colors = {
    _Kind.verb: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600),
    _Kind.instrument: TextStyle(color: scheme.tertiary),
    _Kind.position: TextStyle(color: scheme.secondary),
    _Kind.value: TextStyle(color: scheme.secondary),
    _Kind.word: TextStyle(color: scheme.onSurfaceVariant),
    _Kind.comment: TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: 0.7)),
    _Kind.other: const TextStyle(),
  };
  final error = TextStyle(
    color: scheme.error,
    decoration: TextDecoration.underline,
    decorationStyle: TextDecorationStyle.wavy,
    decorationColor: scheme.error,
  );
  final hinted = {for (final h in hints) h.line};
  final hint = TextStyle(
    decoration: TextDecoration.underline,
    decorationStyle: TextDecorationStyle.dotted,
    decorationColor: scheme.tertiary,
  );
  final lines = text.split('\n');
  final children = <InlineSpan>[];
  for (var l = 0; l < lines.length; l++) {
    final line = lines[l];
    (int, int)? bad;
    if (problem != null && problem.line == l + 1) {
      final column = problem.column;
      bad = column == null ? (0, line.length) : (column - 1, column - 1 + (problem.length ?? 1).clamp(1, line.length));
    }
    var offset = 0;
    for (final (token, kind) in _classify(line)) {
      final end = offset + token.length;
      var base = kind == null ? null : colors[kind];
      if (hinted.contains(l + 1) && kind != _Kind.comment) base = (base ?? const TextStyle()).merge(hint);
      if (bad == null || end <= bad.$1 || offset >= bad.$2) {
        children.add(TextSpan(text: token, style: base));
      } else {
        // Split the token where the problem starts and ends.
        final a = (bad.$1 - offset).clamp(0, token.length);
        final b = (bad.$2 - offset).clamp(0, token.length);
        if (a > 0) children.add(TextSpan(text: token.substring(0, a), style: base));
        children.add(TextSpan(text: token.substring(a, b), style: (base ?? const TextStyle()).merge(error)));
        if (b < token.length) children.add(TextSpan(text: token.substring(b), style: base));
      }
      offset = end;
    }
    if (l + 1 < lines.length) children.add(const TextSpan(text: '\n'));
  }
  return TextSpan(style: style, children: children);
}

/// Splits a line into tokens (keeping spaces) with their kind; null for spaces.
List<(String, _Kind?)> _classify(String line) {
  final hash = line.indexOf('#');
  final code = hash < 0 ? line : line.substring(0, hash);
  final tokens = [for (final m in RegExp(r'\s+|,|[^\s,]+').allMatches(code)) m[0]!];
  final out = <(String, _Kind?)>[];
  String? verb;
  // Until something else comes, words after a comma are more changes ("accent, ghost sn in turn").
  var changes = true;
  for (var i = 0; i < tokens.length; i++) {
    final token = tokens[i];
    if (token.trim().isEmpty || token == ',') {
      out.add((token, null));
      continue;
    }
    final word = token.toLowerCase();
    if (verb == null) {
      verb = word;
      if (variationVerbs.contains(word)) {
        out.add((token, _Kind.verb));
        continue;
      }
    }
    if (changes && i > 0 && noteTechniques.contains(verb)) {
      if (noteTechniques.contains(word) && tokens.sublist(0, i).lastWhere((t) => t.trim().isNotEmpty) == ',') {
        out.add((token, _Kind.verb));
        continue;
      }
      changes = word == '-' || word == 'and';
    }
    // Instrument names can be up to three words ("hi-hat foot").
    final span = _instrumentSpan(tokens, i);
    if (span > 0) {
      out.add((tokens.sublist(i, i + span).join(), _Kind.instrument));
      i += span - 1;
      continue;
    }
    final meter = verb == 'time' || verb == 'meter';
    final _Kind kind;
    if (_fraction.hasMatch(word)) {
      // A meter in "time 6/8"; a duration or grid anywhere else.
      kind = meter ? _Kind.value : _Kind.position;
    } else if (parseGrid(word) != null ||
        _positionWords.contains(word) ||
        _beatLabel.hasMatch(word) ||
        _ordinal.hasMatch(word)) {
      kind = _Kind.position;
    } else if (noteKindWords.contains(word) && i > 0) {
      kind = _Kind.instrument;
    } else if (_dynamics.contains(word) || _value.hasMatch(token)) {
      kind = _Kind.value;
    } else if (_words.contains(word)) {
      kind = _Kind.word;
    } else {
      kind = _Kind.other;
    }
    out.add((token, kind));
  }
  if (hash >= 0) out.add((line.substring(hash), _Kind.comment));
  return out;
}

/// How many tokens (including the spaces between words) starting at [i] name an instrument.
int _instrumentSpan(List<String> tokens, int i) {
  for (var words = 3; words >= 1; words--) {
    final parts = <String>[];
    var j = i;
    while (j < tokens.length && parts.length < words && tokens[j] != ',') {
      if (tokens[j].trim().isNotEmpty) parts.add(tokens[j].toLowerCase());
      j++;
    }
    if (parts.length == words && instrumentFor(parts.join(' ')) != null) return j - i;
  }
  return 0;
}

/// A text field controller that highlights variation text as it's typed.
class VariationTextController extends TextEditingController {
  final ColorScheme Function() scheme;
  VariationProblem? problem;
  List<VariationProblem> hints = const [];

  VariationTextController({super.text, required this.scheme});

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    if (withComposing && value.isComposingRangeValid) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    return highlightVariation(text, scheme(), style: style, problem: problem, hints: hints);
  }
}
