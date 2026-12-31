import 'package:drum_notation/drum_notation.dart' show Dynamic;
import 'package:material_ui/material_ui.dart';

import '../library/instruments.dart';
import '../library/variation.dart';
import 'accents.dart';

/// A problem in variation text: 1-based [line], and the 1-based [column] and [length] of
/// the words it's about when known (otherwise the whole line).
typedef VariationProblem = ({int line, String message, int? column, int? length});

/// Changes that take notes away.
const _removals = {'remove', 'mute', 'drop', 'delete', 'keep'};

/// Changes to the whole piece rather than to some notes; their numbers are amounts, not beats.
const _wholePiece = {
  'time', 'meter', 'tempo', 'bpm', 'swing', 'straight', 'repeat', 'bars', 'bar', 'take', 'lead', 'play', //
  'half', 'layer', 'then', 'use',
};

enum _Kind { edit, removal, whole, term, instrument, position, value, word, comment, other }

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
final _range = RegExp(r'^\d+-\d+$');
final _value = RegExp(r'^([+-]?\d+(\.\d+)?%?|\(.*\)|[RLBrlb]+)$');
final _dynamics = {for (final d in Dynamic.values) d.name};

Map<_Kind, TextStyle> _styles(ColorScheme scheme) {
  final accents = Accents.of(scheme);
  return {
    _Kind.edit: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600),
    _Kind.removal: TextStyle(color: accents.removal, fontWeight: FontWeight.w600),
    _Kind.whole: TextStyle(color: accents.value, fontWeight: FontWeight.w600),
    _Kind.term: TextStyle(color: accents.term, fontWeight: FontWeight.w600),
    _Kind.instrument: TextStyle(color: scheme.tertiary),
    _Kind.position: TextStyle(color: accents.position),
    _Kind.value: TextStyle(color: accents.value),
    _Kind.word: TextStyle(color: scheme.onSurfaceVariant),
    _Kind.comment: TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: 0.7)),
    _Kind.other: const TextStyle(),
  };
}

/// What each color of [highlightVariation] stands for.
List<(String, TextStyle)> variationLegend(ColorScheme scheme) {
  final styles = _styles(scheme);
  return [
    ('changes notes', styles[_Kind.edit]!),
    ('takes notes away', styles[_Kind.removal]!),
    ('changes the whole piece', styles[_Kind.whole]!),
    ('names of your own', styles[_Kind.term]!),
    ('instruments', styles[_Kind.instrument]!),
    ('where', styles[_Kind.position]!),
    ('amounts', styles[_Kind.value]!),
  ];
}

/// Colors variation text: the change by what it does, instruments, positions and values. The words a
/// [problem] is about (or its whole line) get a wavy underline in the error color; the lines of
/// [hints] get a dotted one. A [fragment] is a part of a change without its first word, like "on 2 and 4".
/// The names in [lingo] have a color of their own.
TextSpan highlightVariation(
  String text,
  ColorScheme scheme, {
  TextStyle? style,
  VariationProblem? problem,
  List<VariationProblem> hints = const [],
  bool fragment = false,
  Lingo? lingo,
}) {
  final colors = _styles(scheme);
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
    for (final (token, kind) in _classify(line, fragment: fragment, lingo: lingo)) {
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

/// [text] colored as it would be after [before], the start of the same line.
TextSpan highlightContinuation(String before, String text, ColorScheme scheme, {Lingo? lingo}) {
  final colors = _styles(scheme);
  final children = <InlineSpan>[];
  var offset = 0;
  for (final (token, kind) in _classify('$before$text', lingo: lingo)) {
    final end = offset + token.length;
    if (end > before.length) {
      children.add(
        TextSpan(text: token.substring((before.length - offset).clamp(0, token.length)), style: colors[kind]),
      );
    }
    offset = end;
  }
  return TextSpan(children: children);
}

/// Changes on one line, each colored, with `; ` between them.
TextSpan highlightOnOneLine(String text, ColorScheme scheme, {Lingo? lingo}) => TextSpan(
  children: [
    for (final (i, line) in text.trim().split('\n').indexed) ...[
      if (i > 0) const TextSpan(text: '; '),
      highlightVariation(line.trim(), scheme, lingo: lingo),
    ],
  ],
);

/// What the placeholders in the syntax of a change stand for.
const _placeholders = {
  'change': _Kind.edit,
  'inst': _Kind.instrument, 'insts': _Kind.instrument, 'kind': _Kind.instrument, //
  'where': _Kind.position, 'positions': _Kind.position, 'position': _Kind.position, 'bars': _Kind.position,
  'duration': _Kind.position, 'grid': _Kind.position, 'slots': _Kind.position, 'group': _Kind.position,
};

final _syntaxToken = RegExp(r'<[^>]*>|[\[\]|,]|\s+|[^\s<>\[\]|,]+');

/// Colors the syntax of a change, like `add <inst> on <positions>`: placeholders get
/// the color of what they stand for.
TextSpan highlightSyntax(String syntax, ColorScheme scheme, {TextStyle? style}) {
  final colors = _styles(scheme);
  final tokens = [for (final m in _syntaxToken.allMatches(syntax)) m[0]!];
  final children = <InlineSpan>[];
  var depth = 0;
  // Whether a change can start here: at the start, and at an alternative outside brackets.
  var starts = true;
  var previous = '';
  for (final (i, token) in tokens.indexed) {
    if (token.trim().isEmpty) {
      children.add(TextSpan(text: token));
      continue;
    }
    if (token == '[') depth++;
    if (token == ']') depth--;
    final timeFollows = tokens.elementAtOrNull(i + 2) == 'time';
    final _Kind kind;
    if (const {'[', ']', '|', ','}.contains(token)) {
      kind = _Kind.word;
    } else if (token.startsWith('<')) {
      kind = _placeholders[token.substring(1, token.length - 1)] ?? _Kind.value;
    } else if (starts && variationVerbs.contains(token)) {
      kind = _verbKind(token, scalesTime: timeFollows);
    } else if (token == 'time' && (previous == 'half' || previous == 'double')) {
      kind = _Kind.whole;
    } else if (depth == 0 && previous == ',' && noteTechniques.contains(token)) {
      kind = _Kind.edit;
    } else if (depth > 0 && _placeholders.containsKey(token)) {
      kind = _placeholders[token]!;
    } else {
      kind = _classify(token, fragment: true).single.$2 ?? _Kind.other;
    }
    children.add(TextSpan(text: token, style: colors[kind]));
    starts = token == '|' && depth == 0;
    previous = token;
  }
  return TextSpan(style: style, children: children);
}

final _quoted = RegExp('"([^"]+)"');

/// Prose with the variation text it quotes colored, in [code] style.
TextSpan highlightQuotes(String text, ColorScheme scheme, {TextStyle? style, TextStyle? code}) {
  final children = <InlineSpan>[];
  var from = 0;
  for (final m in _quoted.allMatches(text)) {
    final quote = m[1]!;
    children
      ..add(TextSpan(text: text.substring(from, m.start + 1)))
      // One word, like "drag", is about a kind of note or a position rather than a whole change.
      ..add(highlightVariation(quote, scheme, style: code, fragment: !quote.contains(' ')));
    from = m.end - 1;
  }
  children.add(TextSpan(text: text.substring(from)));
  return TextSpan(style: style, children: children);
}

_Kind _verbKind(String verb, {required bool scalesTime}) {
  if (scalesTime || _wholePiece.contains(verb)) return _Kind.whole;
  return _removals.contains(verb) ? _Kind.removal : _Kind.edit;
}

/// Splits a line into tokens (keeping spaces) with their kind; null for spaces.
List<(String, _Kind?)> _classify(String line, {bool fragment = false, Lingo? lingo}) {
  if (!fragment) {
    if (lingo?.useIn(line) case (:final start, :final end, term: _)?) {
      return [
        if (start > 0) (line.substring(0, start), null),
        (line.substring(start, end), _Kind.term),
        ..._classify(line.substring(end), fragment: true),
      ];
    }
  }
  final hash = line.indexOf('#');
  final code = hash < 0 ? line : line.substring(0, hash);
  final tokens = [for (final m in RegExp(r'\s+|,|[^\s,]+').allMatches(code)) m[0]!];
  final out = <(String, _Kind?)>[];
  String? verb = fragment ? '' : null;
  // "half time" and "double time" are changes of two words.
  final scalesTime = RegExp(r'^\s*(half|double)\s+time\b', caseSensitive: false).hasMatch(code);
  var whole = false;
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
        final kind = _verbKind(word, scalesTime: scalesTime);
        whole = kind == _Kind.whole;
        out.add((token, kind));
        continue;
      }
    } else if (scalesTime && word == 'time') {
      out.add((token, _Kind.whole));
      continue;
    }
    if (changes && i > 0 && noteTechniques.contains(verb)) {
      if (noteTechniques.contains(word) && tokens.sublist(0, i).lastWhere((t) => t.trim().isNotEmpty) == ',') {
        out.add((token, _Kind.edit));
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
    final sticking = verb == 'sticking' || verb == 'stick';
    final _Kind kind;
    if (_fraction.hasMatch(word)) {
      // A meter in "time 6/8"; a duration or grid anywhere else.
      kind = meter ? _Kind.value : _Kind.position;
    } else if (whole && (_value.hasMatch(token) || _range.hasMatch(word))) {
      kind = _Kind.value;
    } else if (parseGrid(word) != null ||
        _positionWords.contains(word) ||
        _beatLabel.hasMatch(word) ||
        _ordinal.hasMatch(word) ||
        word == 'a' && !_isArticle(tokens, i) ||
        _range.hasMatch(word)) {
      kind = _Kind.position;
    } else if (noteKindWords.contains(word) && (fragment || i > 0)) {
      kind = _Kind.instrument;
    } else if (_dynamics.contains(word) || _value.hasMatch(token)) {
      kind = _Kind.value;
    } else if (_words.contains(word)) {
      kind = _Kind.word;
    } else {
      // The name of a sticking, like "paradiddle".
      kind = sticking ? _Kind.value : _Kind.other;
    }
    out.add((token, kind));
  }
  if (hash >= 0) out.add((line.substring(hash), _Kind.comment));
  return out;
}

/// Whether the "a" at [i] is that of "a 16th", rather than the last 16th of a beat.
bool _isArticle(List<String> tokens, int i) {
  final next = tokens.skip(i + 1).where((t) => t.trim().isNotEmpty).firstOrNull?.toLowerCase();
  return next != null && (next == 'beat' || parseGrid(next) != null);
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
  final Lingo? lingo;
  VariationProblem? problem;
  List<VariationProblem> hints = const [];

  VariationTextController({super.text, required this.scheme, this.lingo});

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    if (withComposing && value.isComposingRangeValid) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    return highlightVariation(text, scheme(), style: style, problem: problem, hints: hints, lingo: lingo);
  }
}
