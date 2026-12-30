part of '../variation.dart';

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

  /// Whether the steps before it take turns ("accent, ghost sn in turn").
  bool inTurn = false;
  _Kind? withKind;
  _Kind? withoutKind;

  bool get hasWhere =>
      on.isNotEmpty || except.isNotEmpty || bars != null || between != null || withInst != null || withoutInst != null;
}

/// Deals [steps] out over [times] in order, starting over after the last one. Turns run across barlines.
Map<Fraction, T> _turns<T>(Iterable<Fraction> times, List<T> steps) => {
  for (final (k, time) in times.indexed) time: steps[k % steps.length],
};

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
    return {
      for (var i = 0; i < times.length; i++)
        if (pos.slots.contains(i % pos.n + 1)) times[i],
    };
  });

  final Map<_InstPos, Set<Fraction>> _inst = {};

  Set<Fraction> _instTimes(_InstPos pos) => _inst.putIfAbsent(pos, () {
    final times = <Fraction>{
      for (final h in p.hits)
        if (pos.test(h)) h.time,
    }.toList()..sort();
    return {
      for (var i = 0; i < times.length; i++)
        if (pos.slots.contains(i % pos.n + 1)) times[i],
    };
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
        for (var i = 0; i < times.length; i++) {
          if (pos.slots.contains(i % pos.n + 1)) yield times[i];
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
