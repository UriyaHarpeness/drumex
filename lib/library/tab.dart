import 'package:drum_notation/drum_notation.dart';

import 'instruments.dart';
import 'pattern.dart';

/// A problem in authored text, with a 1-based [line] (and [column] when known) relative to
/// the start of the text.
class SourceError implements Exception {
  final String message;
  final int line;
  final int? column;

  /// How many characters from [column] the problem covers.
  final int? length;

  const SourceError(this.message, {required this.line, this.column, this.length});

  SourceError shifted(int lines) => SourceError(message, line: line + lines, column: column, length: length);

  @override
  String toString() => 'line $line${column == null ? '' : ':$column'}: $message';
}

/// Parses a drum tab into a [Pattern].
///
/// ```text
/// time 4/4
/// hh | x.x.x.x. x.x.x.x. |
/// sn | .... x... .... x... |
/// bd | x... .... x.x. .... |
/// ```
///
/// Each row is one instrument; bars are separated by `|`. Inside a bar, spaces separate
/// beats and the number of characters in a beat sets its subdivision (`xxx` is a triplet,
/// `xxxxx` a quintuplet). A bar without spaces is split evenly over the beats. Prefix a
/// group with `2:` to stretch it over two beats (`2:xxx` is three over two). A `st` row
/// adds sticking. A blank line, or a row naming an instrument the current line already has,
/// starts a new line of bars, so a long one-instrument exercise is just one row per line.
/// See `docs/authoring.md`.
Pattern parseTab(String text, {TimeSignature time = TimeSignature.fourFour, DrumKit? kit}) {
  final k = kit ?? DrumKit.standard();
  final lines = text.split('\n');
  final hits = <Hit>[];
  final bars = <BarSpec>[];
  var meter = time;
  var offset = Fraction.zero;
  var block = <(int, String, String)>[];

  void flush() {
    if (block.isEmpty) return;
    final parsed = _parseBlock(block, meter, offset, k);
    hits.addAll(parsed.hits);
    bars.addAll(parsed.bars);
    for (final b in parsed.bars) {
      offset = offset + b.length;
    }
    block = [];
  }

  for (var i = 0; i < lines.length; i++) {
    final raw = lines[i];
    final line = raw.split('#').first.trimRight();
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      flush();
      continue;
    }
    final directive = RegExp(r'^time\s+(\d+)\s*/\s*(\d+)(?:\s*\(([\d+\s]+)\))?$').firstMatch(trimmed);
    if (directive != null) {
      flush();
      meter = _meter(directive, i + 1);
      continue;
    }
    final bar = line.indexOf('|');
    if (bar < 0) {
      throw SourceError('expected "name | ... |" or "time 3/4", got "$trimmed"', line: i + 1);
    }
    final name = line.substring(0, bar).trim();
    if (block.any((row) => _rowKey(row.$2) == _rowKey(name))) flush();
    block.add((i + 1, name, line.substring(bar + 1)));
  }
  flush();
  if (bars.isEmpty) throw const SourceError('the tab has no bars', line: 1);
  return Pattern(hits: hits, length: offset, bars: bars, time: bars.first.time);
}

String _rowKey(String name) {
  final lower = name.toLowerCase();
  if (const {'st', 'stick', 'sticking'}.contains(lower)) return 'st';
  return instrumentFor(lower) ?? lower;
}

/// The largest number in a time signature.
const _maxBeats = 64;

TimeSignature _meter(RegExpMatch m, int line) {
  final beats = int.tryParse(m[1]!) ?? 0;
  final value = int.tryParse(m[2]!) ?? 0;
  if (beats < 1 || beats > _maxBeats || value < 1 || value > _maxBeats || (value & (value - 1)) != 0) {
    throw SourceError('"${m[1]}/${m[2]}" is not a valid time signature', line: line);
  }
  final grouping = m[3]?.split('+').map((s) => int.tryParse(s.trim()) ?? 0).toList();
  if (grouping != null && (grouping.contains(0) || grouping.fold<int>(0, (a, b) => a + b) != beats)) {
    throw SourceError('grouping ${grouping.join('+')} does not add up to $beats', line: line);
  }
  return TimeSignature(beats, value, grouping: grouping);
}

/// Parses "4/4" or "7/8 (2+2+3)".
TimeSignature parseMeter(String text, {int line = 1}) {
  final m = RegExp(r'^\s*(\d+)\s*/\s*(\d+)(?:\s*\(([\d+\s]+)\))?\s*$').firstMatch(text);
  if (m == null) throw SourceError('"$text" is not a time signature like 3/4 or 7/8 (2+2+3)', line: line);
  return _meter(m, line);
}

({List<Hit> hits, List<BarSpec> bars}) _parseBlock(
  List<(int, String, String)> rows,
  TimeSignature meter,
  Fraction offset,
  DrumKit kit,
) {
  final hits = <Hit>[];
  final sticking = <Fraction, (String, int, int)>{};
  int? barCount;
  final spans = <int, Map<Voice, List<Fraction>>>{};
  for (final (line, name, body) in rows) {
    final isSticking = const {'st', 'stick', 'sticking'}.contains(name.toLowerCase());
    final instrument = isSticking ? null : instrumentFor(name);
    if (!isSticking && instrument == null) {
      final hint = suggest(name, instrumentNames);
      throw SourceError(
        'unknown instrument "$name"${hint == null ? '' : ' (did you mean "$hint"?)'}',
        line: line,
        column: 1,
      );
    }
    if (instrument != null && !kit.instruments.containsKey(instrument)) {
      throw SourceError('"$name" is not in the drum kit', line: line, column: 1);
    }
    final cells = body.split('|');
    if (cells.isNotEmpty && cells.last.trim().isEmpty) cells.removeLast();
    if (barCount != null && cells.length != barCount) {
      throw SourceError('this row has ${cells.length} bars, the rows above have $barCount', line: line);
    }
    barCount = cells.length;
    var column = name.length + 2;
    var barStart = offset;
    for (var b = 0; b < cells.length; b++) {
      final cell = cells[b];
      final groups = _groups(cell, meter, line, column);
      for (final g in groups) {
        for (var i = 0; i < g.chars.length; i++) {
          final c = g.chars[i];
          final t = barStart + g.start + g.length * Fraction(i, g.chars.length);
          final col = g.column + i;
          if (c == '.' || c == '-' || c == '_') continue;
          if (isSticking) {
            if (!RegExp('[RLrlBb]').hasMatch(c)) {
              throw SourceError('sticking uses R, L or B, not "$c"', line: line, column: col);
            }
            sticking[t] = (c.toUpperCase(), line, col);
          } else {
            hits.add(_hit(instrument!, c, t, line, col));
          }
        }
      }
      if (!isSticking && groups.any((g) => g.custom)) {
        final voice = kit[instrument!].voice;
        final lengths = [for (final g in groups) g.length];
        final existing = spans.putIfAbsent(b, () => {})[voice];
        if (existing != null && !_same(existing, lengths)) {
          throw SourceError('rows of the same voice split bar ${b + 1} differently', line: line);
        }
        spans[b]![voice] = lengths;
      }
      column += cell.length + 1;
      barStart = barStart + meter.measureLength;
    }
  }
  for (final MapEntry(key: t, value: (letter, line, col)) in sticking.entries) {
    final at = [
      for (final h in hits)
        if (h.time == t) h,
    ];
    if (at.isEmpty) throw SourceError('sticking "$letter" has no note under it', line: line, column: col);
    final target = at.firstWhere((h) => kit[h.instrument].voice == Voice.up, orElse: () => at.first);
    hits[hits.indexOf(target)] = target.copyWith(sticking: () => letter);
  }
  return (hits: hits, bars: [for (var b = 0; b < (barCount ?? 0); b++) BarSpec(meter, spans[b] ?? const {})]);
}

bool _same(List<Fraction> a, List<Fraction> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

class _Group {
  final String chars;
  final Fraction start;
  final Fraction length;
  final int column;

  /// Not one beat: spans several beats or the whole bar.
  final bool custom;

  _Group(this.chars, this.start, this.length, this.column, {this.custom = false});
}

List<_Group> _groups(String cell, TimeSignature meter, int line, int column) {
  final beats = meter.beatLengths;
  final starts = meter.beatStarts;
  final tokens = <(String, int)>[];
  for (final m in RegExp(r'\S+').allMatches(cell)) {
    tokens.add((m[0]!, column + m.start + 1));
  }
  if (tokens.isEmpty) {
    throw SourceError('empty bar (use "." for silence)', line: line, column: column);
  }
  if (tokens.length == 1 && !tokens.first.$1.contains(':') && beats.length > 1) {
    final (s, col) = tokens.first;
    if (s.length % beats.length == 0 && _evenBeats(meter)) {
      final per = s.length ~/ beats.length;
      return [
        for (var b = 0; b < beats.length; b++)
          _Group(s.substring(b * per, (b + 1) * per), starts[b], beats[b], col + b * per),
      ];
    }
    return [_Group(s, Fraction.zero, meter.measureLength, col, custom: true)];
  }
  final groups = <_Group>[];
  var beat = 0;
  for (final (token, col) in tokens) {
    var span = 1;
    var chars = token;
    var c = col;
    final m = RegExp(r'^(\d+):(.*)$').firstMatch(token);
    if (m != null) {
      span = int.tryParse(m[1]!) ?? 0;
      chars = m[2]!;
      c += m[1]!.length + 1;
      if (span < 1 || chars.isEmpty) {
        throw SourceError('"$token" needs a beat count and notes, like 2:xxx', line: line, column: col);
      }
    }
    if (beat + span > beats.length) {
      throw SourceError(
        'more beats than the ${meter.beats}/${meter.beatValue} bar has (${beats.length})',
        line: line,
        column: col,
      );
    }
    var length = Fraction.zero;
    for (var b = beat; b < beat + span; b++) {
      length = length + beats[b];
    }
    groups.add(_Group(chars, starts[beat], length, c, custom: span > 1));
    beat += span;
  }
  if (beat != beats.length) {
    throw SourceError(
      'this bar has $beat of ${beats.length} beats; separate beats with spaces',
      line: line,
      column: column + 1,
    );
  }
  return groups;
}

bool _evenBeats(TimeSignature meter) => meter.beatLengths.toSet().length == 1;

/// A cell: one character per [grid] slot on [instrument] (like `x..` for three 16ths),
/// as a stream that repeats until it lines up with bars of [time].
Pattern parseCell(
  String cell,
  String instrument,
  Fraction grid, {
  TimeSignature time = TimeSignature.fourFour,
  int line = 1,
}) {
  final chars = cell.replaceAll(RegExp(r'\s'), '');
  if (chars.isEmpty) throw SourceError('empty cell', line: line);
  final hits = <Hit>[];
  for (var i = 0; i < chars.length; i++) {
    final c = chars[i];
    if (c == '.' || c == '-' || c == '_') continue;
    hits.add(_hit(instrument, c, grid.scale(i), line, i + 1));
  }
  return Pattern(hits: hits, length: grid.scale(chars.length), time: time);
}

Hit _hit(String instrument, String c, Fraction t, int line, int col) {
  final cymbal = isCymbal(instrument);
  final hihat = instrument == Drums.hihat;
  final accent = c != c.toLowerCase();
  final arts = accent ? const {Articulation.accent} : const <Articulation>{};
  switch (c.toLowerCase()) {
    case 'x':
      return Hit(instrument, t, articulations: arts);
    case 'o':
      return Hit(instrument, t, articulations: arts, modifiers: hihat ? const {NoteModifier.open} : const {});
    case '+':
      return Hit(instrument, t, modifiers: const {NoteModifier.closed});
    case 'h':
      return Hit(instrument, t, articulations: arts, modifiers: const {NoteModifier.halfOpen});
    case 'g':
      return Hit(instrument, t, modifiers: const {NoteModifier.ghost});
    case 'f':
      return Hit(instrument, t, articulations: arts, grace: Grace.flam);
    case 'd':
      return Hit(instrument, t, articulations: arts, grace: Grace.drag);
    case 'z':
      return Hit(instrument, t, articulations: arts, buzz: true);
    case 'r':
      return Hit(instrument, t, articulations: arts, modifiers: const {NoteModifier.rimshot});
    case 'c':
      return Hit(instrument, t, articulations: arts, modifiers: const {NoteModifier.crossStick});
    case 'b' when cymbal:
      return Hit(instrument, t, articulations: arts, modifiers: const {NoteModifier.bell});
    case 'k' when cymbal:
      return Hit(instrument, t, articulations: arts, modifiers: const {NoteModifier.choke});
    case 'e' when cymbal:
      return Hit(instrument, t, articulations: arts, modifiers: const {NoteModifier.edge});
  }
  throw SourceError(
    '"$c" is not a stroke; use x X o g f d z r c (or b k e on cymbals) and . for silence',
    line: line,
    column: col,
  );
}
