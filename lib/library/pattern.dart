import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/foundation.dart' show mergeSort;

/// Ornaments written before a note.
enum Grace { flam, drag, ruff }

/// The hands on a pad, written on their own lines.
const handInstruments = {Drums.rightHand, Drums.leftHand};

/// How hands-only parts are shown: sticking letters on one line, or a line per hand.
enum HandsView {
  /// A line per hand when some note is played by both hands, letters otherwise.
  auto,
  sticking,
  voices,
}

/// How drum set parts are written: on the five-line staff, or on two lines, the hands on the
/// upper line and the feet on the lower (as in many groove books).
enum DrumStaff { fiveLines, twoLines }

/// One stroke at an absolute [time] (whole notes from the start of the pattern).
class Hit {
  final String instrument;
  final Fraction time;
  final Set<NoteModifier> modifiers;
  final Set<Articulation> articulations;
  final Grace? grace;
  final bool buzz;
  final String? sticking;

  /// A dynamic mark (p, mf, ...) and hairpin start or end written at this note.
  final Dynamic? dynamic;
  final HairpinMark? hairpin;

  const Hit(
    this.instrument,
    this.time, {
    this.modifiers = const {},
    this.articulations = const {},
    this.grace,
    this.buzz = false,
    this.sticking,
    this.dynamic,
    this.hairpin,
  });

  Hit copyWith({
    String? instrument,
    Fraction? time,
    Set<NoteModifier>? modifiers,
    Set<Articulation>? articulations,
    Grace? Function()? grace,
    bool? buzz,
    String? Function()? sticking,
    Dynamic? Function()? dynamic,
    HairpinMark? Function()? hairpin,
  }) => Hit(
    instrument ?? this.instrument,
    time ?? this.time,
    modifiers: modifiers ?? this.modifiers,
    articulations: articulations ?? this.articulations,
    grace: grace != null ? grace() : this.grace,
    buzz: buzz ?? this.buzz,
    sticking: sticking != null ? sticking() : this.sticking,
    dynamic: dynamic != null ? dynamic() : this.dynamic,
    hairpin: hairpin != null ? hairpin() : this.hairpin,
  );

  Hit at(Fraction t) => copyWith(time: t);
}

/// A bar of a [Pattern]: its meter and, per voice, optional segment lengths that override
/// the beats (a segment holding a tuplet across two beats, for instance).
class BarSpec {
  final TimeSignature time;
  final Map<Voice, List<Fraction>> spans;

  const BarSpec(this.time, [this.spans = const {}]);

  Fraction get length => time.measureLength;
}

/// A drum part: hits on a timeline of [length] whole notes.
///
/// [bars] lays the timeline out in bars. It may be empty for a "stream" (a cell of any
/// length, like three sixteenths): streams are repeated until they line up with bars of
/// [time] when they are compiled or combined.
class Pattern {
  final List<Hit> hits;
  final Fraction length;
  final List<BarSpec> bars;
  final TimeSignature time;
  final double? tempo;
  final SwingFeel swing;

  /// Boxed labels by bar index (like page numbers), each after a double barline.
  final Map<int, String> labels;

  Pattern({
    required List<Hit> hits,
    required this.length,
    this.bars = const [],
    TimeSignature? time,
    this.tempo,
    this.swing = SwingFeel.none,
    this.labels = const {},
  }) : hits = List.unmodifiable(_byTime(hits)),
       time = time ?? (bars.isNotEmpty ? bars.first.time : TimeSignature.fourFour);

  /// Notes at the same time keep their order, which List.sort doesn't promise.
  static List<Hit> _byTime(List<Hit> hits) {
    final out = [...hits];
    mergeSort(out, compare: (a, b) => a.time.compareTo(b.time));
    return out;
  }

  /// An empty pattern of [count] bars.
  factory Pattern.rest(TimeSignature time, [int count = 1]) =>
      Pattern(hits: const [], length: time.measureLength.scale(count), bars: List.filled(count, BarSpec(time)));

  bool get isFitted => bars.isNotEmpty && _sum(bars.map((b) => b.length)) == length;

  Pattern copyWith({
    List<Hit>? hits,
    Fraction? length,
    List<BarSpec>? bars,
    TimeSignature? time,
    double? Function()? tempo,
    SwingFeel? swing,
    Map<int, String>? labels,
  }) => Pattern(
    hits: hits ?? this.hits,
    length: length ?? this.length,
    bars: bars ?? this.bars,
    time: time ?? this.time,
    tempo: tempo != null ? tempo() : this.tempo,
    swing: swing ?? this.swing,
    labels: labels ?? this.labels,
  );

  /// This pattern with [label] on its first bar.
  Pattern labelled(String label) => copyWith(labels: {...labels, 0: label});

  /// Start times of the bars (fitted patterns) or of [time]-sized bars (streams).
  late final List<Fraction> barStarts = List.unmodifiable(_barStarts());

  List<Fraction> _barStarts() {
    final result = <Fraction>[];
    var t = Fraction.zero;
    if (bars.isNotEmpty) {
      for (final b in bars) {
        if (t >= length) break;
        result.add(t);
        t = t + b.length;
      }
    }
    while (t < length) {
      result.add(t);
      t = t + time.measureLength;
    }
    return result;
  }

  /// The bar containing [t]: its index, start and meter.
  ({int index, Fraction start, TimeSignature time}) barAt(Fraction t) {
    final starts = barStarts;
    var i = 0;
    while (i + 1 < starts.length && starts[i + 1] <= t) {
      i++;
    }
    return (index: i, start: starts.isEmpty ? Fraction.zero : starts[i], time: i < bars.length ? bars[i].time : time);
  }

  int get barCount => barStarts.length;

  /// Repeats a stream until it ends on a barline (padding with silence when that would
  /// take more than [maxBars]). Fitted patterns are returned unchanged.
  Pattern fitted({int maxBars = 32}) {
    if (isFitted) return this;
    if (bars.isNotEmpty) {
      // Bars given but not covering the length: extend with the last meter.
      final specs = [...bars];
      var covered = _sum(specs.map((b) => b.length));
      while (covered < length) {
        specs.add(BarSpec(specs.last.time));
        covered = covered + specs.last.length;
      }
      return copyWith(bars: specs, length: covered);
    }
    final bar = time.measureLength;
    if (length.isZero) return Pattern.rest(time).copyWith(tempo: () => tempo, swing: swing);
    final total = fractionLcm(length, bar);
    if (total / bar > Fraction(maxBars)) {
      final count = (length / bar).ceilToInt();
      return copyWith(length: bar.scale(count), bars: List.filled(count, BarSpec(time)));
    }
    return repeated((total / length).toInt()).copyWith(bars: List.filled((total / bar).toInt(), BarSpec(time)));
  }

  /// The pattern played [times] times in a row.
  Pattern repeated(int times) {
    final out = <Hit>[];
    for (var k = 0; k < times; k++) {
      final offset = length.scale(k);
      out.addAll(hits.map((h) => h.at(h.time + offset)));
    }
    final specs = <BarSpec>[for (var k = 0; k < times; k++) ...bars];
    return copyWith(
      hits: out,
      length: length.scale(times),
      bars: specs,
      labels: {
        for (var k = 0; k < times; k++)
          for (final MapEntry(key: i, value: label) in labels.entries) i + k * bars.length: label,
      },
    );
  }

  /// This pattern followed by [other] (both fitted to bars).
  Pattern then(Pattern other) {
    final a = fitted();
    final b = other.fitted();
    return a.copyWith(
      hits: [...a.hits, ...b.hits.map((h) => h.at(h.time + a.length))],
      length: a.length + b.length,
      bars: [...a.bars, ...b.bars],
      labels: {...a.labels, for (final MapEntry(key: i, value: label) in b.labels.entries) i + a.bars.length: label},
    );
  }

  /// Both patterns played together; the shorter one repeats until both line up.
  Pattern layer(Pattern other, {int maxBars = 32}) {
    final total = fractionLcm(length, other.length);
    final bar = (isFitted ? bars.first : (other.isFitted ? other.bars.first : BarSpec(time))).length;
    Pattern cover(Pattern p, Fraction to) {
      final n = (to / p.length).ceilToInt();
      final r = p.repeated(n);
      return r.copyWith(
        hits: [
          for (final h in r.hits)
            if (h.time < to) h,
        ],
        length: to,
      );
    }

    final to = total / bar > Fraction(maxBars) ? Fraction.max(length, other.length) : total;
    final a = cover(this, to);
    final b = cover(other, to);
    final base = a.isFitted ? a : (b.isFitted ? b.copyWith(hits: a.hits) : a);
    final taken = {for (final h in a.hits) (h.time, h.instrument)};
    final merged = [
      ...a.hits,
      for (final h in b.hits)
        if (taken.add((h.time, h.instrument))) h,
    ];
    return base.copyWith(
      hits: merged,
      tempo: () => tempo ?? other.tempo,
      swing: swing != SwingFeel.none ? swing : other.swing,
      labels: labels.isNotEmpty ? labels : other.labels,
    );
  }

  /// Bars [from]..[to] (zero-based, inclusive) of the fitted pattern.
  Pattern slice(int from, int to) {
    final f = fitted();
    final starts = f.barStarts;
    final start = starts[from];
    final end = to + 1 < starts.length ? starts[to + 1] : f.length;
    return f.copyWith(
      hits: [
        for (final h in f.hits)
          if (h.time >= start && h.time < end) h.at(h.time - start),
      ],
      length: end - start,
      bars: f.bars.sublist(from, to + 1),
      labels: {
        for (final MapEntry(key: i, value: label) in f.labels.entries)
          if (i >= from && i <= to) i - from: label,
      },
    );
  }

  /// Compiles to a [Score] for display and playback. [labels] marks bars by index (like
  /// exercise numbers), with a double barline before each labelled bar.
  /// Hands-only parts always get their own two lines; [staff] is for the drum set.
  Score toScore({
    String? title,
    String? subtitle,
    String? composer,
    DrumKit? kit,
    Map<int, String> labels = const {},
    DrumStaff staff = DrumStaff.fiveLines,
  }) {
    final hands = hits.isNotEmpty && hits.every((h) => handInstruments.contains(h.instrument));
    final twoLines = !hands && staff == DrumStaff.twoLines;
    final k = twoLines ? (kit ?? DrumKit.standard()).onTwoLines() : kit ?? DrumKit.standard();
    final f = fitted();
    labels = {...f.labels, ...labels};
    final starts = f.barStarts;
    final used = {for (final h in f.hits) k[h.instrument].voice};
    final measures = <Measure>[];
    TimeSignature? previous;
    for (var i = 0; i < f.bars.length; i++) {
      final spec = f.bars[i];
      final start = starts[i];
      final end = start + spec.length;
      final barHits = [
        for (final h in f.hits)
          if (h.time >= start && h.time < end) h.at(h.time - start),
      ];
      List<VoiceElement> voice(Voice v) => !used.contains(v) && (v == Voice.down || used.isNotEmpty)
          ? const []
          : _compileVoice(
              [
                for (final h in barHits)
                  if (k[h.instrument].voice == v) h,
              ],
              spec.spans[v] ?? spec.time.beatLengths,
              spec.time.beatLengths.toSet(),
            );
      measures.add(
        Measure(
          up: voice(Voice.up),
          down: voice(Voice.down),
          timeSignature: previous == null || previous == spec.time ? null : spec.time,
          label: labels[i],
          barline: labels.containsKey(i + 1) ? BarlineType.double : null,
        ),
      );
      previous = spec.time;
    }
    final first = f.bars.first.time;
    return Score(
      staffLines: hands || twoLines ? 2 : 5,
      title: title,
      subtitle: subtitle,
      composer: composer,
      tempo: f.tempo == null ? null : Tempo(f.tempo!, beatUnit: _beatUnit(first)),
      swing: f.swing,
      timeSignature: first,
      kit: k,
      measures: measures,
    );
  }
}

Fraction _beatUnit(TimeSignature ts) {
  final beat = ts.beatLengths.first;
  return beat.numerator == 3 ? Dur.dotted(Fraction(2, beat.denominator)) : beat;
}

Fraction _sum(Iterable<Fraction> values) => values.fold(Fraction.zero, (a, b) => a + b);

int _gcd(int a, int b) => b == 0 ? a.abs() : _gcd(b, a % b);

int _lcm(int a, int b) => a ~/ _gcd(a, b) * b;

/// Least common multiple of two positive fractions.
Fraction fractionLcm(Fraction a, Fraction b) =>
    Fraction(_lcm(a.numerator, b.numerator), _gcd(a.denominator, b.denominator));

extension FractionMath on Fraction {
  int toInt() => numerator ~/ denominator;
  int ceilToInt() => (numerator + denominator - 1) ~/ denominator;
}

/// Plain written values: powers of two, single dotted.
bool _isPlain(Fraction f) => f.isPowerOfTwo || (f.numerator == 3 && (Fraction(f.denominator, 2)).isPowerOfTwo);

/// Notes and rests for one voice of a bar. Each segment (a beat, or a span) is written on
/// the finest grid its onsets need; grids that aren't plain become tuplets.
List<VoiceElement> _compileVoice(List<Hit> hits, List<Fraction> segments, Set<Fraction> beats) {
  final out = <VoiceElement>[];
  var start = Fraction.zero;
  for (final length in segments) {
    final end = start + length;
    final inSegment = [
      for (final h in hits)
        if (h.time >= start && h.time < end) h,
    ];
    out.addAll(_compileSegment(inSegment, start, length, singleBeat: beats.contains(length)));
    start = end;
  }
  return _mergeRests(out);
}

/// Dotted slots are only used within a single beat; across beats they'd need ties, so a
/// longer segment gets a tuplet instead (4:3 rather than dotted 8ths over three beats).
List<VoiceElement> _compileSegment(List<Hit> hits, Fraction start, Fraction length, {required bool singleBeat}) {
  if (hits.isEmpty) return [Rest(length)];
  var n = 1;
  for (final h in hits) {
    n = _lcm(n, ((h.time - start) / length).denominator);
  }
  final slot = length / Fraction(n);
  // The written slot value and how many of them fill the segment normally.
  Fraction written = slot;
  var normal = n;
  if (!(singleBeat ? _isPlain(slot) : slot.isPowerOfTwo)) {
    final options = <(Fraction, int)>[];
    for (var d = 1; d <= 128; d *= 2) {
      final w = Fraction(1, d);
      final m = length / w;
      if (m.denominator == 1) options.add((w, m.numerator));
    }
    final below = options.where((o) => o.$2 <= n).toList();
    final pick = below.isNotEmpty ? below.last : options.first;
    written = pick.$1;
    normal = pick.$2;
  }
  final byTime = <Fraction, List<Hit>>{};
  for (final h in hits) {
    byTime.putIfAbsent(h.time, () => []).add(h);
  }
  final times = byTime.keys.toList()..sort();
  final events = <VoiceElement>[];
  var cursor = 0;
  for (var i = 0; i < times.length; i++) {
    final k = ((times[i] - start) / slot).toInt();
    if (k > cursor) events.add(Rest(written.scale(k - cursor)));
    final next = i + 1 < times.length ? ((times[i + 1] - start) / slot).toInt() : n;
    var units = next - k;
    // Drum notes don't sustain: use the longest plain value, then rest.
    while (units > 1 && !_isPlain(written.scale(units))) {
      units--;
    }
    events.add(_event(byTime[times[i]]!, written.scale(units)));
    if (next - k > units) events.add(Rest(written.scale(next - k - units)));
    cursor = next;
  }
  if (normal == n) return events;
  return [Tuplet(n, normal, events)];
}

NoteEvent _event(List<Hit> chord, Fraction duration) {
  final grace = chord.map((h) => h.grace).firstWhere((g) => g != null, orElse: () => null);
  var graceInstrument = chord.firstWhere((h) => h.grace != null, orElse: () => chord.first).instrument;
  // A flam on one hand is played by the other.
  if (handInstruments.contains(graceInstrument)) {
    graceInstrument = graceInstrument == Drums.rightHand ? Drums.leftHand : Drums.rightHand;
  }
  final sticking = chord.map((h) => h.sticking).firstWhere((s) => s != null, orElse: () => null);
  final dynamic = chord.map((h) => h.dynamic).firstWhere((d) => d != null, orElse: () => null);
  final hairpin = chord.map((h) => h.hairpin).firstWhere((m) => m != null, orElse: () => null);
  return NoteEvent(
    [for (final h in chord) Note(h.instrument, modifiers: h.modifiers)],
    duration,
    articulations: {for (final h in chord) ...h.articulations},
    roll: chord.any((h) => h.buzz) ? const Roll.buzz() : null,
    grace: switch (grace) {
      Grace.flam => GraceNotes.flam(instrument: graceInstrument),
      Grace.drag => GraceNotes.drag(instrument: graceInstrument),
      Grace.ruff => GraceNotes.ruff(instrument: graceInstrument),
      null => null,
    },
    sticking: sticking == null ? const [] : [sticking],
    dynamic: dynamic,
    hairpin: hairpin,
  );
}

List<VoiceElement> _mergeRests(List<VoiceElement> elements) {
  final out = <VoiceElement>[];
  for (final e in elements) {
    if (e is Rest && out.isNotEmpty && out.last is Rest) {
      out[out.length - 1] = Rest((out.last as Rest).duration + e.duration);
    } else {
      out.add(e);
    }
  }
  return out;
}

/// Pad parts: one line per hand, or one drum with sticking letters.
extension Hands on Pattern {
  bool get _writtenForHands => hits.isNotEmpty && hits.every((h) => handInstruments.contains(h.instrument));

  /// Every note is for the hands: written on the hand lines, or all on one drum with R, L or
  /// B under every note.
  bool get isHandsOnly {
    if (hits.isEmpty) return false;
    if (_writtenForHands) return true;
    final instruments = {for (final h in hits) h.instrument};
    return instruments.length == 1 && hits.every((h) => const {'R', 'L', 'B'}.contains(h.sticking?.toUpperCase()));
  }

  /// Some note is played by both hands at once.
  bool get hasBothHands {
    if (_writtenForHands) {
      final right = {
        for (final h in hits)
          if (h.instrument == Drums.rightHand) h.time,
      };
      return hits.any((h) => h.instrument == Drums.leftHand && right.contains(h.time));
    }
    return hits.any((h) => h.sticking?.toUpperCase() == 'B');
  }

  /// [view] applied to a hands-only part; other parts are returned unchanged.
  Pattern withHandsView(HandsView view) {
    if (!isHandsOnly) return this;
    final voices = switch (view) {
      HandsView.auto => hasBothHands,
      HandsView.sticking => false,
      HandsView.voices => true,
    };
    return voices ? _inTwoVoices() : _onOneLine();
  }

  Pattern _inTwoVoices() {
    if (_writtenForHands) return copyWith(hits: [for (final h in hits) h.copyWith(sticking: () => null)]);
    return copyWith(
      hits: [
        for (final h in hits)
          ...switch (h.sticking!.toUpperCase()) {
            'R' => [h.copyWith(instrument: Drums.rightHand, sticking: () => null)],
            'L' => [h.copyWith(instrument: Drums.leftHand, sticking: () => null)],
            _ => [
              h.copyWith(instrument: Drums.rightHand, sticking: () => null),
              h.copyWith(instrument: Drums.leftHand, sticking: () => null, grace: () => null),
            ],
          },
      ],
    );
  }

  /// The hand lines merged onto the snare, with R, L or B under each note.
  Pattern _onOneLine() {
    if (!_writtenForHands) return this;
    final byTime = <Fraction, List<Hit>>{};
    for (final h in hits) {
      byTime.putIfAbsent(h.time, () => []).add(h);
    }
    return copyWith(
      hits: [
        for (final MapEntry(key: t, value: at) in byTime.entries)
          Hit(
            Drums.snare,
            t,
            modifiers: {for (final h in at) ...h.modifiers},
            articulations: {for (final h in at) ...h.articulations},
            grace: at.map((h) => h.grace).firstWhere((g) => g != null, orElse: () => null),
            buzz: at.any((h) => h.buzz),
            sticking: at.length > 1 ? 'B' : (at.single.instrument == Drums.rightHand ? 'R' : 'L'),
            dynamic: at.map((h) => h.dynamic).firstWhere((d) => d != null, orElse: () => null),
            hairpin: at.map((h) => h.hairpin).firstWhere((m) => m != null, orElse: () => null),
          ),
      ],
    );
  }
}
