import 'package:drum_notation/drum_notation.dart' show DrumKit, Dynamic;

import 'instruments.dart';
import 'variation.dart';

/// Something that can come next in a change: [text] replaces the line from [start] to the cursor.
typedef Completion = ({String text, int start, String? hint});

const _maxCompletions = 14;

/// Changes most often wanted, offered on an empty line.
const _commonVerbs = [
  'replace', 'add', 'remove', 'accent', 'ghost', 'open', 'fill', 'double', 'sticking', 'time', 'swing', 'repeat', //
];

const _grids = ['16ths', '8ths', 'triplets', '32nds', 'sextuplets', 'quintuplets'];
const _positions = [
  'beats', 'backbeats', 'offbeats', '1', '2 and 4', 'every 8th', 'every 16th', 'every triplet', 'every other', //
  'last 1/16', 'last beat', '4&', 'e and a', 'everywhere',
];
const _everyWhat = ['8th', '16th', 'triplet', 'beat', '3rd note', 'other 8th', 'dotted 8th'];
const _lastWhat = ['1/16', '1/8', 'triplet', 'beat', '2 16ths'];
const _bars = ['last bar', 'bar 1', 'bar 2', 'bars 1-2', 'odd bars', 'even bars', 'every 4th bar'];
const _kinds = ['accented', 'unaccented', 'ghost', 'plain', 'flam', 'buzz', 'left-hand', 'right-hand'];
const _techniques = ['ghost', 'accented', 'flam', 'buzz', 'rimshot', 'cross-stick'];

/// What each change starts with, for those that don't start with an instrument.
const _objects = <String, List<String>>{
  'time': ['3/4', '4/4', '5/4', '6/8', '7/8', '12/8'],
  'tempo': ['80%', '90%', '+10', '-10'],
  'swing': ['16ths'],
  'keep': ['only'],
  'fill': _grids,
  'play': _grids,
  'half': ['time'],
  'lead': ['left'],
  'repeat': ['2', '3', '4'],
  'bars': ['1-2', '1-4'],
  'sticking': ['singles', 'doubles', 'paradiddle', 'natural', 'off'],
};

const _whole = {'time', 'tempo', 'swing', 'straight', 'half', 'lead', 'repeat', 'bars', 'use', 'layer', 'then'};

/// What could be written at the end of [line] (the text before the cursor). [playing] are the
/// instruments in the pattern, offered first; [parts] are the names `layer` and `use` accept, and
/// [lingo] the names that can be used as changes.
List<Completion> completionsFor(
  String line, {
  Set<String> playing = const {},
  Iterable<String> parts = const [],
  Lingo? lingo,
}) {
  if (line.contains('#')) return const [];
  final typed = RegExp(r'[^\s,]*$').firstMatch(line)![0]!.toLowerCase();
  final start = line.length - typed.length;
  final before = line.substring(0, start).toLowerCase().split(RegExp(r'[\s,]+')).where((w) => w.isNotEmpty).toList();
  final out = <Completion>[];
  final seen = <String>{};
  void offer(Iterable<(String, String?)> options) {
    for (final (text, hint) in options) {
      if (out.length >= _maxCompletions) return;
      if (text.toLowerCase().startsWith(typed) && text != typed && seen.add(text)) {
        out.add((text: text, start: start, hint: hint));
      }
    }
  }

  void words(Iterable<String> options) => offer(options.map((o) => (o, null)));
  void instruments() => offer(_instruments(typed, playing));

  if (lingo != null) {
    // Names can have several words, so they complete the whole line.
    final written = line.trimLeft().toLowerCase();
    for (final Term(:name, :source) in lingo.terms) {
      if (name.toLowerCase().startsWith(written) && name.length > written.length) {
        out.add((text: name, start: line.length - written.length, hint: source.trim()));
      }
    }
    final use = lingo.useIn(line);
    if (use != null && use.end < line.length) {
      if (use.term.takesInstrument) {
        final after = line.substring(use.end).toLowerCase();
        if (RegExp(r'^\s+\S*$').hasMatch(after)) words(const ['on']);
        if (RegExp(r'^\s+on\s+\S*$').hasMatch(after)) instruments();
      }
      return out;
    }
  }

  if (before.isEmpty) {
    if (typed.isEmpty) {
      words(_commonVerbs);
    } else {
      words({..._commonVerbs, ...variationVerbs});
    }
    return out;
  }

  final verb = before.first;
  final last = before.last;
  // Steps that take turns: "accent, ghost sn in turn", "add hh, hf in turn on 8ths".
  final steps = line.contains(',') && !before.contains('turn') && !before.any(const {'on', 'at', 'every'}.contains);
  if (steps && line.substring(0, start).trimRight().endsWith(',')) {
    if (noteTechniques.contains(verb)) {
      words(variationVerbs.where((v) => noteTechniques.contains(v) && !before.contains(v)));
      return out;
    }
    if (verb == 'add' || verb == 'replace') {
      instruments();
      if (verb == 'add') words(_techniques);
      return out;
    }
  }
  final clause = before.lastWhere(
    const {'on', 'at', 'except', 'in', 'with', 'without', 'between'}.contains,
    orElse: () => '',
  );
  if (before.length == 1) {
    if (const {'layer', 'then', 'use'}.contains(verb)) {
      words(parts);
    } else if (_objects[verb] case final options?) {
      words(options);
    } else if (const {'dynamic', 'dynamics'}.contains(verb)) {
      words(Dynamic.values.map((d) => d.name));
    } else if (const {'crescendo', 'decrescendo'}.contains(verb)) {
      words(const ['in', 'from', 'to']);
    } else if (verb != 'straight') {
      if (verb == 'double') words(const ['time']);
      instruments();
      words(verb == 'add' ? _techniques : _kinds);
    }
  } else if (_whole.contains(verb)) {
    return out;
  } else if (const {'on', 'at', 'except'}.contains(last)) {
    words(_positions);
  } else if (last == 'in') {
    if (steps) words(const ['turn']);
    words(_bars);
  } else if (last == 'of') {
    words(before.contains('last') ? const ['beat', 'beats', 'every'] : const ['every']);
  } else if (last == 'every') {
    if (clause == 'in') {
      words(const ['other bar', '2nd bar', '4th bar']);
    } else {
      words(_everyWhat);
      instruments();
    }
  } else if (last == 'last') {
    words(clause == 'in' ? const ['bar'] : _lastWhat);
  } else if (const {'from', 'to'}.contains(last)) {
    words(Dynamic.values.map((d) => d.name));
  } else if (last == 'by') {
    words(const ['1/16', '1/32', '1/8', 'triplet']);
  } else if (last == 'as') {
    words(_grids);
  } else if (const {'with', 'without', 'between'}.contains(last) || noteKindWords.contains(last)) {
    instruments();
    if (verb == 'fill') words(_techniques);
  } else if (last == 'and') {
    if (const {'on', 'at', 'except'}.contains(clause)) {
      words(_positions);
    } else {
      instruments();
    }
  } else {
    // Something complete came before: a new clause, or the rest of the change.
    if (steps && (verb == 'add' || verb == 'replace' || noteTechniques.contains(verb))) words(const ['in turn']);
    const usual = ['on', 'in', 'with', 'without', 'except'];
    final missing = switch (verb) {
      'replace' || 'change' || 'fill' when !before.contains('with') => const ['with'],
      'swap' when !before.contains('and') => const ['and'],
      'play' when !before.contains('as') => const ['as'],
      'double' || 'shift' when !before.contains('by') => const ['by', 'on', 'in'],
      'keep' => const ['and'],
      'crescendo' || 'decrescendo' => const ['in', 'from', 'to', 'on'],
      _ => usual,
    };
    words(missing.where((w) => !before.contains(w) || w == 'and' || w == 'with' && verb == 'replace'));
  }
  return out;
}

final _names = {for (final e in DrumKit.standard().instruments.entries) e.key: e.value.name};

/// Instruments with a name starting with [typed], those already [playing] first.
Iterable<(String, String?)> _instruments(String typed, Set<String> playing) sync* {
  final ids = [...instrumentAliases.keys.where(playing.contains), ...instrumentAliases.keys.whereNot(playing.contains)];
  for (final id in ids) {
    final alias = instrumentAliases[id]!.where((a) => a.startsWith(typed)).firstOrNull;
    if (alias != null) yield (alias, _names[id]);
  }
}

extension on Iterable<String> {
  Iterable<String> whereNot(bool Function(String) test) => where((s) => !test(s));
}
