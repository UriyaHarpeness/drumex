import '../model/elements.dart';
import '../model/fraction.dart';
import '../model/instrument.dart';
import '../model/score.dart';
import '../model/time_signature.dart';

class NotationException implements Exception {
  final String message;
  final int? measureIndex;

  NotationException(this.message, [this.measureIndex]);

  @override
  String toString() =>
      measureIndex == null ? 'NotationException: $message' : 'NotationException (bar ${measureIndex! + 1}): $message';
}

/// A tuplet instance in a normalized voice.
class TupletSpan {
  final Tuplet source;
  final TupletSpan? parent;

  /// Real start/end within the measure.
  final Fraction start;
  final Fraction end;

  /// 0 for an outermost tuplet.
  final int depth;

  final List<NItem> items = [];
  final List<TupletSpan> children = [];

  TupletSpan(this.source, this.parent, this.start, this.end) : depth = parent == null ? 0 : parent.depth + 1;

  TupletSpan get root => parent == null ? this : parent!.root;

  /// All items including those of nested tuplets.
  List<NItem> get allItems {
    final result = <NItem>[];
    void visit(TupletSpan s) {
      result.addAll(s.items);
      for (final c in s.children) {
        visit(c);
      }
    }

    visit(this);
    result.sort((a, b) => a.start.compareTo(b.start));
    return result;
  }
}

/// A single drawable note/chord or rest after splitting into representable values.
class NItem {
  final Voice voice;
  final int measureIndex;

  /// Real time within the measure and real duration.
  final Fraction start;
  final Fraction duration;

  /// Written base value (power of two, e.g. 1/8) and number of augmentation dots.
  final Fraction base;
  final int dots;

  /// Empty for rests.
  final List<Note> notes;
  final bool visible;

  /// The source event (also set on tied continuation fragments).
  final NoteEvent? event;

  /// False for the 2nd+ fragments of a split/tied event; modifiers are drawn on the first only.
  final bool isFirstFragment;

  /// Whole-measure rest, drawn as a centered whole rest.
  final bool measureRest;

  /// Innermost tuplet containing this item.
  final TupletSpan? tuplet;

  /// Index path of the source element within the voice list (into tuplet children).
  final List<int> path;

  /// Instruments whose notes are tied to the next item of the same voice.
  final Set<String> tiesForward;

  NItem({
    required this.voice,
    required this.measureIndex,
    required this.start,
    required this.duration,
    required this.base,
    required this.dots,
    required this.notes,
    required this.visible,
    required this.event,
    required this.isFirstFragment,
    required this.path,
    this.measureRest = false,
    this.tuplet,
    Set<String>? tiesForward,
  }) : tiesForward = tiesForward ?? {};

  bool get isRest => notes.isEmpty;

  Fraction get end => start + duration;

  /// Beam/flag count: 1 for eighths, 2 for sixteenths...
  int get flagCount {
    var count = 0;
    var v = base;
    final eighth = Fraction(1, 8);
    while (v <= eighth) {
      count++;
      v = v.scale(2);
    }
    return count;
  }

  @override
  String toString() =>
      '${isRest ? 'rest' : notes.map((n) => n.instrument).join('+')}@$start ${base.toJson()}${'.' * dots}';
}

/// The result of normalizing one measure.
class NormalizedMeasure {
  final int index;
  final TimeSignature timeSignature;
  final Fraction start;
  final Fraction length;
  final Map<Voice, List<NItem>> voices;
  final Map<Voice, List<TupletSpan>> tuplets;

  NormalizedMeasure(this.index, this.timeSignature, this.start, this.length, this.voices, this.tuplets);
}

/// Representation of a duration as a single (dotted) note value.
(Fraction base, int dots)? representable(Fraction d) {
  if (!d.isPositive) return null;
  for (var dots = 0; dots <= 2; dots++) {
    // d = base * (2 - 2^-dots)  =>  base = d / ((2^(dots+1) - 1) / 2^dots)
    final factor = Fraction((1 << (dots + 1)) - 1, 1 << dots);
    final base = d / factor;
    if (base.isPowerOfTwo && base <= Fraction(2)) return (base, dots);
  }
  return null;
}

/// Largest single (dotted) note value not exceeding [d].
Fraction largestRepresentable(Fraction d) {
  var base = Fraction(2);
  while (base > d) {
    base = base / Fraction(2);
  }
  var best = base;
  for (final factor in [Fraction(3, 2), Fraction(7, 4)]) {
    final v = base * factor;
    if (v <= d) best = v;
  }
  return best;
}

/// Largest power of two `p <= limit` such that [offset] is a multiple of `p`.
Fraction largestAlignedPow2(Fraction offset, Fraction limit) {
  var p = Fraction(2);
  while (p > limit || !offset.mod(p).isZero) {
    p = p / Fraction(2);
    if (p < Fraction(1, 1024)) return p;
  }
  return p;
}

class _Carry {
  final List<Note> notes;
  final Fraction remaining;
  final NoteEvent? event;
  final bool isRest;
  final List<int> path;

  _Carry(this.notes, this.remaining, this.event, this.isRest, this.path);
}

/// A flat span to be split at the top level of a voice.
class _Span {
  final Fraction start;
  final Fraction length;
  final List<Note> notes;
  final NoteEvent? event;
  final bool visible;
  final bool continuation;
  final List<int> path;
  final bool tieOut;

  _Span(
    this.start,
    this.length,
    this.notes,
    this.event,
    this.visible,
    this.continuation,
    this.path, {
    this.tieOut = false,
  });

  bool get isRest => notes.isEmpty;
}

/// Converts the authored score into split, tied, rest-filled items per measure and voice.
class Normalizer {
  final Score score;

  Normalizer(this.score);

  List<NormalizedMeasure> run() {
    final result = <NormalizedMeasure>[];
    var ts = score.timeSignature;
    var start = Fraction.zero;
    final carries = <Voice, _Carry?>{Voice.up: null, Voice.down: null};
    for (var i = 0; i < score.measures.length; i++) {
      final m = score.measures[i];
      ts = m.timeSignature ?? ts;
      final length = ts.measureLength;
      final routed = _route(m, i);
      final voices = <Voice, List<NItem>>{};
      final tuplets = <Voice, List<TupletSpan>>{};
      for (final v in Voice.values) {
        final elements = routed[v]!;
        final carry = carries[v];
        if (elements.isEmpty && carry == null) {
          voices[v] = [];
          tuplets[v] = [];
          continue;
        }
        final vn = _VoiceNormalizer(i, v, ts, length);
        voices[v] = vn.run(elements, carry);
        tuplets[v] = vn.tuplets;
        carries[v] = vn.carryOut;
      }
      _resolveEventTies(voices);
      result.add(NormalizedMeasure(i, ts, start, length, voices, tuplets));
      start = start + length;
    }
    _linkTiesAcrossMeasures(result);
    return result;
  }

  Map<Voice, List<VoiceElement>> _route(Measure m, int index) {
    final combined = m.combined;
    if (combined == null) return {Voice.up: m.up, Voice.down: m.down};
    final up = <VoiceElement>[];
    final down = <VoiceElement>[];
    for (final e in combined) {
      final (u, d) = _split(e, index);
      up.add(u);
      down.add(d);
    }
    bool hasNotes(List<VoiceElement> l) => l.any(_containsNotes);
    return {Voice.up: hasNotes(up) ? up : const [], Voice.down: hasNotes(down) ? down : const []};
  }

  static bool _containsNotes(VoiceElement e) => switch (e) {
    NoteEvent() => e.notes.isNotEmpty,
    Rest() => false,
    Tuplet() => e.children.any(_containsNotes),
  };

  (VoiceElement, VoiceElement) _split(VoiceElement e, int index) {
    switch (e) {
      case Rest():
        return (e, e);
      case Tuplet():
        final ups = <VoiceElement>[];
        final downs = <VoiceElement>[];
        for (final c in e.children) {
          final (u, d) = _split(c, index);
          ups.add(u);
          downs.add(d);
        }
        return (
          Tuplet(e.actual, e.normal, ups, number: e.number, bracket: e.bracket),
          Tuplet(e.actual, e.normal, downs, number: e.number, bracket: e.bracket),
        );
      case NoteEvent():
        final upNotes = <Note>[];
        final downNotes = <Note>[];
        for (final n in e.notes) {
          final def = score.kit.instruments[n.instrument];
          if (def == null) {
            throw NotationException('Unknown instrument "${n.instrument}"', index);
          }
          (def.voice == Voice.up ? upNotes : downNotes).add(n);
        }
        VoiceElement part(List<Note> notes, bool primary) {
          if (notes.isEmpty) return Rest(e.duration);
          if (primary) return e.copyWith(notes: notes);
          // Event-level marks stay with the primary (hands) part.
          return NoteEvent(notes, e.duration, tie: e.tie, beam: e.beam);
        }
        final upPrimary = upNotes.isNotEmpty;
        return (part(upNotes, upPrimary), part(downNotes, !upPrimary));
    }
  }

  /// Applies `NoteEvent.tie` to the last fragment of each event: ties instruments that are
  /// also present in the next note item of the voice.
  void _resolveEventTies(Map<Voice, List<NItem>> voices) {
    for (final items in voices.values) {
      for (var i = 0; i < items.length; i++) {
        final it = items[i];
        if (it.isRest || it.event?.tie != true) continue;
        final isLastFragment =
            i + 1 >= items.length || !identical(items[i + 1].event, it.event) || items[i + 1].isFirstFragment;
        if (!isLastFragment) continue;
        for (final n in it.notes) {
          it.tiesForward.add(n.instrument);
        }
      }
    }
  }

  void _linkTiesAcrossMeasures(List<NormalizedMeasure> measures) {
    // Ties are resolved at drawing time against the next note item in the voice; nothing to
    // do here except dropping ties to instruments that never follow.
    for (var mi = 0; mi < measures.length; mi++) {
      for (final v in Voice.values) {
        final items = measures[mi].voices[v]!;
        for (var i = 0; i < items.length; i++) {
          final it = items[i];
          if (it.tiesForward.isEmpty) continue;
          final next = _nextItem(measures, mi, v, i);
          if (next == null || next.isRest) {
            it.tiesForward.clear();
          } else {
            it.tiesForward.retainWhere((inst) => next.notes.any((n) => n.instrument == inst));
          }
        }
      }
    }
  }

  static NItem? _nextItem(List<NormalizedMeasure> measures, int mi, Voice v, int i) {
    final items = measures[mi].voices[v]!;
    if (i + 1 < items.length) return items[i + 1];
    for (var m = mi + 1; m < measures.length; m++) {
      final next = measures[m].voices[v]!;
      if (next.isNotEmpty) return next.first;
    }
    return null;
  }
}

class _VoiceNormalizer {
  final int measureIndex;
  final Voice voice;
  final TimeSignature ts;
  final Fraction length;
  final List<NItem> items = [];
  final List<TupletSpan> tuplets = [];
  _Carry? carryOut;

  _VoiceNormalizer(this.measureIndex, this.voice, this.ts, this.length);

  late final List<Fraction> _beatStarts = ts.beatStarts;
  late final List<Fraction> _beatLengths = ts.beatLengths;

  bool get _hasMiddle => !ts.isCompound && ts.groups.length >= 4 && ts.groups.length.isEven;

  Fraction get _middle => length / Fraction(2);

  List<NItem> run(List<VoiceElement> elements, _Carry? carry) {
    final spans = <Object>[]; // _Span | (Tuplet, Fraction start, List<int> path)
    var t = Fraction.zero;
    if (carry != null) {
      final len = Fraction.min(carry.remaining, length);
      spans.add(_Span(t, len, carry.notes, carry.event, true, true, carry.path, tieOut: carry.remaining > length));
      t = t + len;
      if (carry.remaining > length) {
        carryOut = _Carry(carry.notes, carry.remaining - length, carry.event, carry.isRest, carry.path);
      }
    }
    for (var i = 0; i < elements.length; i++) {
      final e = elements[i];
      final d = elementWrittenDuration(e);
      if (!d.isPositive) throw NotationException('Elements must have a positive duration', measureIndex);
      if (t >= length) {
        throw NotationException('Voice ${voice.name} has more content than fits in the bar', measureIndex);
      }
      switch (e) {
        case Tuplet():
          if (t + d > length) {
            throw NotationException('Tuplet crosses the barline', measureIndex);
          }
          spans.add((e, t, [i]));
        case NoteEvent():
          final fits = Fraction.min(d, length - t);
          spans.add(_Span(t, fits, e.notes, e, true, false, [i], tieOut: d > fits));
          if (d > fits) carryOut = _Carry(e.notes, d - fits, e, false, [i]);
        case Rest():
          final fits = Fraction.min(d, length - t);
          spans.add(_Span(t, fits, const [], null, e.visible, false, [i]));
          if (d > fits) carryOut = _Carry(const [], d - fits, null, true, [i]);
      }
      t = t + d;
    }
    if (t < length) spans.add(_Span(t, length - t, const [], null, true, false, const []));

    final merged = _mergeRests(spans);
    final onlyRest = merged.length == 1 && merged.first is _Span && (merged.first as _Span).isRest;
    if (onlyRest) {
      final s = merged.first as _Span;
      if (s.visible) {
        items.add(
          NItem(
            voice: voice,
            measureIndex: measureIndex,
            start: Fraction.zero,
            duration: length,
            base: Fraction.one,
            dots: 0,
            notes: const [],
            visible: true,
            event: null,
            isFirstFragment: true,
            path: s.path,
            measureRest: true,
          ),
        );
      }
      return items;
    }
    for (final s in merged) {
      if (s is _Span) {
        _emitTopLevel(s);
      } else {
        final (tuplet, start, path) = s as (Tuplet, Fraction, List<int>);
        _emitTuplet(tuplet, start, Fraction.one, null, path);
      }
    }
    return items;
  }

  List<Object> _mergeRests(List<Object> spans) {
    final out = <Object>[];
    for (final s in spans) {
      if (s is _Span && s.isRest && out.isNotEmpty) {
        final prev = out.last;
        if (prev is _Span && prev.isRest && prev.visible == s.visible) {
          out[out.length - 1] = _Span(prev.start, prev.length + s.length, const [], null, s.visible, false, prev.path);
          continue;
        }
      }
      out.add(s);
    }
    return out;
  }

  int _beatIndexAt(Fraction t) {
    for (var i = _beatStarts.length - 1; i >= 0; i--) {
      if (_beatStarts[i] <= t) return i;
    }
    return 0;
  }

  bool _onBeat(Fraction t) => t == length || _beatStarts.contains(t);

  Fraction _beatEnd(int i) => _beatStarts[i] + _beatLengths[i];

  void _emitTopLevel(_Span s) {
    final pieces = s.isRest ? _splitRest(s.start, s.start + s.length) : _splitNote(s.start, s.start + s.length);
    for (var i = 0; i < pieces.length; i++) {
      final (pStart, pLen) = pieces[i];
      final (base, dots) = representable(pLen)!;
      final last = i == pieces.length - 1;
      items.add(
        NItem(
          voice: voice,
          measureIndex: measureIndex,
          start: pStart,
          duration: pLen,
          base: base,
          dots: dots,
          notes: s.notes,
          visible: s.visible,
          event: s.event,
          isFirstFragment: i == 0 && !s.continuation,
          path: s.path,
          tiesForward: !s.isRest && (!last || s.tieOut) ? {for (final n in s.notes) n.instrument} : null,
        ),
      );
    }
  }

  /// Splits a note span following common engraving practice: notes may span whole beats
  /// when representable (but not across the middle of 4/4-like bars unless starting on the
  /// downbeat); otherwise they're split at beat boundaries.
  List<(Fraction, Fraction)> _splitNote(Fraction s, Fraction e) {
    final out = <(Fraction, Fraction)>[];
    var t = s;
    while (t < e) {
      final bi = _beatIndexAt(t);
      final beatEnd = _beatEnd(bi);
      final simpleSpan = !ts.isCompound && e - t <= _beatLengths[bi].scale(2);
      if (t == _beatStarts[bi] && (_onBeat(e) || simpleSpan)) {
        // Starts on a beat and ends on a beat: take the longest representable run of beats.
        var end = e;
        while (end > t) {
          final crossesMiddle = _hasMiddle && t < _middle && end > _middle && !t.isZero;
          if (!crossesMiddle && representable(end - t) != null) break;
          end = _previousBeatBoundary(end, t);
        }
        if (end > t) {
          out.add((t, end - t));
          t = end;
          continue;
        }
      }
      final limit = Fraction.min(e, beatEnd);
      if (t == _beatStarts[bi] && e > beatEnd && representable(beatEnd - t) != null) {
        out.add((t, beatEnd - t));
        t = beatEnd;
        continue;
      }
      // Within one beat: greedy largest value.
      final v = largestRepresentable(limit - t);
      out.add((t, v));
      t = t + v;
    }
    return out;
  }

  Fraction _previousBeatBoundary(Fraction end, Fraction floor) {
    for (var i = _beatStarts.length - 1; i >= 0; i--) {
      if (_beatStarts[i] < end && _beatStarts[i] > floor) return _beatStarts[i];
    }
    return floor;
  }

  /// Splits rests at beat boundaries; within a beat uses aligned binary values.
  List<(Fraction, Fraction)> _splitRest(Fraction s, Fraction e) {
    final out = <(Fraction, Fraction)>[];
    var t = s;
    while (t < e) {
      final bi = _beatIndexAt(t);
      final beatStart = _beatStarts[bi];
      final beatEnd = _beatEnd(bi);
      if (t == beatStart && e >= beatEnd) {
        // Whole beats: merge consecutive full beats when aligned and representable.
        var end = beatEnd;
        var j = bi + 1;
        while (j < _beatStarts.length && _beatEnd(j) <= e) {
          final candidate = _beatEnd(j);
          final len = candidate - t;
          final aligned = ts.isCompound || t.mod(len).isZero;
          final crossesMiddle = _hasMiddle && t < _middle && candidate > _middle;
          if (representable(len) != null && aligned && !crossesMiddle) end = candidate;
          j++;
        }
        if (representable(end - t) == null) {
          // e.g. a compound beat in an odd grouping; fall back to the aligned split.
          end = t + largestAlignedPow2(t - beatStart, beatEnd - t);
        }
        out.add((t, end - t));
        t = end;
        continue;
      }
      final limit = Fraction.min(e, beatEnd);
      // In compound beats a rest that completes the beat is one value (8th + quarter rest).
      final rest = representable(limit - t);
      if (ts.isCompound && limit == beatEnd && rest != null && rest.$2 == 0) {
        out.add((t, limit - t));
        t = limit;
        continue;
      }
      // In simple beats a rest from the beat or its middle may take one dot (a dotted 8th
      // rest before the last 16th); one starting anywhere else shows the subdivision.
      final beatLength = beatEnd - beatStart;
      final fromBeatOrMiddle = t == beatStart || t == beatStart + beatLength / Fraction(2);
      if (beatLength.isPowerOfTwo && fromBeatOrMiddle && rest != null && rest.$2 == 1) {
        out.add((t, limit - t));
        t = limit;
        continue;
      }
      final p = largestAlignedPow2(t - beatStart, limit - t);
      out.add((t, p));
      t = t + p;
    }
    return out;
  }

  /// Emits a tuplet whose children are in written time. [ratio] converts the enclosing
  /// written time to real time.
  void _emitTuplet(Tuplet tuplet, Fraction realStart, Fraction ratio, TupletSpan? parent, List<int> path) {
    final innerRatio = ratio * tuplet.ratio;
    final realEnd = realStart + tuplet.duration * ratio;
    final span = TupletSpan(tuplet, parent, realStart, realEnd);
    if (parent == null) {
      tuplets.add(span);
    } else {
      parent.children.add(span);
    }
    var w = Fraction.zero; // written offset within the tuplet
    final total = tuplet.writtenDuration;
    // Group children: merge consecutive rests.
    final entries = <(VoiceElement, Fraction, Fraction, int)>[]; // element, writtenStart, writtenLen, index
    for (var i = 0; i < tuplet.children.length; i++) {
      final c = tuplet.children[i];
      final d = elementWrittenDuration(c);
      if (!d.isPositive) throw NotationException('Elements must have a positive duration', measureIndex);
      if (entries.isNotEmpty && c is Rest) {
        final prev = entries.last;
        if (prev.$1 is Rest && (prev.$1 as Rest).visible == c.visible) {
          entries[entries.length - 1] = (Rest(prev.$3 + d, visible: c.visible), prev.$2, prev.$3 + d, prev.$4);
          w = w + d;
          continue;
        }
      }
      entries.add((c, w, d, i));
      w = w + d;
    }
    if (w > total) throw NotationException('Tuplet content overflows', measureIndex);
    for (final (c, ws, wl, i) in entries) {
      final childPath = [...path, i];
      final childReal = realStart + ws * innerRatio;
      switch (c) {
        case Tuplet():
          _emitTuplet(c, childReal, innerRatio, span, childPath);
        case NoteEvent() || Rest():
          final isRest = c is Rest;
          final pieces = <(Fraction, Fraction)>[];
          var t = ws;
          final e = ws + wl;
          while (t < e) {
            final v = isRest ? largestAlignedPow2(t, e - t) : largestRepresentable(e - t);
            pieces.add((t, v));
            t = t + v;
          }
          for (var k = 0; k < pieces.length; k++) {
            final (pw, pl) = pieces[k];
            final (base, dots) = representable(pl)!;
            final event = c is NoteEvent ? c : null;
            final notes = event?.notes ?? const <Note>[];
            final item = NItem(
              voice: voice,
              measureIndex: measureIndex,
              start: realStart + pw * innerRatio,
              duration: pl * innerRatio,
              base: base,
              dots: dots,
              notes: notes,
              visible: c is Rest ? c.visible : true,
              event: event,
              isFirstFragment: k == 0,
              path: childPath,
              tuplet: span,
              tiesForward: notes.isNotEmpty && k < pieces.length - 1 ? {for (final n in notes) n.instrument} : null,
            );
            span.items.add(item);
            items.add(item);
          }
      }
    }
  }
}
