import 'dart:math' as math;

import '../model/fraction.dart';
import '../model/time_signature.dart';

/// Labels for subdivisions of a beat, keyed by the number of equal subdivisions. Index 0
/// (the beat itself) is replaced by the beat number.
class CountLabels {
  final Map<int, List<String>> simple;
  final Map<int, List<String>> compound;

  const CountLabels({this.simple = defaultSimple, this.compound = defaultCompound});

  static const defaultSimple = {
    2: ['', '&'],
    3: ['', 'trip', 'let'],
    4: ['', 'e', '&', 'a'],
    5: ['', 'e', '&', 'a', 'da'],
    6: ['', 'la', 'li', '&', 'la', 'li'],
    7: ['', 'ka', 'di', 'mi', 'ta', 'ki', 'ta'],
    8: ['', '', 'e', '', '&', '', 'a', ''],
  };

  static const defaultCompound = {
    3: ['', '&', 'a'],
    6: ['', 'ta', '&', 'ta', 'a', 'ta'],
    2: ['', 'ta'],
    4: ['', 'e', '&', 'a'],
  };
}

/// How many count labels are written.
enum CountDensity {
  /// A label for every onset, each on its own subdivision.
  all,

  /// One counting grid per beat; onsets off that grid and labels that would collide are left
  /// out, so dense polyrhythms read like they are counted aloud.
  thinned,

  /// Beat numbers only.
  beats,
}

int _gcd(int a, int b) => b == 0 ? a : _gcd(b, a % b);

int _lcm(int a, int b) => a * b ~/ _gcd(a, b);

/// The counting grid (subdivisions per beat) for each beat of a bar, for
/// [CountDensity.thinned]. Uses the grid shared by all onsets when it has labels, else the
/// hands' grid, else the feet's, else the plain grid of the beat (2, or 3 for compound beats).
List<int> countGrids(TimeSignature ts, List<Fraction> handOnsets, List<Fraction> footOnsets, CountLabels labels) {
  final starts = ts.beatStarts;
  final lengths = ts.beatLengths;

  /// The grid each beat needs for [onsets] (0 for a beat without any).
  List<int> gridsOf(List<Fraction> onsets) {
    final grids = List.filled(starts.length, 0);
    for (final t in onsets) {
      final beat = starts.lastIndexWhere((s) => s <= t);
      if (beat < 0) continue;
      final position = (t - starts[beat]) / lengths[beat];
      if (position < Fraction.one) grids[beat] = _lcm(math.max(grids[beat], 1), position.denominator);
    }
    return grids;
  }

  final handGrids = gridsOf(handOnsets);
  final footGrids = gridsOf(footOnsets);

  int gridOf(int beat) {
    final compound = _isCompound(ts, lengths[beat]);
    final table = compound ? labels.compound : labels.simple;
    bool usable(int n) => n == 1 || table.containsKey(n);
    final hands = math.max(handGrids[beat], 1);
    final feet = math.max(footGrids[beat], 1);
    final all = _lcm(hands, feet);
    // The shared grid only when one voice's grid contains the other's (16ths over 8ths);
    // triplets over 8ths are counted in the hands' triplets, not in sextuplets.
    if (usable(all) && (all == hands || all == feet)) return all;
    if (usable(hands)) return hands;
    if (footGrids[beat] > 0 && usable(feet)) return feet;
    return compound ? 3 : 2;
  }

  return [for (var beat = 0; beat < starts.length; beat++) gridOf(beat)];
}

bool _isCompound(TimeSignature ts, Fraction beatLength) => beatLength == Fraction(3, ts.beatValue) && ts.beatValue >= 8;

/// The label for an onset at [localTime] counted on [grid] subdivisions of its beat, or ''
/// when it isn't on the grid.
String countOnGrid(TimeSignature ts, Fraction localTime, int grid, CountLabels labels) {
  final starts = ts.beatStarts;
  final lengths = ts.beatLengths;
  var beat = 0;
  for (var i = 0; i < starts.length; i++) {
    if (starts[i] <= localTime) beat = i;
  }
  final slot = (localTime - starts[beat]) / lengths[beat] * Fraction(grid, 1);
  if (slot.denominator != 1) return '';
  final k = slot.numerator;
  if (k == 0) return '${beat + 1}';
  final table = (_isCompound(ts, lengths[beat]) ? labels.compound : labels.simple)[grid];
  if (table == null || k >= table.length) return '';
  return table[k];
}

/// The count label for an onset at [localTime] in a bar of [ts].
String countFor(TimeSignature ts, Fraction localTime, CountLabels labels) {
  final starts = ts.beatStarts;
  final lengths = ts.beatLengths;
  var beat = 0;
  for (var i = 0; i < starts.length; i++) {
    if (starts[i] <= localTime) beat = i;
  }
  final offset = localTime - starts[beat];
  if (offset.isZero) return '${beat + 1}';
  final ratio = offset / lengths[beat];
  final n = ratio.denominator;
  final k = ratio.numerator;
  final compound = lengths[beat] == Fraction(3, ts.beatValue) && ts.beatValue >= 8;
  final table = (compound ? labels.compound : labels.simple)[n];
  if (table == null || k >= table.length) return '';
  return table[k];
}
