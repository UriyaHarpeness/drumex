import 'package:drum_notation/drum_notation.dart';

import 'instruments.dart';
import 'pattern.dart';
import 'tab.dart';

/// What variations can refer to besides the pattern itself.
class VariationContext {
  /// Named parts available to `layer` and `then`.
  final Map<String, Pattern Function()> parts;
  final DrumKit kit;

  VariationContext({this.parts = const {}, DrumKit? kit}) : kit = kit ?? DrumKit.standard();

  Voice voiceOf(String instrument) => kit.instruments[instrument]?.voice ?? Voice.up;
}

/// A parsed variation: one operation per line, applied top to bottom.
class Variation {
  final String source;
  final List<_Op> _ops;

  Variation._(this.source, this._ops);

  /// Parses [source]; throws [SourceError] with the line of the first problem.
  factory Variation.parse(String source) {
    final ops = <_Op>[];
    final lines = source.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final raw = lines[i].split('#').first;
      final text = raw.trim();
      if (text.isEmpty) continue;
      ops.add(_Parser(text, i + 1, raw.length - raw.trimLeft().length).parse());
    }
    return Variation._(source, ops);
  }

  bool get isEmpty => _ops.isEmpty;

  Pattern apply(Pattern pattern, [VariationContext? context]) {
    final c = context ?? VariationContext();
    var p = pattern;
    for (final op in _ops) {
      try {
        p = op.run(p, c);
      } on _ApplyError catch (e) {
        throw SourceError(e.message, line: op.line, column: e.span?.$1, length: e.span?.$2);
      }
    }
    return p;
  }
}

/// Parses and applies [source] in one step.
Pattern applyVariation(Pattern pattern, String source, [VariationContext? context]) =>
    Variation.parse(source).apply(pattern, context);

class _ApplyError implements Exception {
  final String message;

  /// 1-based column and length of the words the problem is about.
  final (int, int)? span;
  _ApplyError(this.message, [this.span]);
}

class _Op {
  final int line;
  final Pattern Function(Pattern p, VariationContext c) run;
  _Op(this.line, this.run);
}

/// One entry of the variation reference shown in the editor and the authoring guide.
typedef VariationHelp = ({String syntax, String example, String meaning});

const variationReference = <VariationHelp>[
  (
    syntax: 'time <meter> [continuous]',
    example: 'time 6/8',
    meaning: 'Rewrite in another meter. Beats map one to one; straight subdivisions become triplet feel and back. "continuous" lets the pattern run across barlines instead of restarting every bar.',
  ),
  (syntax: 'tempo <bpm> | tempo +10 | tempo 80%', example: 'tempo 70', meaning: 'Set or change the tempo.'),
  (syntax: 'swing [16ths] | straight', example: 'swing', meaning: 'Swing the 8ths (or 16ths), or play straight.'),
  (
    syntax: 'replace <inst> with <inst> [where]',
    example: 'replace hh with ride',
    meaning: 'Move notes to another instrument.',
  ),
  (
    syntax: 'replace <inst> with <inst>, <inst>... [in turn]',
    example: 'replace accented sn with t1, t2, ft in turn',
    meaning: 'Take turns: the first note goes to the first drum, the next to the second, and so on, across barlines.',
  ),
  (
    syntax: 'replace left-hand <inst> with <inst>',
    example: 'replace left-hand sn with ft',
    meaning: 'Move one hand around the kit (after a sticking, or with the sticking row of a tab).',
  ),
  (syntax: 'swap <inst> and <inst>', example: 'swap sn and bd', meaning: 'Exchange two instruments.'),
  (
    syntax: 'add [buzz|flam|ghost|accented|...] <inst> on <positions> [in <bars>]',
    example: 'add hf on 2 and 4',
    meaning: 'Add notes. "add crash with bd in bar 1" adds them where the bass drum plays.',
  ),
  (
    syntax: 'add <inst> on every <inst> | <duration> after/before <position>',
    example: 'add sn 1/16 after every bd',
    meaning: 'Positions can follow another instrument ("on every snare", "on every other bd"), and be moved by a duration ("an 8th before 3").',
  ),
  (
    syntax: 'add <inst> on <slots> of every <group> | on every <group> at <slots>',
    example: 'add bd on 1, 3 and 4 of every 5/16',
    meaning:
        'Repeat a figure in groups that run across barlines: the 1st, 3rd and 4th 16th of every five 16ths. '
        'Same as "on every 5/16 at 1/16, 3/16 and 4/16". A group cut off by the end of the pattern keeps only '
        'the notes that fit; add "repeat 5" first to make the groups line up.',
  ),
  (syntax: 'remove [inst] [where]', example: 'remove bd on 3', meaning: 'Take notes out.'),
  (
    syntax: '<change> [kind] <inst>',
    example: 'double plain sn by 1/32',
    meaning:
        'Pick notes by what they are: plain, accented, unaccented, ghost, flam, buzz, open, rimshot… '
        '"accent on sn", then "add sn every 16th", then "double plain sn by 1/32" doubles only the added notes.',
  ),
  (syntax: 'keep only <insts>', example: 'keep only hh, sn', meaning: 'Remove every other instrument.'),
  (
    syntax: 'accent | ghost | unaccent [inst] [where]',
    example: 'accent every 3rd note',
    meaning: 'Dynamics. Positions like "every 3rd note" count across barlines.',
  ),
  (
    syntax: 'open | close | half-open [inst] [where]',
    example: 'open hh on 4&',
    meaning: 'Hi-hat openings (hi-hat by default).',
  ),
  (
    syntax: 'flam | drag | ruff | buzz | rimshot | cross-stick | bell | choke [inst] [where]',
    example: 'flam sn on 2 and 4',
    meaning: 'Techniques.',
  ),
  (syntax: 'plain [inst] [where]', example: 'plain sn', meaning: 'Clear accents, ghosts and techniques.'),
  (
    syntax: 'crescendo | decrescendo [inst] [where] [from <dynamic>] [to <dynamic>]',
    example: 'crescendo in bar 2 from p to f',
    meaning: 'A hairpin from the first to the last selected note (hand notes when there are any).',
  ),
  (
    syntax: 'dynamic <ppp…fff> [inst] [where]',
    example: 'dynamic mf in bar 3',
    meaning: 'Write a dynamic on the first selected note, or on every "on" position.',
  ),
  (
    syntax: 'fill <grid> with [ghost|accented|buzz|...] <inst> [where]',
    example: 'fill 16ths with ghost sn',
    meaning: 'Put a note on every empty slot of the grid (empty in that hand or foot voice).',
  ),
  (
    syntax: 'double <inst> [by <duration>] [where]',
    example: 'double ghost sn by 1/32',
    meaning: 'Add a second note right after each one, in the same hand (a double stroke keeps its sticking).',
  ),
  (
    syntax: 'shift [inst] by <duration> [earlier]',
    example: 'shift bd by 16th',
    meaning: 'Move notes later (or earlier), wrapping around the pattern.',
  ),
  (syntax: 'half time | double time', example: 'half time', meaning: 'Play the pattern at half or double length.'),
  (
    syntax: 'play <grid> as <grid>',
    example: 'play 16ths as triplets',
    meaning: 'Keep the note order but put it on another grid; the pattern repeats until it lines up with the bar.',
  ),
  (
    syntax: 'sticking <RL...|name> [lead left] [where]',
    example: 'sticking paradiddle',
    meaning: 'Sticking for the hand notes: singles, doubles, paradiddle, double paradiddle, paradiddle-diddle, or letters. "sticking off" removes it.',
  ),
  (
    syntax: 'sticking natural [<grid>] [lead left]',
    example: 'sticking natural',
    meaning:
        'Hand to hand by where each note falls: right on the 16ths that land on a beat or an "and", left on '
        '"e" and "a", as if the hands kept moving in 16ths. "sticking natural 8ths" for an 8th-note motion.',
  ),
  (syntax: 'lead left', example: 'lead left', meaning: 'Swap R and L.'),
  (syntax: 'repeat <n> | bars <a>-<b>', example: 'repeat 2', meaning: 'Repeat the pattern, or keep some of its bars.'),
  (syntax: 'use <part>', example: 'use threes-2', meaning: 'Start over from another part (keeping the tempo).'),
  (
    syntax: 'layer <part> | then <part>',
    example: 'layer ostinato-bd',
    meaning: 'Play another part on top (repeating until both line up), or after.',
  ),
];

/// Positions: `1`, `2 and 4`, `1&`, `3e`, `4a`, `&` (every "and"), `e`, `a`, `trip`, `let`,
/// `beats`, `offbeats`, `backbeats`, `every 8th` (or `8ths`), `every 16th`, `every triplet`,
/// `every 3rd note`, `every other 8th`, `every sn`, `1/16 after every bd`, `last 1/16`,
/// `last 1/16 of beat 2`, `last beat`, `everywhere`.
/// Where: `on <positions>`, `except [on] <positions>`, `in bar 2`, `in bars 1-2`,
/// `in last bar`, `in odd bars`, `in every 4th bar`, `with <inst>`, `without <inst>`.
const positionsHelp =
    'Positions: 1, 2 and 4, 1&, the and of 2, 3e, 4a, & (every and), e, a, trip, let, beats, offbeats, '
    'backbeats, every 8th (or 8ths), every 16th, every triplet, every dotted 8th, every 3rd note, '
    'every 3 16ths, every other 8th, every sn, every other bd, 1/16 after every bd, an 8th before 3, 1, 3 and 4 of every 5/16, '
    'every 5/16 at 1/16 and 3/16, last 1/16, last 1/16 of beat 2, last 2 8ths, last beat, everywhere. '
    'Where: on <positions>, except <positions>, in bar 2, in bars 1-2, in last bar, in odd bars, '
    'in every 4th bar, with <inst>, without <inst>, between <inst> and <inst>. '
    'Kinds of notes before an instrument: plain, accented, unaccented, ghost, flam, buzz, open, rimshot...';

/// One row of the reference tables in the help: an example and what it means.
typedef ReferenceRow = ({String example, String meaning});

/// Words that pick notes by what they are, written before an instrument or "notes".
const noteKindReference = <ReferenceRow>[
  (example: 'plain sn', meaning: 'Snare notes with no accent, ghost or technique.'),
  (example: 'accented sn', meaning: 'Accented snare notes.'),
  (example: 'unaccented sn', meaning: 'Snare notes without an accent (ghost notes included).'),
  (example: 'ghost sn', meaning: 'Ghost notes (also "ghosted").'),
  (example: 'flam sn', meaning: 'Flams; "drag" and "ruff" likewise (also "flammed", "dragged").'),
  (example: 'buzz sn', meaning: 'Buzz rolls (also "buzzed").'),
  (example: 'open hh', meaning: 'Open hi-hat notes; "closed" and "half-open" likewise.'),
  (example: 'rimshot sn', meaning: 'Rimshots; "cross-stick" likewise.'),
  (example: 'choked cr', meaning: 'Choked cymbal notes.'),
  (
    example: 'right-hand sn, left sn',
    meaning: 'By the sticking: notes the right (or left) hand plays. Notes without sticking are neither.',
  ),
  (example: 'accented flam sn', meaning: 'Kinds combine: accented flams.'),
  (example: 'ghost notes', meaning: 'Without an instrument: those notes on any instrument.'),
];

/// Where a change applies in each bar, or across the pattern.
const positionReference = <ReferenceRow>[
  (example: '1, 2 and 4', meaning: 'Beats.'),
  (example: '1&, 3e, 4a, 2trip', meaning: 'A subdivision of one beat; also "the and of 2", "the e of 3".'),
  (example: '&, e, a, trip, let', meaning: 'That subdivision of every beat ("ands" and "offbeats" too).'),
  (example: 'beats, backbeats', meaning: 'Every beat; beats 2 and 4.'),
  (example: 'every 8th, 16ths, every triplet', meaning: 'Every slot of a grid; "every dotted 8th" too.'),
  (example: 'every other 8th, every 3rd 32nd', meaning: 'Every nth slot, counted across barlines.'),
  (example: 'every 3rd note', meaning: 'Every nth note that is there.'),
  (example: 'every sn, every other bd', meaning: 'Where an instrument plays (all, or every nth of its notes).'),
  (example: 'every accented sn', meaning: 'Where it plays notes of a kind (see note kinds).'),
  (example: '1/16 after every bd, an 8th before 3', meaning: 'Any position moved later or earlier.'),
  (
    example: '1, 3 and 4 of every 5/16',
    meaning: 'Slots inside groups of odd length, across barlines; same as "every 5/16 at 1/16, 3/16 and 4/16".',
  ),
  (example: 'last 1/16, last beat, last 2 8ths', meaning: 'The end of every bar, in any time signature.'),
  (
    example: 'last 1/16 of beat 2, last triplet of every beat',
    meaning: 'The end of a beat; "on beat 2" works too, and "of beats 2 and 4" for several.',
  ),
  (example: 'everywhere', meaning: 'Every note.'),
];

/// Clauses after the instrument that narrow a change.
const whereReference = <ReferenceRow>[
  (example: 'on 2 and 4', meaning: 'Only at these positions.'),
  (example: 'except on 1', meaning: 'Everywhere but these positions.'),
  (example: 'in bar 2, in bars 1-2', meaning: 'Only in these bars.'),
  (example: 'in last bar, in odd bars, in every 4th bar', meaning: 'Bars by their place.'),
  (example: 'with bd, with accented sn', meaning: 'Only where that instrument (or kind of note) also plays.'),
  (example: 'without hh', meaning: 'Only where it does not.'),
  (
    example: 'between accented sn and bd',
    meaning: 'From each accented snare note up to (not on) the next bass drum note, around the pattern.',
  ),
];

/// Every word that names a kind of note, for highlighting.
final Set<String> noteKindWords = _kinds.keys.toSet();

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

// --- Positions and selections ------------------------------------------------------------

sealed class _Pos {
  /// 1-based column and length in the line, for error messages.
  (int, int)? span;
}

/// Where [instruments] (any, when null) play notes of [kind]; every [n]th of those notes.
class _InstPos extends _Pos {
  final Set<String>? instruments;
  final int n;
  final _Kind? kind;
  _InstPos(this.instruments, [this.n = 1, this.kind]);

  bool test(Hit h) => (instruments?.contains(h.instrument) ?? true) && (kind?.test(h) ?? true);
}

/// A kind of note, like "plain", "accented" or "flam": narrows the notes an instrument picks.
class _Kind {
  final bool Function(Hit) test;
  const _Kind(this.test);

  _Kind and(_Kind other) => _Kind((h) => test(h) && other.test(h));
}

bool _isPlain(Hit h) => h.modifiers.isEmpty && h.articulations.isEmpty && h.grace == null && !h.buzz;
bool _accented(Hit h) => h.articulations.contains(Articulation.accent);
_Kind _mod(NoteModifier m) => _Kind((h) => h.modifiers.contains(m));
_Kind _grace(Grace g) => _Kind((h) => h.grace == g);

/// Words that pick notes by what they are, before an instrument or "notes".
final Map<String, _Kind> _kinds = {
  'plain': const _Kind(_isPlain),
  'normal': const _Kind(_isPlain),
  'accented': const _Kind(_accented),
  'unaccented': _Kind((h) => !_accented(h)),
  'ghost': _mod(NoteModifier.ghost),
  'ghosted': _mod(NoteModifier.ghost),
  'flam': _grace(Grace.flam),
  'flammed': _grace(Grace.flam),
  'drag': _grace(Grace.drag),
  'dragged': _grace(Grace.drag),
  'ruff': _grace(Grace.ruff),
  'buzz': _Kind((h) => h.buzz),
  'buzzed': _Kind((h) => h.buzz),
  'open': _mod(NoteModifier.open),
  'opened': _mod(NoteModifier.open),
  'closed': _mod(NoteModifier.closed),
  'half-open': _mod(NoteModifier.halfOpen),
  'rimshot': _mod(NoteModifier.rimshot),
  'cross-stick': _mod(NoteModifier.crossStick),
  'choked': _mod(NoteModifier.choke),
  'right-hand': _Kind((h) => h.sticking == 'R' || h.sticking == 'B'),
  'left-hand': _Kind((h) => h.sticking == 'L' || h.sticking == 'B'),
  'right': _Kind((h) => h.sticking == 'R' || h.sticking == 'B'),
  'left': _Kind((h) => h.sticking == 'L' || h.sticking == 'B'),
};

/// [inner] moved by [offset] (negative is earlier), wrapping around the pattern.
class _Offset extends _Pos {
  final _Pos inner;
  final Fraction offset;
  _Offset(this.inner, this.offset);
}

/// Points at [offsets] inside back-to-back groups of length [period], counted from the start
/// of the pattern across barlines. A group cut off by the end of the pattern keeps only the
/// points that fit.
class _InGroup extends _Pos {
  final Fraction period;
  final List<Fraction> offsets;
  _InGroup(this.period, this.offsets);
}

/// Fixed points in each bar.
class _GridPos extends _Pos {
  final String label;
  final List<Fraction>? Function(TimeSignature ts) points;
  _GridPos(this.label, this.points);
}

/// Every [n]th note (when [unit] is null) or every [n]th slot of [unit], counted from the
/// start of the pattern, across barlines.
class _EveryNth extends _Pos {
  final int n;
  final Fraction? unit;
  _EveryNth(this.n, this.unit);
}

class _Bars {
  final List<(int, int)> ranges;
  final String? special;

  /// For "every 4th bar".
  final int every;
  _Bars(this.ranges, [this.special, this.every = 1]);

  bool has(int index, int count) => switch (special) {
    'last' => index == count - 1,
    'first' => index == 0,
    'odd' => index.isEven,
    'even' => index.isOdd,
    'every' => (index + 1) % every == 0,
    _ => ranges.any((r) => index + 1 >= r.$1 && index + 1 <= r.$2),
  };
}

class _Selection {
  Set<String>? instruments;

  /// Only notes of this kind ("plain sn", "accented notes").
  _Kind? kind;
  final List<_Pos> on = [];
  final List<_Pos> except = [];
  _Bars? bars;

  /// From each note of the first up to (not on) the next note of the second: "between accented sn and bd".
  (_InstPos, _InstPos)? between;
  String? withInst;
  String? withoutInst;
  _Kind? withKind;
  _Kind? withoutKind;

  bool get hasWhere =>
      on.isNotEmpty || except.isNotEmpty || bars != null || between != null || withInst != null || withoutInst != null;
}

/// Resolves a selection against a pattern.
class _Resolver {
  final Pattern p;
  final _Selection s;
  final Map<_EveryNth, Set<Fraction>> _nth = {};
  late final Set<Fraction> _withTimes = _timesOf(s.withInst, s.withKind);
  late final Set<Fraction> _withoutTimes = _timesOf(s.withoutInst, s.withoutKind);

  Set<Fraction> _timesOf(String? instrument, _Kind? kind) => {
    for (final h in p.hits)
      if (h.instrument == instrument && (kind?.test(h) ?? true)) h.time,
  };

  _Resolver(this.p, this.s);

  bool _barOk(Fraction t) => s.bars == null || s.bars!.has(p.barAt(t).index, p.barCount);

  bool _context(Fraction t) =>
      _barOk(t) &&
      (s.withInst == null || _withTimes.contains(t)) &&
      (s.withoutInst == null || !_withoutTimes.contains(t)) &&
      (s.between == null || _between(t));

  late final (List<Fraction>, List<Fraction>)? _ends = s.between == null
      ? null
      : (
          ({
            for (final h in p.hits)
              if (s.between!.$1.test(h)) h.time,
          }.toList()..sort()),
          ({
            for (final h in p.hits)
              if (s.between!.$2.test(h)) h.time,
          }.toList()..sort()),
        );

  /// Whether [t] is from a start note up to (not on) the next end note, around the pattern.
  bool _between(Fraction t) {
    final (starts, ends) = _ends!;
    if (starts.isEmpty) return false;
    final start = starts.lastWhere((a) => a <= t, orElse: () => starts.last - p.length);
    Fraction? end;
    for (final b in ends) {
      for (final x in [b - p.length, b, b + p.length]) {
        if (x > start && (end == null || x < end)) end = x;
      }
    }
    return end == null || t < end;
  }

  bool _picks(Hit h) => (s.instruments?.contains(h.instrument) ?? true) && (s.kind?.test(h) ?? true);

  Set<Fraction> _nthNotes(_EveryNth pos) => _nth.putIfAbsent(pos, () {
    final times = <Fraction>{
      for (final h in p.hits)
        if (_picks(h) && _context(h.time)) h.time,
    }.toList()..sort();
    return {for (var i = 0; i < times.length; i += pos.n) times[i]};
  });

  final Map<_InstPos, Set<Fraction>> _inst = {};

  Set<Fraction> _instTimes(_InstPos pos) => _inst.putIfAbsent(pos, () {
    final times = <Fraction>{
      for (final h in p.hits)
        if (pos.test(h)) h.time,
    }.toList()..sort();
    return {for (var i = 0; i < times.length; i += pos.n) times[i]};
  });

  Fraction _wrap(Fraction t) {
    var x = t;
    while (x < Fraction.zero) {
      x = x + p.length;
    }
    while (x >= p.length) {
      x = x - p.length;
    }
    return x;
  }

  bool _matches(_Pos pos, Fraction t) {
    switch (pos) {
      case _GridPos():
        final bar = p.barAt(t);
        final points = pos.points(bar.time);
        if (points == null) {
          throw _ApplyError('"${pos.label}" is not a position in ${_meterName(bar.time)}', pos.span);
        }
        return points.contains(t - bar.start);
      case _InstPos():
        return _instTimes(pos).contains(t);
      case _Offset():
        return _matches(pos.inner, _wrap(t - pos.offset));
      case _InGroup():
        return pos.offsets.contains(t.mod(pos.period));
      case _EveryNth(:final unit?):
        final k = t / unit;
        return k.denominator == 1 && k.numerator % pos.n == 0;
      case _EveryNth():
        return _nthNotes(pos).contains(t);
    }
  }

  bool where(Fraction t) =>
      _context(t) && (s.on.isEmpty || s.on.any((o) => _matches(o, t))) && !s.except.any((o) => _matches(o, t));

  bool hit(Hit h) => _picks(h) && where(h.time);

  /// Candidate times for adding notes: the "on" positions, or where the "with" instrument plays.
  List<Fraction> points({Fraction? grid}) {
    final out = <Fraction>{};
    final starts = p.barStarts;
    void addGrid(Fraction unit) {
      for (var t = Fraction.zero; t < p.length; t = t + unit) {
        out.add(t);
      }
    }

    if (grid != null) {
      addGrid(grid);
    } else if (s.on.isEmpty) {
      if (s.withInst == null) throw _ApplyError('say where: "on 1 and 3", "on every 8th" or "with bd"');
      out.addAll(_withTimes);
    } else {
      for (final pos in s.on) {
        out.addAll(_pointsOf(pos, starts));
      }
    }
    return [
      for (final t in out.toList()..sort())
        if (t < p.length && _context(t) && (grid == null || s.on.isEmpty || s.on.any((o) => _matches(o, t))))
          if (!s.except.any((o) => _matches(o, t))) t,
    ];
  }
}

extension on _Resolver {
  Iterable<Fraction> _pointsOf(_Pos pos, List<Fraction> starts) sync* {
    switch (pos) {
      case _GridPos():
        for (var i = 0; i < starts.length; i++) {
          final ts = p.barAt(starts[i]).time;
          final pts = pos.points(ts);
          if (pts == null) throw _ApplyError('"${pos.label}" is not a position in ${_meterName(ts)}', pos.span);
          yield* pts.map((x) => starts[i] + x);
        }
      case _EveryNth(:final unit?):
        for (var t = Fraction.zero; t < p.length; t = t + unit.scale(pos.n)) {
          yield t;
        }
      case _EveryNth():
        final times = {for (final h in p.hits) h.time}.toList()..sort();
        for (var i = 0; i < times.length; i += pos.n) {
          yield times[i];
        }
      case _InstPos():
        yield* _instTimes(pos);
      case _Offset():
        yield* _pointsOf(pos.inner, starts).map((t) => _wrap(t + pos.offset));
      case _InGroup():
        for (var t = Fraction.zero; t < p.length; t = t + pos.period) {
          for (final o in pos.offsets) {
            if (t + o < p.length) yield t + o;
          }
        }
    }
  }
}

String _meterName(TimeSignature ts) => '${ts.beats}/${ts.beatValue}';

/// Offset of a count label within a beat, or null when the beat has no such subdivision.
Fraction? _labelOffset(String label, bool compound) => switch ((label, compound)) {
  ('&' || 'and' || '+', false) => Fraction(1, 2),
  ('e', false) => Fraction(1, 4),
  ('a', false) => Fraction(3, 4),
  ('trip', false) => Fraction(1, 3),
  ('let', false) => Fraction(2, 3),
  ('&' || 'and' || '+', true) => Fraction(1, 3),
  ('a', true) => Fraction(2, 3),
  ('trip', true) => Fraction(1, 3),
  ('let', true) => Fraction(2, 3),
  _ => null,
};

bool _compoundBeat(Fraction beatLength) => beatLength.numerator == 3;

List<Fraction>? _labelPoints(TimeSignature ts, int? beat, String? label) {
  final starts = ts.beatStarts;
  final lengths = ts.beatLengths;
  final out = <Fraction>[];
  for (var b = 0; b < starts.length; b++) {
    if (beat != null && b != beat - 1) continue;
    if (label == null) {
      out.add(starts[b]);
      continue;
    }
    final off = _labelOffset(label, _compoundBeat(lengths[b]));
    if (off == null) return null;
    out.add(starts[b] + lengths[b] * off);
  }
  if (beat != null && beat > starts.length) return null;
  return out;
}

/// The last [count] slots of [unit] (null for beats) in a bar of [ts], or in each of its [beats]:
/// 1-based, or empty for every beat. Null when there is no such beat or the slots don't fit.
List<Fraction>? _lastPoints(TimeSignature ts, Fraction? unit, int count, List<int>? beats) {
  final starts = ts.beatStarts;
  if (unit == null) return count > starts.length ? null : starts.sublist(starts.length - count);
  final lengths = ts.beatLengths;
  final spans = beats == null
      ? [(Fraction.zero, ts.measureLength)]
      : [
          for (var b = 0; b < starts.length; b++)
            if (beats.isEmpty || beats.contains(b + 1)) (starts[b], lengths[b]),
        ];
  if (beats != null && beats.any((b) => b < 1 || b > starts.length)) return null;
  if (spans.any((s) => unit.scale(count) > s.$2)) return null;
  return [
    for (final (start, length) in spans)
      for (var k = count; k > 0; k--) start + length - unit.scale(k),
  ];
}

// --- Parser ------------------------------------------------------------------------------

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
      if (i + n > t.length) continue;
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

  static const _ordinals = {'other': 2, 'second': 2, 'third': 3, 'fourth': 4, 'fifth': 5, 'sixth': 6, 'seventh': 7};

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
      var n = count ?? ordinal() ?? 1;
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

  /// "1, 3 and 4 of every 5/16": the 1st, 3rd and 4th 16th of each group of five 16ths. The
  /// slots are the group's own note value: 16ths in 5/16, 8ths in 7/8, 16ths in "dotted 8th".
  _Pos? _ofGroup() {
    var j = i;
    final numbers = <int>[];
    while (j < t.length) {
      final m = _count.firstMatch(t[j]);
      if (m == null) break;
      numbers.add(int.parse(m[1]!));
      j++;
      if (j < t.length && (t[j] == 'and' || t[j] == '&&')) j++;
    }
    if (numbers.isEmpty || j + 1 >= t.length || t[j] != 'of' || t[j + 1] != 'every') return null;
    final from = i;
    i = j + 2;
    final raw = _fraction.firstMatch(peek ?? '');
    final group =
        grid() ?? fail('expected a group length like 5/16 or "dotted 8th" after "of every"', from: i, to: i + 1);
    final slot = raw != null ? Fraction(1, int.parse(raw[2]!)) : Fraction(1, group.denominator);
    final size = (group / slot).numerator;
    final offsets = <Fraction>[];
    for (final k in numbers) {
      if (k < 1 || k > size) {
        fail('a group of $group has $size slots; $k is out of range', from: from, to: j);
      }
      offsets.add(slot.scale(k - 1));
    }
    return _InGroup(group, offsets);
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

  /// Instruments (optional) then where-clauses.
  _Selection selection({bool instruments = true}) {
    final s = _Selection();
    if (instruments) {
      s.kind = kind();
      s.instruments = this.instruments();
      if (s.instruments == null) _notesWord();
    }
    while (!done) {
      if (accept('on') || accept('at')) {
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

  _Op op(Pattern Function(Pattern p, VariationContext c) run) => _Op(line, run);

  _Op parse() {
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
        });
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
    final to = [requireInstrument(usage)];
    while (!done) {
      final save = i;
      if (!accept('and')) accept('then');
      final next = instrument();
      if (next == null) {
        i = save;
        break;
      }
      to.add(next);
    }
    if (peek == 'in' && i + 1 < t.length && const {'turn', 'turns', 'order'}.contains(t[i + 1])) i += 2;
    final s = selection(instruments: false)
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
      final turn = {for (final (k, t) in times.indexed) t: to[k % to.length]};
      return _dedupe(p.copyWith(hits: [for (final h in p.hits) r.hit(h) ? _moveTo(h, turn[h.time]!) : h]));
    });
  }

  _Op _add() {
    const usage = 'add <inst> on <positions> [in <bars>] | add <inst> with <inst>';
    final style = _style();
    final inst = requireInstrument(usage);
    final s = selection(instruments: false);
    end(usage);
    if (s.on.isEmpty && s.withInst == null) fail('say where — usage: $usage');
    return op((p, c) {
      final r = _Resolver(p, s);
      final existing = {for (final h in p.hits) (h.instrument, h.time)};
      return p.copyWith(
        hits: [
          ...p.hits,
          for (final t in r.points())
            if (!existing.contains((inst, t))) _styled(Hit(inst, t), style),
        ],
      );
    });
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
    });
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
    });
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
    return op((p, c) {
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
    });
  }

  _Op _double() {
    const usage = 'double <inst> [by <duration>] [on ...]';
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
    });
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
    });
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
    final usage = '$verb [inst] [on <positions>] [in <bars>]';
    final s = selection();
    end(usage);
    final defaults = switch (verb) {
      'open' || 'close' || 'half-open' => {Drums.hihat},
      'bell' ||
      'choke' ||
      'edge' => {Drums.ride, Drums.crash, Drums.crash2, Drums.china, Drums.splash, Drums.hihat, Drums.stack},
      _ => null,
    };
    s.instruments ??= defaults;
    return op((p, c) {
      final r = _Resolver(p, s);
      return p.copyWith(hits: [for (final h in p.hits) r.hit(h) ? change(h) : h]);
    });
  }
}

Set<NoteModifier> _withMod(Hit h, NoteModifier add, [Set<NoteModifier> remove = const {}]) => {
  ...h.modifiers.difference(remove),
  add,
};

final Map<String, Hit Function(Hit)> _techniques = {
  'accent': (h) => h.copyWith(
    articulations: {...h.articulations, Articulation.accent},
    modifiers: h.modifiers.difference({NoteModifier.ghost}),
  ),
  'unaccent': (h) => h.copyWith(articulations: h.articulations.difference({Articulation.accent})),
  'ghost': (h) => h.copyWith(
    modifiers: _withMod(h, NoteModifier.ghost),
    articulations: h.articulations.difference({Articulation.accent}),
  ),
  'unghost': (h) => h.copyWith(modifiers: h.modifiers.difference({NoteModifier.ghost})),
  'open': (h) => h.copyWith(modifiers: _withMod(h, NoteModifier.open, {NoteModifier.closed, NoteModifier.halfOpen})),
  'close': (h) => h.copyWith(modifiers: _withMod(h, NoteModifier.closed, {NoteModifier.open, NoteModifier.halfOpen})),
  'half-open': (h) =>
      h.copyWith(modifiers: _withMod(h, NoteModifier.halfOpen, {NoteModifier.open, NoteModifier.closed})),
  'rimshot': (h) => h.copyWith(modifiers: _withMod(h, NoteModifier.rimshot, {NoteModifier.crossStick})),
  'cross-stick': (h) => h.copyWith(modifiers: _withMod(h, NoteModifier.crossStick, {NoteModifier.rimshot})),
  'bell': (h) => h.copyWith(modifiers: _withMod(h, NoteModifier.bell)),
  'choke': (h) => h.copyWith(modifiers: _withMod(h, NoteModifier.choke)),
  'edge': (h) => h.copyWith(modifiers: _withMod(h, NoteModifier.edge)),
  'flam': (h) => h.copyWith(grace: () => Grace.flam),
  'drag': (h) => h.copyWith(grace: () => Grace.drag),
  'ruff': (h) => h.copyWith(grace: () => Grace.ruff),
  'buzz': (h) => h.copyWith(buzz: true),
  'plain': (h) => Hit(h.instrument, h.time, sticking: h.sticking),
};

final Map<String, String> _styleWords = {
  for (final k in _techniques.keys)
    if (!const {'plain', 'unaccent', 'unghost'}.contains(k)) k: k,
  for (final e in _verbAliases.entries)
    if (_techniques.containsKey(e.value) && !const {'plain'}.contains(e.value)) e.key: e.value,
  'ghosted': 'ghost',
  'accented': 'accent',
  'flammed': 'flam',
  'dragged': 'drag',
  'buzzed': 'buzz',
  'opened': 'open',
};

const _verbAliases = {
  'closed': 'close',
  'halfopen': 'half-open',
  'crossstick': 'cross-stick',
  'xstick': 'cross-stick',
  'rim': 'rimshot',
  'rimshots': 'rimshot',
  'flams': 'flam',
  'drags': 'drag',
  'ghosts': 'ghost',
  'accents': 'accent',
  'clear': 'plain',
  'normal': 'plain',
};

String _gridName(Fraction unit) => switch ((unit.numerator, unit.denominator)) {
  (1, 4) => 'quarter',
  (1, 8) => '8th',
  (1, 16) => '16th',
  (1, 32) => '32nd',
  (1, 12) => 'triplet',
  (1, 24) => '16th triplet',
  (1, 20) => 'quintuplet',
  (1, 28) => 'septuplet',
  _ => unit.toString(),
};

String _swapHands(String s) => s.replaceAll('R', '\u0000').replaceAll('L', 'R').replaceAll('\u0000', 'L');

Pattern _leadLeft(Pattern p, VariationContext c) {
  final hasSticking = p.hits.any((h) => h.sticking != null);
  if (hasSticking) {
    return p.copyWith(
      hits: [for (final h in p.hits) h.sticking == null ? h : h.copyWith(sticking: () => _swapHands(h.sticking!))],
    );
  }
  return applyVariation(p, 'sticking LR', c);
}

Hit _moveTo(Hit h, String instrument) {
  var mods = h.modifiers;
  if (instrument != Drums.hihat) {
    mods = mods.difference({NoteModifier.open, NoteModifier.closed, NoteModifier.halfOpen});
  }
  if (!isCymbal(instrument)) mods = mods.difference({NoteModifier.bell, NoteModifier.choke, NoteModifier.edge});
  return h.copyWith(instrument: instrument, modifiers: mods);
}

Pattern _dedupe(Pattern p) {
  final seen = <(String, Fraction)>{};
  return p.copyWith(
    hits: [
      for (final h in p.hits)
        if (seen.add((h.instrument, h.time))) h,
    ],
  );
}

Pattern _scaleTime(Pattern p, Fraction factor) => Pattern(
  hits: [for (final h in p.hits) h.at(h.time * factor)],
  length: p.length * factor,
  time: p.bars.isNotEmpty ? p.bars.first.time : p.time,
  tempo: p.tempo,
  swing: p.swing,
);

int _gcd(int a, int b) => b == 0 ? a.abs() : _gcd(b, a % b);

int _lcm(int a, int b) => a ~/ _gcd(a, b) * b;

/// Grid of a beat when it changes between straight and triplet (compound) feel.
int _convertGrid(int g, {required bool toCompound}) {
  if (toCompound) return g % 3 == 0 ? g : (g.isEven ? g * 3 ~/ 2 : g);
  return g % 3 == 0 ? g * 2 ~/ 3 : g;
}

/// Rewrites [p] in [target]. Beats map one to one: per bar (beats beyond the source bar
/// wrap to its start; extra source beats are dropped), or as one stream when [continuous].
Pattern _convertTime(Pattern p, TimeSignature target, {required bool continuous}) {
  final f = p.fitted();
  final starts = f.barStarts;
  // Every source beat: absolute start, length, and its hits as offsets 0..1 in the beat.
  final beats = <({int bar, Fraction start, Fraction length, List<(Hit, Fraction)> hits})>[];
  for (var b = 0; b < f.bars.length; b++) {
    final ts = f.bars[b].time;
    for (var j = 0; j < ts.beatStarts.length; j++) {
      final s = starts[b] + ts.beatStarts[j];
      final l = ts.beatLengths[j];
      beats.add((
        bar: b,
        start: s,
        length: l,
        hits: [
          for (final h in f.hits)
            if (h.time >= s && h.time < s + l) (h, (h.time - s) / l),
        ],
      ));
    }
  }
  final perBar = target.beatStarts.length;
  final sources = <int>[];
  if (continuous) {
    final total = beats.length;
    var count = _lcm(total, perBar);
    if (count ~/ perBar > 32) count = (total + perBar - 1) ~/ perBar * perBar;
    sources.addAll([for (var k = 0; k < count; k++) k % total]);
  } else {
    for (var b = 0; b < f.bars.length; b++) {
      final own = [
        for (var k = 0; k < beats.length; k++)
          if (beats[k].bar == b) k,
      ];
      sources.addAll([for (var j = 0; j < perBar; j++) own[j % own.length]]);
    }
  }
  final hits = <Hit>[];
  final barCount = sources.length ~/ perBar;
  for (var k = 0; k < sources.length; k++) {
    final src = beats[sources[k]];
    final bar = k ~/ perBar;
    final j = k % perBar;
    final start = target.measureLength.scale(bar) + target.beatStarts[j];
    final length = target.beatLengths[j];
    for (final (hit, offset) in _convertBeat(src.hits, _compoundBeat(src.length), _compoundBeat(length))) {
      hits.add(hit.at(start + length * offset));
    }
  }
  return _dedupe(
    Pattern(
      hits: hits,
      length: target.measureLength.scale(barCount),
      bars: List.filled(barCount, BarSpec(target)),
      tempo: p.tempo,
      swing: p.swing,
    ),
  );
}

List<(Hit, Fraction)> _convertBeat(List<(Hit, Fraction)> hits, bool fromCompound, bool toCompound) {
  if (fromCompound == toCompound || hits.isEmpty) return hits;
  var g = 1;
  for (final (_, o) in hits) {
    g = _lcm(g, o.denominator);
  }
  final gTo = _convertGrid(g, toCompound: toCompound);
  final byInstrument = <String, List<(Hit, Fraction)>>{};
  for (final e in hits) {
    byInstrument.putIfAbsent(e.$1.instrument, () => []).add(e);
  }
  final out = <(Hit, Fraction)>[];
  for (final list in byInstrument.values) {
    var own = 1;
    for (final (_, o) in list) {
      own = _lcm(own, o.denominator);
    }
    final offsets = {for (final (_, o) in list) o};
    if (own >= 2 && offsets.length == own) {
      // A continuous line (8ths on the hi-hat) stays continuous on the new grid.
      final n = _convertGrid(own, toCompound: toCompound);
      list.sort((a, b) => a.$2.compareTo(b.$2));
      for (var k = 0; k < n; k++) {
        out.add((list[k * own ~/ n].$1, Fraction(k, n)));
      }
      continue;
    }
    for (final (h, o) in list) {
      final x = o * Fraction(gTo);
      final rounded = (2 * x.numerator + x.denominator) ~/ (2 * x.denominator);
      out.add((h, Fraction(rounded.clamp(0, gTo - 1), gTo)));
    }
  }
  return out;
}

/// Parses a grid name like "16th", "8ths" or "triplets" (null when it isn't one).
Fraction? parseGrid(String text) {
  final p = _Parser(text, 1);
  final g = p.grid();
  return p.done ? g : null;
}
