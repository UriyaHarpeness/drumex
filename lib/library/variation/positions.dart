part of '../variation.dart';

sealed class _Pos {
  /// 1-based column and length in the line, for error messages.
  (int, int)? span;
}

/// Where [instruments] (any, when null) play notes of [kind]; [slots] (1-based) of every [n] of
/// those notes.
class _InstPos extends _Pos {
  final Set<String>? instruments;
  final int n;
  final _Kind? kind;
  final List<int> slots;
  _InstPos(this.instruments, [this.n = 1, this.kind, this.slots = const [1]]);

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

/// [slots] (1-based) of every [n] notes (when [unit] is null) or every [n]th slot of [unit],
/// counted from the start of the pattern, across barlines.
class _EveryNth extends _Pos {
  final int n;
  final Fraction? unit;
  final List<int> slots;
  _EveryNth(this.n, this.unit, [this.slots = const [1]]);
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
