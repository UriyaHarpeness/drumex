part of '../variation.dart';

/// A line that was understood but changed nothing, and why.
typedef IdleChange = ({int line, String reason});

/// Whether two patterns are written and played the same.
bool _sameMusic(Pattern a, Pattern b) {
  if (identical(a, b)) return true;
  if (a.length != b.length || a.tempo != b.tempo || a.swing != b.swing || a.time != b.time) return false;
  if (a.hits.length != b.hits.length || a.bars.length != b.bars.length) return false;
  for (var i = 0; i < a.bars.length; i++) {
    if (a.bars[i].time != b.bars[i].time) return false;
  }
  for (var i = 0; i < a.hits.length; i++) {
    if (!_sameHit(a.hits[i], b.hits[i])) return false;
  }
  return true;
}

bool _sameHit(Hit a, Hit b) =>
    identical(a, b) ||
    a.instrument == b.instrument &&
        a.time == b.time &&
        a.grace == b.grace &&
        a.buzz == b.buzz &&
        a.sticking == b.sticking &&
        a.dynamic == b.dynamic &&
        a.hairpin == b.hairpin &&
        setEquals(a.modifiers, b.modifiers) &&
        setEquals(a.articulations, b.articulations);

/// Why [op] left [p] as it was, starting with the condition that rules out the most.
String _whyIdle(_Op op, Pattern p) {
  final s = op.selection;
  if (s == null) return 'it is already like that';
  final bars = s.bars;
  final count = p.barCount;
  if (bars != null && !Iterable<int>.generate(count).any((i) => bars.has(i, count))) {
    return count == 1 ? 'there is only 1 bar' : 'there are only $count bars, none of them picked';
  }
  bool plays(String? instrument, _Kind? kind) =>
      p.hits.any((h) => h.instrument == instrument && (kind?.test(h) ?? true));
  final together = s.withInst;
  if (together != null && !plays(together, s.withKind)) {
    final name = shortName(together);
    return '"with $name" means only where $name already plays, and it never does here'
        '${s.on.isEmpty ? '' : '; try it without "with $name"'}';
  }
  if (s.between case (final start, _) when !p.hits.any(start.test)) return 'nothing plays where "between" starts';
  final r = _Resolver(p, s);
  if (op.adds != null) {
    if (r.points(grid: op.grid).isEmpty) {
      for (final pos in s.on) {
        if (pos is _InstPos && pos.instruments != null && !p.hits.any(pos.test)) {
          return 'there is no ${pos.instruments!.map(shortName).join(' or ')} here';
        }
      }
      return 'no position fits all of these conditions';
    }
    return 'those notes are already there';
  }
  final instruments = s.instruments;
  if (instruments != null && !p.hits.any((h) => instruments.contains(h.instrument))) {
    return 'there is no ${instruments.map(shortName).join(' or ')} here';
  }
  if (s.kind != null && !p.hits.any(r._picks)) return 'no notes are of that kind';
  return p.hits.any(r.hit) ? 'those notes are already like that' : 'no notes are played there';
}
