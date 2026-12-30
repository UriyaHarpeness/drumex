part of '../variation.dart';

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
  final hasHands = p.hits.any((h) => h.instrument == Drums.rightHand || h.instrument == Drums.leftHand);
  final hasSticking = p.hits.any((h) => h.sticking != null);
  if (hasHands || hasSticking) {
    return p.copyWith(
      hits: [
        for (final h in p.hits)
          h.copyWith(
            instrument: h.instrument == Drums.rightHand
                ? Drums.leftHand
                : h.instrument == Drums.leftHand
                ? Drums.rightHand
                : h.instrument,
            sticking: h.sticking == null ? null : () => _swapHands(h.sticking!),
          ),
      ],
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
