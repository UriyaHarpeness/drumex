import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/foundation.dart' show setEquals;

import 'instruments.dart';
import 'pattern.dart';
import 'tab.dart';
import 'variation/reference.dart';

export 'variation/reference.dart';

part 'variation/idle.dart';
part 'variation/lingo.dart';
part 'variation/operations.dart';
part 'variation/parser.dart';
part 'variation/positions.dart';
part 'variation/selection.dart';

/// What variations can refer to besides the pattern itself.
class VariationContext {
  /// Named parts available to `layer` and `then`.
  final Map<String, Pattern Function()> parts;
  final DrumKit kit;
  final Lingo? lingo;

  VariationContext({this.parts = const {}, this.lingo, DrumKit? kit}) : kit = kit ?? DrumKit.standard();

  Voice voiceOf(String instrument) => kit.instruments[instrument]?.voice ?? Voice.up;
}

/// A parsed variation: one operation per line, applied top to bottom.
class Variation {
  final String source;
  final List<_Op> _ops;

  Variation._(this.source, this._ops);

  /// Parses [source], which can use the names in [lingo]; throws [SourceError] with the line of the
  /// first problem.
  factory Variation.parse(String source, {Lingo? lingo}) {
    final ops = <_Op>[];
    final lines = source.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final raw = lines[i].split('#').first;
      final text = raw.trim();
      if (text.isEmpty) continue;
      if (lingo?.useIn(raw) case final use?) {
        ops.add(Lingo._parse(use, raw, i + 1));
        continue;
      }
      final indent = raw.length - raw.trimLeft().length;
      try {
        ops.add(_Parser(text, i + 1, indent).parse());
      } on SourceError {
        final meant = lingo?._misspelledIn(text);
        if (meant == null) rethrow;
        throw SourceError(
          'unknown change "${meant.typed}" (did you mean "${meant.name}"?)',
          line: i + 1,
          column: indent + 1,
          length: meant.typed.length,
        );
      }
    }
    return Variation._(source, ops);
  }

  bool get isEmpty => _ops.isEmpty;

  /// More bars than anyone practices at once, which only a few repeats on top of each other make.
  static const _maxBars = 1000;

  /// Applies every line in order. [onIdle] hears about lines that changed nothing.
  Pattern apply(Pattern pattern, [VariationContext? context, void Function(IdleChange)? onIdle]) {
    final c = context ?? VariationContext();
    var p = pattern;
    for (final op in _ops) {
      try {
        final before = p;
        p = op.run(p, c);
        if (p.barCount > _maxBars) throw _ApplyError('this makes ${p.barCount} bars; the most is $_maxBars');
        if (onIdle != null && _sameMusic(before, p)) onIdle((line: op.line, reason: _whyIdle(op, before)));
      } on _ApplyError catch (e) {
        throw SourceError(e.message, line: op.line, column: e.span?.$1, length: e.span?.$2);
      }
    }
    return p;
  }
}

/// Parses and applies [source] in one step.
Pattern applyVariation(
  Pattern pattern,
  String source, [
  VariationContext? context,
  void Function(IdleChange)? onIdle,
]) => Variation.parse(source, lingo: context?.lingo).apply(pattern, context, onIdle);

class _ApplyError implements Exception {
  final String message;

  /// 1-based column and length of the words the problem is about.
  final (int, int)? span;
  _ApplyError(this.message, [this.span]);
}

class _Op {
  final int line;
  final Pattern Function(Pattern p, VariationContext c) run;

  /// The notes it picks, and the instrument it adds, to explain why it changed nothing.
  final _Selection? selection;
  final String? adds;

  /// The grid it adds on, for "fill".
  final Fraction? grid;

  _Op(this.line, this.run, {this.selection, this.adds, this.grid});
}

/// Every word that names a kind or style of note, for highlighting and completion.
final Set<String> noteKindWords = {..._kinds.keys, ..._styleWords.keys};

const _verbs = [
  'time',
  'tempo',
  'swing',
  'straight',
  'replace',
  'swap',
  'add',
  'remove',
  'mute',
  'keep',
  'accent',
  'unaccent',
  'ghost',
  'open',
  'close',
  'half-open',
  'flam',
  'drag',
  'ruff',
  'buzz',
  'rimshot',
  'cross-stick',
  'bell',
  'choke',
  'edge',
  'plain',
  'crescendo',
  'decrescendo',
  'diminuendo',
  'dynamic',
  'fill',
  'double',
  'shift',
  'half',
  'play',
  'sticking',
  'lead',
  'repeat',
  'bars',
  'bar',
  'layer',
  'then',
  'use',
];

/// Changes to how a note is played, which can take turns: "accent, ghost sn in turn".
final Set<String> noteTechniques = {
  ..._techniques.keys,
  for (final e in _verbAliases.entries)
    if (_techniques.containsKey(e.value)) e.key,
};

/// Every word that can start a change, for highlighting.
final Set<String> variationVerbs = {
  ..._verbs,
  ..._verbAliases.keys,
  ...{'meter', 'bpm', 'change', 'drop', 'delete', 'move', 'displace', 'stick', 'take', 'cresc', 'dim', 'decresc'},
  ...{'dynamics'},
};

const _stickings = {
  'singles': 'RL',
  'single strokes': 'RL',
  'alternate': 'RL',
  'alternating': 'RL',
  'doubles': 'RRLL',
  'double strokes': 'RRLL',
  'triples': 'RRRLLL',
  'paradiddle': 'RLRRLRLL',
  'paradiddles': 'RLRRLRLL',
  'double paradiddle': 'RLRLRRLRLRLL',
  'triple paradiddle': 'RLRLRLRRLRLRLRLL',
  'paradiddle-diddle': 'RLRRLL',
  'paradiddle diddle': 'RLRRLL',
  'six stroke roll': 'RLLRRL',
};
