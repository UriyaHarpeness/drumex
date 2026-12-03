import '../model/elements.dart';
import '../model/fraction.dart';
import 'normalize.dart';

class BeamGroup {
  /// Beamed members in time order. May contain rests when beaming over rests.
  final List<NItem> items;

  BeamGroup(this.items);

  List<NItem> get notes => [
    for (final i in items)
      if (!i.isRest) i,
  ];
}

class BeamOptions {
  final bool beamOverRests;

  /// In 4/4-like bars, beam eighth notes in half-bar groups (four eighths) instead of per beat.
  final bool eighthsByHalfBar;

  const BeamOptions({this.beamOverRests = false, this.eighthsByHalfBar = false});
}

/// Groups the items of one voice of one measure into beams.
List<BeamGroup> computeBeams(
  NormalizedMeasure m,
  List<NItem> items,
  List<Fraction>? groupOverride,
  BeamOptions options,
) {
  final boundaries = _groupStarts(m, items, groupOverride, options);

  Object regionOf(NItem it) {
    final t = it.tuplet;
    if (t != null) return t.root;
    var region = 0;
    for (var i = 0; i < boundaries.length; i++) {
      if (boundaries[i] <= it.start) region = i;
    }
    return region;
  }

  bool beamable(NItem it) =>
      !it.isRest && it.visible && it.base <= Fraction(1, 8) && it.event?.beam != BeamControl.none;

  final groups = <BeamGroup>[];
  var current = <NItem>[];
  Object? currentRegion;

  void close() {
    while (current.isNotEmpty && current.last.isRest) {
      current.removeLast();
    }
    if (current.where((i) => !i.isRest).length >= 2) groups.add(BeamGroup(current));
    current = <NItem>[];
    currentRegion = null;
  }

  for (var i = 0; i < items.length; i++) {
    final it = items[i];
    if (it.isRest) {
      final keep =
          options.beamOverRests &&
          current.isNotEmpty &&
          it.visible &&
          it.base <= Fraction(1, 8) &&
          regionOf(it) == currentRegion &&
          i + 1 < items.length &&
          beamable(items[i + 1]) &&
          regionOf(items[i + 1]) == currentRegion;
      if (keep) {
        current.add(it);
      } else {
        close();
      }
      continue;
    }
    if (!beamable(it)) {
      close();
      continue;
    }
    final region = regionOf(it);
    final control = it.isFirstFragment ? it.event?.beam : BeamControl.auto;
    if (current.isNotEmpty) {
      final join = control == BeamControl.join;
      if (control == BeamControl.breakBefore || (!join && region != currentRegion)) close();
    }
    current.add(it);
    currentRegion = region;
  }
  close();
  return groups;
}

List<Fraction> _groupStarts(NormalizedMeasure m, List<NItem> items, List<Fraction>? override, BeamOptions options) {
  if (override != null) {
    final starts = <Fraction>[];
    var t = Fraction.zero;
    for (final g in override) {
      starts.add(t);
      t = t + g;
    }
    return starts;
  }
  final ts = m.timeSignature;
  final starts = ts.beatStarts;
  if (options.eighthsByHalfBar && !ts.isCompound && ts.beatValue == 4 && ts.beats == 4) {
    final half = m.length / Fraction(2);
    bool onlyEighths(Fraction a, Fraction b) => items
        .where((i) => i.start >= a && i.start < b && i.tuplet == null)
        .every((i) => i.base >= Fraction(1, 8) && i.start.mod(Fraction(1, 8)).isZero);
    final result = <Fraction>[];
    for (final (a, b) in [(Fraction.zero, half), (half, m.length)]) {
      if (onlyEighths(a, b)) {
        result.add(a);
      } else {
        result.addAll(starts.where((s) => s >= a && s < b));
      }
    }
    return result;
  }
  return starts;
}
