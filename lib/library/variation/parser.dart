part of '../variation.dart';

class _Parser {
  final String text;
  final int line;

  /// Characters before [text] in its line.
  final int indent;
  final List<String> t;
  final List<(int, int)> _spans;
  int i = 0;

  factory _Parser(String text, int line, [int indent = 0]) {
    final matches = RegExp(r'[^\s,]+').allMatches(text.toLowerCase()).toList();
    return _Parser._(text, line, indent, [for (final m in matches) m[0]!], [for (final m in matches) (m.start, m.end)]);
  }

  _Parser._(this.text, this.line, this.indent, this.t, this._spans);

  /// 1-based column and length covering tokens [from] to [to] (exclusive).
  (int, int)? spanOf(int from, int to) {
    if (_spans.isEmpty) return null;
    final a = from.clamp(0, _spans.length - 1);
    final b = (to - 1).clamp(a, _spans.length - 1);
    return (indent + _spans[a].$1 + 1, _spans[b].$2 - _spans[a].$1);
  }

  /// Fails pointing at tokens [from] to [to]; by default the current one, or the last when
  /// the line ended early.
  Never fail(String message, {int? from, int? to}) {
    final a = from ?? (done ? t.length - 1 : i);
    final span = spanOf(a, to ?? a + 1);
    throw SourceError(message, line: line, column: span?.$1, length: span?.$2);
  }

  /// Whether a comma follows token [k].
  bool _commaAfter(int k) => k + 1 < t.length && text.substring(_spans[k].$2, _spans[k + 1].$1).contains(',');

  String? get peek => i < t.length ? t[i] : null;

  bool accept(String word) {
    if (peek == word) {
      i++;
      return true;
    }
    return false;
  }

  void expect(String word, String usage) {
    if (!accept(word)) fail('expected "$word" — usage: $usage');
  }

  bool get done => i >= t.length;

  void end(String usage) {
    if (!done) fail('unexpected "${t.sublist(i).join(' ')}" — usage: $usage', from: i, to: t.length);
  }

  String rest() => t.sublist(i).join(' ');

  /// The longest instrument name starting here.
  String? instrument() {
    for (var n = 3; n >= 1; n--) {
      if (i + n > t.length || Iterable<int>.generate(n - 1, (k) => i + k).any(_commaAfter)) continue;
      final id = instrumentFor(t.sublist(i, i + n).join(' '));
      if (id != null) {
        i += n;
        return id;
      }
    }
    return null;
  }

  String requireInstrument(String usage) {
    final id = instrument();
    if (id != null) return id;
    if (done) fail('missing instrument — usage: $usage');
    final hint = suggest(peek!, instrumentNames);
    fail('unknown instrument "$peek"${hint == null ? '' : ' (did you mean "$hint"?)'}');
  }

  /// Note kinds before an instrument or "notes": "plain sn", "accented flam sn", "ghost notes".
  /// Consumes nothing unless one of those follows (so "bell" alone stays the ride bell).
  _Kind? kind() {
    final save = i;
    _Kind? out;
    while (!done && _kinds.containsKey(peek)) {
      final k = _kinds[t[i++]]!;
      out = out == null ? k : out.and(k);
    }
    if (out == null) return null;
    if (!done && (_noteWords.contains(peek) || instrumentFor(peek!) != null || _instrumentAhead())) return out;
    i = save;
    return null;
  }

  bool _instrumentAhead() {
    final save = i;
    final found = instrument() != null;
    i = save;
    return found;
  }

  static const _noteWords = {'note', 'notes', 'hit', 'hits', 'stroke', 'strokes'};

  Set<String>? instruments() {
    final out = <String>{};
    while (!done) {
      final save = i;
      if (out.isNotEmpty) accept('and');
      final id = instrument();
      if (id == null) {
        i = save;
        break;
      }
      out.add(id);
    }
    return out.isEmpty ? null : out;
  }

  static const _wordOrdinals = {
    'first': 1,
    'second': 2,
    'third': 3,
    'fourth': 4,
    'fifth': 5,
    'sixth': 6,
    'seventh': 7,
    'eighth': 8,
    'ninth': 9,
    'tenth': 10,
  };

  static const _ordinals = {'other': 2, ..._wordOrdinals};

  int? ordinal() {
    final w = peek;
    if (w == null) return null;
    final n = _ordinals[w] ?? int.tryParse(RegExp(r'^(\d+)(st|nd|rd|th)$').firstMatch(w)?[1] ?? '');
    if (n != null) i++;
    return n;
  }

  /// A grid unit like "16th", "8ths", "triplets", "16th triplets", "quintuplets",
  /// "dotted 8ths".
  Fraction? grid() {
    var w = peek;
    if (w == null) return null;
    final fraction = RegExp(r'^(\d+)/(\d+)s?$').firstMatch(w);
    if (fraction != null) {
      final n = int.parse(fraction[1]!);
      final d = int.parse(fraction[2]!);
      if (n < 1 || d < 1) return null;
      i++;
      return Fraction(n, d);
    }
    w = w.replaceFirst(RegExp(r'-notes?$'), '');
    if (w == 'dotted') {
      final save = i++;
      final g = grid();
      if (g == null || !g.isPowerOfTwo) {
        i = save;
        return null;
      }
      return g * Fraction(3, 2);
    }
    final next = i + 1 < t.length ? t[i + 1] : null;
    Fraction? base = switch (w) {
      'whole' || 'wholes' || '1st' => Fraction(1),
      'half' || 'halves' => Fraction(1, 2),
      'quarter' || 'quarters' || '4th' || '4ths' => Fraction(1, 4),
      '8th' || '8ths' || 'eighth' || 'eighths' => Fraction(1, 8),
      '16th' || '16ths' || 'sixteenth' || 'sixteenths' => Fraction(1, 16),
      '32nd' || '32nds' || '32th' || '32ths' || 'thirty-second' || 'thirty-seconds' => Fraction(1, 32),
      '64th' || '64ths' || 'sixty-fourth' || 'sixty-fourths' => Fraction(1, 64),
      'triplet' || 'triplets' || '3s' => Fraction(1, 12),
      'sextuplet' || 'sextuplets' || '6s' => Fraction(1, 24),
      'quintuplet' || 'quintuplets' || '5s' => Fraction(1, 20),
      'septuplet' || 'septuplets' || '7s' => Fraction(1, 28),
      _ => null,
    };
    if (base == null) return null;
    i++;
    if ((next == 'triplet' || next == 'triplets') && base.denominator <= 32 && base.isPowerOfTwo) {
      i++;
      base = base * Fraction(2, 3);
    } else if (next == 'note' || next == 'notes') {
      i++;
    }
    return base;
  }

  /// A duration like "16th", "1/8", "2 16ths", "a triplet", "beat".
  Fraction duration(String usage) {
    accept('a');
    accept('an');
    var count = 1;
    final n = int.tryParse(peek ?? '');
    if (n != null && i + 1 < t.length) {
      count = n;
      i++;
    }
    final frac = RegExp(r'^(\d+)/(\d+)$').firstMatch(peek ?? '');
    if (frac != null) {
      i++;
      return Fraction(int.parse(frac[1]!), int.parse(frac[2]!)).scale(count);
    }
    final g = grid();
    if (g != null) return g.scale(count);
    if (accept('beat') || accept('beats')) return Fraction(1, 4).scale(count);
    fail('expected a duration like 16th, 8th, triplet or 1/8 — usage: $usage');
  }

  List<_Pos> positions() {
    final out = <_Pos>[];
    while (!done) {
      if (out.isNotEmpty && !_ofBeat(i) && (accept('and') || accept('&&'))) continue;
      final pos = position();
      if (pos == null) break;
      out.add(pos);
    }
    if (out.isEmpty) {
      fail(done ? 'missing positions after "on". $positionsHelp' : 'unknown position "$peek". $positionsHelp');
    }
    return out;
  }

  /// "and of 2", "e of 3", "a of 4" starting at token [k].
  bool _ofBeat(int k) =>
      k + 2 < t.length &&
      const {'and', '&', '+', 'e', 'a'}.contains(t[k]) &&
      t[k + 1] == 'of' &&
      int.tryParse(t[k + 2]) != null;

  _Pos? position() {
    final from = i;
    final pos = _position();
    if (pos != null && i > from) pos.span = spanOf(from, i);
    return pos;
  }

  /// "1/16 after", "an 8th before", "2 16ths after": a signed offset, or null (consuming nothing).
  Fraction? _offset() {
    final save = i;
    try {
      final d = duration('');
      if (accept('after') || accept('later')) return d;
      if (accept('before') || accept('earlier')) return -d;
    } on SourceError {
      // Not a duration.
    }
    i = save;
    return null;
  }

  _Pos? _position() {
    final offset = _offset();
    if (offset != null) {
      final inner = position() ?? fail('expected a position after the offset, like "every bd" or "2" — $positionsHelp');
      return _Offset(inner, offset);
    }
    if (peek == 'the') {
      final save = i++;
      final pos = position();
      if (pos == null) i = save;
      return pos;
    }
    if (_ofBeat(i)) {
      final label = t[i] == 'and' || t[i] == '+' ? '&' : t[i];
      final beat = int.parse(t[i + 2]);
      final text = t.sublist(i, i + 3).join(' ');
      i += 3;
      return _GridPos(text, (ts) => _labelPoints(ts, beat, label));
    }
    if (accept('last')) return _last();
    // "beat 2" is just "2".
    if ((peek == 'beat' || peek == 'beats') && i + 1 < t.length && int.tryParse(t[i + 1]) != null) i++;
    final grouped = _ofGroup();
    if (grouped != null) return grouped;
    final w = peek;
    if (w == null) return null;
    final m = RegExp(r'^(\d+)(e|&|\+|and|a|trip|let)?$').firstMatch(w);
    if (m != null) {
      i++;
      final beat = int.parse(m[1]!);
      final label = m[2];
      return _GridPos(w, (ts) => _labelPoints(ts, beat, label));
    }
    const labels = {'&', '+', 'e', 'a', 'trip', 'let', 'ands', 'offbeats', 'upbeats'};
    if (labels.contains(w)) {
      i++;
      final label = const {'ands': '&', 'offbeats': '&', 'upbeats': '&'}[w] ?? w;
      return _GridPos(w, (ts) => _labelPoints(ts, null, label));
    }
    if (w == 'beats' || w == 'downbeats') {
      i++;
      return _GridPos(w, (ts) => _labelPoints(ts, null, null));
    }
    if (w == 'backbeat' || w == 'backbeats') {
      i++;
      return _GridPos(w, (ts) {
        final starts = ts.beatStarts;
        return [for (var b = 1; b < starts.length; b += 2) starts[b]];
      });
    }
    if (w == 'everywhere' || w == 'all') {
      i++;
      return _EveryNth(1, null);
    }
    if (w == 'every') {
      i++;
      final start = i;
      // "every 3rd 16th", "every other note", or "every 3 16ths".
      final count = int.tryParse(peek ?? '');
      if (count != null && count > 0 && i + 1 < t.length) i++;
      // "every eighth note" is the note value, like "every sixteenth note".
      final noteValue = peek == 'eighth' && i + 1 < t.length && t[i + 1] == 'note';
      var n = count ?? (noteValue ? null : ordinal()) ?? 1;
      if (accept('note') || accept('notes') || accept('hit') || accept('hits')) return _EveryNth(n, null);
      final kind = this.kind();
      final instruments = this.instruments();
      if (instruments != null || kind != null) {
        _notesWord();
        return _InstPos(instruments, n, kind);
      }
      if (accept('beat') || accept('beats')) {
        return n == 1
            ? _GridPos('every beat', (ts) => _labelPoints(ts, null, null))
            : _GridPos('every $n beats', (ts) {
                final s = ts.beatStarts;
                return [for (var b = 0; b < s.length; b += n) s[b]];
              });
      }
      var g = grid();
      if (g == null && i != start) {
        // "every 16th": the ordinal was the grid.
        i = start;
        n = 1;
        g = grid();
      }
      if (g == null) {
        fail(
          'expected "every 8th", "every 16th", "every triplet", "every 3rd note" or "every sn"',
          from: start - 1,
          to: i + 1,
        );
      }
      if (peek == 'at' && i + 1 < t.length && _fraction.hasMatch(t[i + 1])) {
        i++;
        return _InGroup(g.scale(n), _atList(g.scale(n)));
      }
      return _EveryNth(n, g);
    }
    final g = grid();
    if (g != null) return _EveryNth(1, g);
    final kind = this.kind();
    final inst = instrument();
    if (inst != null || kind != null) {
      _notesWord();
      return _InstPos(inst == null ? null : {inst}, 1, kind);
    }
    return null;
  }

  /// After "last": "1/16", "2 8ths", "beat", or "1/16 of beat 2": the end of the bar or of a beat.
  _Pos _last() {
    final from = i - 1;
    final number = int.tryParse(peek ?? '');
    if (number != null) i++;
    final count = number ?? 1;
    final unit = accept('beat') || accept('beats') ? null : grid();
    if (count < 1 || (unit == null && !const {'beat', 'beats'}.contains(t[i - 1]))) {
      fail(
        peek == 'bar'
            ? 'for the last bar, write "in last bar"'
            : 'expected "last 1/16", "last 2 8ths", "last triplet" or "last beat"',
        from: from,
        to: i < t.length ? i + 1 : i,
      );
    }
    final beats = unit == null ? null : _whichBeats();
    return _GridPos(t.sublist(from, i).join(' '), (ts) => _lastPoints(ts, unit, count, beats));
  }

  /// "of beat 2", "on beats 2 and 4", "of 2", or "of every beat" (an empty list); null (consuming
  /// nothing) when no beat follows.
  List<int>? _whichBeats() {
    final save = i;
    final of = accept('of');
    if (of || accept('on') || accept('in')) {
      if (accept('every')) {
        if (accept('beat')) return const [];
      } else {
        final named = accept('beat') || accept('beats');
        final plural = named && t[i - 1] == 'beats';
        final numbers = <int>[];
        while (named || of) {
          final and = numbers.isNotEmpty && peek == 'and' ? 1 : 0;
          final n = i + and < t.length ? int.tryParse(t[i + and]) : null;
          if (n == null) break;
          numbers.add(n);
          i += and + 1;
        }
        if (numbers.isNotEmpty || plural) return numbers;
      }
    }
    i = save;
    return null;
  }

  static final _fraction = RegExp(r'^(\d+)/(\d+)$');
  static final _count = RegExp(r'^(\d+)(?:st|nd|rd|th)?$');

  /// "1, 3 and 4 of every 5/16" (time slots) or "2 of every 2 lh" / "the second of every 3 notes"
  /// (note slots). Accepts numbers, 1st/2nd, and first/second.
  _Pos? _ofGroup() {
    var j = i;
    final numbers = <int>[];
    while (j < t.length) {
      final n = _wordOrdinals[t[j]] ?? int.tryParse(_count.firstMatch(t[j])?[1] ?? '');
      if (n == null) break;
      numbers.add(n);
      j++;
      if (j < t.length && (t[j] == 'and' || t[j] == '&&')) j++;
    }
    if (numbers.isEmpty) return null;
    if (j < t.length && _noteWords.contains(t[j])) j++;
    if (j + 1 >= t.length || t[j] != 'of' || t[j + 1] != 'every') return null;
    final from = i;
    i = j + 2;

    // "2 of every 2 lh", "1st and 3rd of every 4 notes", "2 of every 2 plain lh".
    final groupCount = int.tryParse(peek ?? '');
    if (groupCount != null && groupCount > 0 && i + 1 < t.length) {
      final save = i++;
      if (accept('note') ||
          accept('notes') ||
          accept('hit') ||
          accept('hits') ||
          accept('stroke') ||
          accept('strokes')) {
        _checkSlots(numbers, groupCount, '$groupCount notes', from, j);
        return _EveryNth(groupCount, null, numbers);
      }
      final kind = this.kind();
      final instruments = this.instruments();
      if (instruments != null || kind != null) {
        _notesWord();
        _checkSlots(numbers, groupCount, '$groupCount', from, j);
        return _InstPos(instruments, groupCount, kind, numbers);
      }
      i = save;
    }

    final raw = _fraction.firstMatch(peek ?? '');
    final group =
        grid() ??
        fail(
          'expected a group length like 5/16 or notes like "2 lh" or "3 notes" after "of every"',
          from: i,
          to: i + 1,
        );
    final slot = raw != null ? Fraction(1, int.parse(raw[2]!)) : Fraction(1, group.denominator);
    final size = (group / slot).numerator;
    _checkSlots(numbers, size, '$group', from, j);
    return _InGroup(group, [for (final k in numbers) slot.scale(k - 1)]);
  }

  void _checkSlots(List<int> numbers, int size, String label, int from, int to) {
    for (final k in numbers) {
      if (k < 1 || k > size) {
        fail('a group of $label has $size slots; $k is out of range', from: from, to: to);
      }
    }
  }

  /// "at 1/16, 3/16 and 4/16" after "every 5/16": the 1st, 3rd and 4th 16th of each group.
  List<Fraction> _atList(Fraction group) {
    final out = <Fraction>[];
    while (!done) {
      if (out.isNotEmpty && (accept('and') || accept('&&'))) continue;
      final m = _fraction.firstMatch(peek!);
      if (m == null) break;
      final slot = Fraction(1, int.parse(m[2]!));
      final k = int.parse(m[1]!);
      final offset = slot.scale(k - 1);
      if (k < 1 || offset >= group) {
        fail('"${peek!}" is outside a group of $group', from: i, to: i + 1);
      }
      out.add(offset);
      i++;
    }
    if (out.isEmpty) fail('expected slots like "at 1/16 and 3/16"');
    return out;
  }

  void _notesWord() {
    for (final w in const ['note', 'notes', 'hit', 'hits', 'stroke', 'strokes']) {
      if (accept(w)) return;
    }
  }

  _Bars bars() {
    accept('the');
    if (accept('every')) {
      final count = int.tryParse(peek ?? '');
      if (count != null) i++;
      final n = count ?? ordinal() ?? 1;
      if (!accept('bar') && !accept('bars')) fail('expected "every 4th bar" or "every other bar"');
      if (n < 1) fail('bad bar count');
      return _Bars(const [], 'every', n);
    }
    if (accept('last')) {
      accept('bar');
      return _Bars(const [], 'last');
    }
    if (accept('first')) {
      accept('bar');
      return _Bars(const [], 'first');
    }
    if (accept('odd')) {
      accept('bars');
      return _Bars(const [], 'odd');
    }
    if (accept('even')) {
      accept('bars');
      return _Bars(const [], 'even');
    }
    if (!accept('bar') && !accept('bars')) {
      fail('expected "bar 2", "bars 1-2", "last bar", "odd bars" or "every 4th bar" after "in"');
    }
    final ranges = <(int, int)>[];
    while (!done) {
      if (ranges.isNotEmpty && accept('and')) continue;
      final m = RegExp(r'^(\d+)(?:-(\d+))?$').firstMatch(peek!);
      if (m == null) break;
      i++;
      final a = int.parse(m[1]!);
      final b = m[2] == null ? a : int.parse(m[2]!);
      if (a < 1 || b < a) fail('bad bar range "${m[0]}"');
      ranges.add((a, b));
    }
    if (ranges.isEmpty) fail('expected bar numbers like "bar 2" or "bars 1-2"');
    return _Bars(ranges);
  }

  /// The steps of "a, b, - in turn", each read by [step] (null for "-", which skips a turn).
  List<T?> _steps<T extends Object>(T Function() step, [T? first]) {
    T? next() => accept('-') ? null : step();
    final out = <T?>[first ?? next()];
    while (!done && (_commaAfter(i - 1) || peek == 'and' || peek == 'then')) {
      if (!accept('and')) accept('then');
      out.add(next());
    }
    return out;
  }

  /// Fails unless several [steps] come with "in turn", and one comes without it.
  void _checkTurns(List<Object?> steps, _Selection s, String usage) {
    if (steps.length > 1 && !s.inTurn) {
      fail('to alternate between these, add "in turn" — usage: $usage', from: 0, to: i);
    }
    if (steps.length == 1 && s.inTurn) fail('"in turn" needs at least two steps — usage: $usage', from: 0, to: i);
    if (steps.nonNulls.isEmpty) fail('every step is "-" — usage: $usage', from: 0, to: i);
  }

  bool _acceptInTurn() {
    if (peek != 'in' || i + 1 >= t.length || !const {'turn', 'turns', 'order'}.contains(t[i + 1])) return false;
    i += 2;
    return true;
  }

  /// Instruments (optional) then where-clauses, with "in turn" among them when [turns] is set.
  _Selection selection({bool instruments = true, bool turns = false}) {
    final s = _Selection();
    if (instruments) {
      s.kind = kind();
      s.instruments = this.instruments();
      if (s.instruments == null) _notesWord();
    }
    while (!done) {
      if (turns && !s.inTurn && _acceptInTurn()) {
        s.inTurn = true;
      } else if (accept('on') || accept('at')) {
        s.on.addAll(positions());
      } else if (accept('except') || accept('but') || accept('not')) {
        accept('on');
        s.except.addAll(positions());
      } else if (accept('in')) {
        s.bars = bars();
      } else if (accept('between')) {
        const usage = 'between [kind] <inst> and [kind] <inst>';
        _InstPos one() {
          final k = kind();
          return _InstPos({requireInstrument(usage)}, 1, k);
        }

        final from = one();
        if (!accept('and') && !accept('to')) fail('usage: $usage');
        s.between = (from, one());
      } else if (accept('with')) {
        s.withKind = kind();
        s.withInst = requireInstrument('with [kind] <instrument>');
      } else if (accept('without')) {
        s.withoutKind = kind();
        s.withoutInst = requireInstrument('without [kind] <instrument>');
      } else {
        final pos = position();
        if (pos == null) break;
        s.on.add(pos);
        while (accept('and')) {
          s.on.add(position() ?? fail('unknown position "$peek". $positionsHelp'));
        }
      }
    }
    return s;
  }

  _Op op(Pattern Function(Pattern p, VariationContext c) run, {_Selection? selection, String? adds, Fraction? grid}) =>
      _Op(line, run, selection: selection, adds: adds, grid: grid);

  static final _longNumber = RegExp(r'\d{5}');
  static final _anyFraction = RegExp(r'^\d+/(\d+)s?$');

  /// The shortest duration there is a note for.
  static const _finest = 128;

  /// Fails on numbers that no line can mean, so that nothing after this has to expect them.
  void _checkNumbers() {
    for (final (k, token) in t.indexed) {
      if (_longNumber.hasMatch(token)) fail('"$token" is too large a number', from: k);
      final below = _anyFraction.firstMatch(token)?[1];
      if (below == null) continue;
      final value = int.parse(below);
      if (value < 1 || value > _finest) fail('"$token" is not a duration (use 1/1 to 1/$_finest)', from: k);
    }
  }

  _Op parse() {
    if (t.isEmpty) throw SourceError('expected a change', line: line, column: indent + 1, length: text.length);
    _checkNumbers();
    final verb = _verbAliases[t.first] ?? t.first;
    i = 1;
    switch (verb) {
      case 'time' || 'meter':
        return _time();
      case 'tempo' || 'bpm':
        return _tempo();
      case 'swing':
        final sixteenths = accept('16ths') || accept('16th') || accept('sixteenths');
        accept('8ths');
        end('swing [16ths]');
        return op((p, c) => p.copyWith(swing: sixteenths ? SwingFeel.sixteenth : SwingFeel.eighth));
      case 'straight':
        end('straight');
        return op((p, c) => p.copyWith(swing: SwingFeel.none));
      case 'replace' || 'change':
        return _replace();
      case 'swap':
        const usage = 'swap <inst> and <inst>';
        final a = requireInstrument(usage);
        if (!accept('and') && !accept('with')) fail('usage: $usage');
        final b = requireInstrument(usage);
        final s = selection(instruments: false);
        end(usage);
        return op((p, c) {
          final r = _Resolver(p, s);
          return _dedupe(
            p.copyWith(
              hits: [
                for (final h in p.hits)
                  if (r.where(h.time) && h.instrument == a)
                    _moveTo(h, b)
                  else if (r.where(h.time) && h.instrument == b)
                    _moveTo(h, a)
                  else
                    h,
              ],
            ),
          );
        });
      case 'add':
        return _add();
      case 'remove' || 'mute' || 'drop' || 'delete':
        const usage = 'remove [inst] [on <positions>] [in <bars>]';
        final s = selection();
        end(usage);
        if (s.instruments == null && s.kind == null && !s.hasWhere) fail('say what to remove — usage: $usage');
        return op((p, c) {
          final r = _Resolver(p, s);
          return p.copyWith(
            hits: [
              for (final h in p.hits)
                if (!r.hit(h)) h,
            ],
          );
        }, selection: s);
      case 'keep':
        const usage = 'keep only <instruments>';
        accept('only');
        final keep = instruments() ?? fail('missing instruments — usage: $usage');
        end(usage);
        return op(
          (p, c) => p.copyWith(
            hits: [
              for (final h in p.hits)
                if (keep.contains(h.instrument)) h,
            ],
          ),
        );
      case 'fill':
        return _fill();
      case 'double':
        if (accept('time')) {
          end('double time');
          return op((p, c) => _scaleTime(p, Fraction(1, 2)));
        }
        return _double();
      case 'half':
        expect('time', 'half time');
        end('half time');
        return op((p, c) => _scaleTime(p, Fraction(2)));
      case 'shift' || 'move' || 'displace':
        return _shift();
      case 'play':
        return _play();
      case 'sticking' || 'stick':
        return _sticking();
      case 'crescendo' || 'cresc' || 'decrescendo' || 'decresc' || 'diminuendo' || 'dim':
        return _hairpin(verb == 'crescendo' || verb == 'cresc');
      case 'dynamic' || 'dynamics':
        return _dynamic();
      case 'lead':
        const usage = 'lead left | lead right';
        final left = accept('left') || accept('l');
        if (!left && !accept('right') && !accept('r')) fail('usage: $usage');
        accept('hand');
        end(usage);
        return op((p, c) => left ? _leadLeft(p, c) : p);
      case 'repeat':
        const usage = 'repeat <times>';
        final n = int.tryParse(peek ?? '') ?? fail('usage: $usage');
        i++;
        accept('times');
        accept('x');
        end(usage);
        if (n < 1 || n > 32) fail('repeat between 1 and 32 times');
        return op((p, c) => p.fitted().repeated(n));
      case 'bars' || 'bar' || 'take':
        const usage = 'bars 1-2';
        accept('bars');
        accept('bar');
        final m = RegExp(r'^(\d+)(?:-(\d+))?$').firstMatch(peek ?? '') ?? fail('usage: $usage');
        i++;
        end(usage);
        final from = int.parse(m[1]!);
        final to = m[2] == null ? from : int.parse(m[2]!);
        if (from < 1 || to < from) fail('bad bar range "${m[0]}"');
        return op((p, c) {
          final f = p.fitted();
          if (to > f.barCount) throw _ApplyError('the pattern has only ${f.barCount} bars');
          return f.slice(from - 1, to - 1);
        });
      case 'layer' || 'then' || 'use':
        final name = rest();
        if (name.isEmpty) fail('usage: $verb <part name>');
        return op((p, c) {
          final key = c.parts.keys.firstWhere((k) => k.toLowerCase() == name, orElse: () => '');
          if (key.isEmpty) {
            final hint = suggest(name, c.parts.keys);
            throw _ApplyError('no part named "$name"${hint == null ? '' : ' (did you mean "$hint"?)'}');
          }
          final other = c.parts[key]!();
          return switch (verb) {
            'layer' => p.layer(other),
            'then' => p.then(other),
            _ => other.copyWith(tempo: () => p.tempo, swing: p.swing),
          };
        });
    }
    final technique = _techniques[verb];
    if (technique != null) return _technique(verb, technique);
    final hint = suggest(verb, _verbs);
    fail('unknown change "$verb"${hint == null ? '' : ' (did you mean "$hint"?)'}', from: 0);
  }

  _Op _time() {
    const usage = 'time <meter> [continuous], e.g. time 6/8 or time 7/8 (2+2+3)';
    final raw = text.substring(text.indexOf(RegExp(r'\s')) + 1).trim();
    final continuous = raw.toLowerCase().endsWith('continuous');
    final meterText = continuous ? raw.substring(0, raw.length - 'continuous'.length) : raw;
    final TimeSignature target;
    try {
      target = parseMeter(meterText, line: line);
    } on SourceError catch (e) {
      fail('${e.message} — usage: $usage');
    }
    return op((p, c) => _convertTime(p, target, continuous: continuous));
  }

  _Op _tempo() {
    const usage = 'tempo 90 | tempo +10 | tempo -10 | tempo 80%';
    final w = peek ?? fail('usage: $usage');
    i++;
    accept('bpm');
    end(usage);
    final m = RegExp(r'^([+-]?)(\d+(?:\.\d+)?)(%?)$').firstMatch(w) ?? fail('usage: $usage');
    final value = double.parse(m[2]!);
    return op((p, c) {
      final base = p.tempo ?? 100;
      final bpm = switch ((m[1], m[3])) {
        (_, '%') => base * value / 100,
        ('+', _) => base + value,
        ('-', _) => base - value,
        _ => value,
      };
      if (bpm < 10 || bpm > 400) throw _ApplyError('tempo ${bpm.round()} is out of range');
      return p.copyWith(tempo: () => bpm);
    });
  }

  _Op _replace() {
    const usage = 'replace [kind] <inst> with <inst>[, <inst>... in turn] [on <positions>]';
    final kind = this.kind();
    final from = instruments() ?? fail('missing instrument — usage: $usage');
    if (!accept('with') && !accept('by') && !accept('to')) fail('usage: $usage');
    final to = _steps(() => requireInstrument(usage));
    if (to.nonNulls.isEmpty) fail('every step is "-" — usage: $usage');
    final s = selection(instruments: false, turns: true)
      ..instruments = from
      ..kind = kind;
    end(usage);
    return op((p, c) {
      final r = _Resolver(p, s);
      // Notes at the same time share a turn; turns run across barlines.
      final times = {
        for (final h in p.hits)
          if (r.hit(h)) h.time,
      }.toList()..sort();
      final turn = _turns(times, to);
      return _dedupe(
        p.copyWith(
          hits: [
            for (final h in p.hits)
              if (turn[h.time] case final instrument? when r.hit(h)) _moveTo(h, instrument) else h,
          ],
        ),
      );
    }, selection: s);
  }

  _Op _add() {
    const usage = 'add <inst>[, <inst>... in turn] on <positions> [in <bars>] | add <inst> with <inst>';
    final steps = _steps(() => (style: _style(), inst: requireInstrument(usage)));
    final s = selection(instruments: false, turns: true);
    end(usage);
    _checkTurns(steps, s, usage);
    if (s.on.isEmpty && s.withInst == null) fail('say where — usage: $usage');
    return op(
      (p, c) {
        final r = _Resolver(p, s);
        final existing = {for (final h in p.hits) (h.instrument, h.time)};
        return p.copyWith(
          hits: [
            ...p.hits,
            for (final MapEntry(key: time, value: step) in _turns(r.points(), steps).entries)
              if (step != null && !existing.contains((step.inst, time))) _styled(Hit(step.inst, time), step.style),
          ],
        );
      },
      selection: s,
      adds: steps.nonNulls.first.inst,
    );
  }

  Dynamic? _dynamicMark() {
    final w = peek;
    if (w == null) return null;
    for (final d in Dynamic.values) {
      if (d.name == w) {
        i++;
        return d;
      }
    }
    return null;
  }

  Dynamic _requireDynamic(String usage) =>
      _dynamicMark() ?? fail('expected a dynamic: ppp, pp, p, mp, mf, f, ff, fff, sfz — usage: $usage');

  /// The selected notes, preferring the hand voice (so the mark sits by the hands).
  List<Hit> _marked(Pattern p, VariationContext c, _Selection s) {
    final r = _Resolver(p, s);
    final chosen = [
      for (final h in p.hits)
        if (r.hit(h)) h,
    ];
    final hands = [
      for (final h in chosen)
        if (c.voiceOf(h.instrument) == Voice.up) h,
    ];
    return hands.isNotEmpty ? hands : chosen;
  }

  Pattern _mark(Pattern p, Map<Hit, Hit Function(Hit)> changes) =>
      p.copyWith(hits: [for (final h in p.hits) changes[h]?.call(h) ?? h]);

  _Op _hairpin(bool crescendo) {
    final usage = '${crescendo ? 'crescendo' : 'decrescendo'} [inst] [where] [from <dynamic>] [to <dynamic>]';
    final s = selection();
    Dynamic? from;
    Dynamic? to;
    while (!done) {
      if (accept('from')) {
        from = _requireDynamic(usage);
      } else if (accept('to')) {
        to = _requireDynamic(usage);
      } else {
        final more = selection(instruments: false);
        if (!more.hasWhere) break;
        s.on.addAll(more.on);
        s.except.addAll(more.except);
        s.bars ??= more.bars;
        s.between ??= more.between;
        if (more.withInst != null) {
          s.withInst = more.withInst;
          s.withKind = more.withKind;
        }
        if (more.withoutInst != null) {
          s.withoutInst = more.withoutInst;
          s.withoutKind = more.withoutKind;
        }
      }
    }
    end(usage);
    return op((p, c) {
      final notes = _marked(p, c, s);
      final times = {for (final h in notes) h.time}.toList()..sort();
      if (times.length < 2) throw _ApplyError('a ${crescendo ? 'crescendo' : 'decrescendo'} needs at least two notes');
      final first = notes.firstWhere((h) => h.time == times.first);
      final last = notes.firstWhere((h) => h.time == times.last);
      return _mark(p, {
        first: (h) => h.copyWith(
          hairpin: () => crescendo ? HairpinMark.crescendo : HairpinMark.diminuendo,
          dynamic: from == null ? null : () => from,
        ),
        last: (h) => h.copyWith(hairpin: () => HairpinMark.end, dynamic: to == null ? null : () => to),
      });
    }, selection: s);
  }

  _Op _dynamic() {
    const usage = 'dynamic <p|mf|f|...> [inst] [where]';
    final mark = _requireDynamic(usage);
    final s = selection();
    end(usage);
    return op((p, c) {
      final notes = _marked(p, c, s);
      if (notes.isEmpty) throw _ApplyError('no notes there to mark');
      final targets = <Hit>[];
      if (s.on.isNotEmpty) {
        final seen = <Fraction>{};
        for (final h in notes) {
          if (seen.add(h.time)) targets.add(h);
        }
      } else {
        targets.add(notes.reduce((a, b) => b.time < a.time ? b : a));
      }
      return _mark(p, {for (final h in targets) h: (h) => h.copyWith(dynamic: () => mark)});
    }, selection: s);
  }

  /// Techniques before an instrument: "ghost", "accented buzz", "flam".
  List<String> _style() {
    final styles = <String>[];
    while (!done) {
      final style = _styleWords[peek!];
      if (style == null) break;
      final at = i;
      final asInstrument = instrument();
      i = at + 1;
      if (asInstrument != null && _styleWords[peek ?? ''] == null) {
        final next = instrument();
        i = at + 1;
        if (next == null) {
          i = at;
          break;
        }
      }
      styles.add(style);
    }
    return styles;
  }

  Hit _styled(Hit h, List<String> styles) => styles.fold(h, (h, s) => _techniques[s]!(h));

  _Op _fill() {
    const usage = 'fill <grid> with [ghost|accented|buzz|...] <inst> [on/in ...]';
    accept('every');
    accept('empty');
    final unit = grid() ?? fail('missing grid like 16ths or triplets — usage: $usage');
    if (!accept('with')) fail('usage: $usage');
    final style = _style();
    final inst = requireInstrument(usage);
    final s = selection(instruments: false);
    end(usage);
    return op(
      (p, c) {
        final voice = c.voiceOf(inst);
        final taken = {
          for (final h in p.hits)
            if (c.voiceOf(h.instrument) == voice) h.time,
        };
        final r = _Resolver(p, s);
        return p.copyWith(
          hits: [
            ...p.hits,
            for (final t in r.points(grid: unit))
              if (!taken.contains(t)) _styled(Hit(inst, t), style),
          ],
        );
      },
      selection: s,
      adds: inst,
      grid: unit,
    );
  }

  _Op _double() {
    const usage = 'double <inst> [by <duration>] [on ...]';
    _refuseDoubleEvery();
    final s = selection();
    var by = Fraction(1, 16);
    if (accept('by') || accept('after')) by = duration(usage);
    final more = selection(instruments: false);
    s.on.addAll(more.on);
    s.except.addAll(more.except);
    s.bars ??= more.bars;
    s.between ??= more.between;
    end(usage);
    if (s.instruments == null && s.kind == null) fail('say which instrument — usage: $usage');
    return op((p, c) {
      final r = _Resolver(p, s);
      final existing = {for (final h in p.hits) (h.instrument, h.time)};
      return p.copyWith(
        hits: [
          ...p.hits,
          for (final h in p.hits)
            if (r.hit(h) && h.time + by < p.length && !existing.contains((h.instrument, h.time + by)))
              h.copyWith(time: h.time + by),
        ],
      );
    }, selection: s);
  }

  /// "double sn every 1/32" reads like a distance, but would pick notes and double them by the usual
  /// 1/16; asks which one is meant.
  void _refuseDoubleEvery() {
    final every = t.indexOf('every');
    if (every < 1 || t.contains('by') || const {'on', 'in', 'and', 'except'}.contains(t[every - 1])) return;
    final start = i;
    i = every + 1;
    final isDuration = grid() != null && done;
    i = start;
    if (!isDuration) return;
    final length = t.sublist(every + 1).join(' ');
    fail(
      'write "by $length" for a second stroke $length later, or "on every $length" to pick the notes to double',
      from: every,
      to: t.length,
    );
  }

  _Op _shift() {
    const usage = 'shift [inst] by <duration> [earlier|later]';
    final s = selection();
    var sign = 1;
    if (accept('earlier') || accept('back')) sign = -1;
    accept('later');
    accept('forward');
    if (!accept('by')) fail('usage: $usage');
    final d = duration(usage);
    if (accept('earlier') || accept('back')) sign = -1;
    accept('later');
    end(usage);
    final amount = sign < 0 ? -d : d;
    return op((p, c) {
      final r = _Resolver(p, s);
      Fraction wrap(Fraction t) => (t + amount).mod(p.length);
      return _dedupe(p.copyWith(hits: [for (final h in p.hits) r.hit(h) ? h.at(wrap(h.time)) : h]));
    }, selection: s);
  }

  _Op _play() {
    const usage = 'play <grid> as <grid>, e.g. play 16ths as triplets';
    final from = grid() ?? fail('usage: $usage');
    if (!accept('as') && !accept('to')) fail('usage: $usage');
    final to = grid() ?? fail('usage: $usage');
    end(usage);
    return op((p, c) {
      for (final h in p.hits) {
        if ((h.time / from).denominator != 1) {
          final bar = p.barAt(h.time);
          throw _ApplyError(
            'a ${shortName(h.instrument)} note in bar ${bar.index + 1} is not on the ${_gridName(from)} grid',
          );
        }
      }
      final scale = to / from;
      return Pattern(
        hits: [for (final h in p.hits) h.at(h.time * scale)],
        length: p.length * scale,
        time: p.bars.isNotEmpty ? p.bars.first.time : p.time,
        tempo: p.tempo,
        swing: p.swing,
      );
    });
  }

  _Op _sticking() {
    const usage = 'sticking RLRL | sticking paradiddle [lead left] [on <inst>]';
    String? seq;
    for (final name in _stickings.keys.toList()..sort((a, b) => b.length.compareTo(a.length))) {
      final words = name.split(' ');
      if (i + words.length <= t.length && t.sublist(i, i + words.length).join(' ') == name) {
        i += words.length;
        seq = _stickings[name];
        break;
      }
    }
    final clear = seq == null && (accept('off') || accept('none') || accept('clear'));
    Fraction? natural;
    if (seq == null && !clear && (accept('natural') || accept('hand-to-hand'))) {
      natural = grid() ?? Fraction(1, 16);
      seq = 'RL';
    }
    if (seq == null && !clear) {
      final letters = StringBuffer();
      while (!done && RegExp(r'^[rlb]+$').hasMatch(peek!)) {
        letters.write(t[i++].toUpperCase());
      }
      if (letters.isEmpty) fail('usage: $usage');
      seq = letters.toString();
    }
    var left = false;
    if (accept('lead')) {
      left = accept('left') || accept('l');
      if (!left && !accept('right') && !accept('r')) fail('usage: $usage');
    }
    accept('for');
    final s = selection();
    end(usage);
    return op((p, c) {
      if (clear) return p.copyWith(hits: [for (final h in p.hits) h.copyWith(sticking: () => null)]);
      final letters = left ? _swapHands(seq!) : seq!;
      final r = _Resolver(p, s);
      final out = [for (final h in p.hits) h.copyWith(sticking: () => null)];
      final times = <Fraction>{
        for (final h in out)
          if (r.hit(h) && c.voiceOf(h.instrument) == Voice.up) h.time,
      }.toList()..sort();
      for (var k = 0; k < times.length; k++) {
        var letter = letters[k % letters.length];
        if (natural != null) {
          final bar = p.barAt(times[k]);
          final slot = (times[k] - bar.start) / natural;
          if (slot.denominator != 1) {
            throw _ApplyError('a note in bar ${bar.index + 1} is not on the ${_gridName(natural)} grid');
          }
          letter = letters[slot.numerator % 2];
        }
        final idx = out.indexWhere(
          (h) =>
              h.time == times[k] &&
              c.voiceOf(h.instrument) == Voice.up &&
              (s.instruments?.contains(h.instrument) ?? true) &&
              (s.kind?.test(h) ?? true),
        );
        out[idx] = out[idx].copyWith(sticking: () => letter);
      }
      return p.copyWith(hits: out);
    });
  }

  _Op _technique(String verb, Hit Function(Hit) change) {
    final usage = '$verb[, <change>... in turn] [inst] [on <positions>] [in <bars>]';
    final verbs = _steps(() {
      final word = peek ?? fail('missing change — usage: $usage');
      final name = _styleWords[word] ?? _verbAliases[word] ?? word;
      if (!_techniques.containsKey(name)) fail('"$word" is not a change that can take turns, like accent or ghost');
      i++;
      return name;
    }, verb);
    final s = selection(turns: true);
    end(usage);
    _checkTurns(verbs, s, usage);
    final changes = [for (final v in verbs) v == verb ? change : _techniques[v]];
    s.instruments ??= verbs.nonNulls.map(_usualInstruments).nonNulls.firstOrNull;
    return op((p, c) {
      final r = _Resolver(p, s);
      final times = {
        for (final h in p.hits)
          if (r.hit(h)) h.time,
      }.toList()..sort();
      final turn = _turns(times, changes);
      return p.copyWith(
        hits: [
          for (final h in p.hits)
            if (turn[h.time] case final change? when r.hit(h)) change(h) else h,
        ],
      );
    }, selection: s);
  }

  /// What a technique applies to when no instrument is named; null for any.
  static Set<String>? _usualInstruments(String verb) => switch (verb) {
    'open' || 'close' || 'half-open' => {Drums.hihat},
    'bell' ||
    'choke' ||
    'edge' => {Drums.ride, Drums.crash, Drums.crash2, Drums.china, Drums.splash, Drums.hihat, Drums.stack},
    _ => null,
  };
}

/// Parses a grid name like "16th", "8ths" or "triplets" (null when it isn't one).
Fraction? parseGrid(String text) {
  final p = _Parser(text, 1);
  final g = p.grid();
  return p.done ? g : null;
}
