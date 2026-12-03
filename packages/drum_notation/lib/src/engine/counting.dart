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

/// The counting grid (subdivisions per beat) for each beat of a bar, for
/// [CountDensity.thinned]. Uses the grid shared by all onsets when it has labels, else the
/// hands' grid, else the feet's, else the plain grid of the beat (2, or 3 for compound beats).
List<int> countGrids(TimeSignature ts, List<Fraction> handOnsets, List<Fraction> footOnsets, CountLabels labels) {
  final starts = ts.beatStarts;
  final lengths = ts.beatLengths;
  return [
    for (var b = 0; b < starts.length; b++)
      () {
        final compound = _isCompound(ts, lengths[b]);
        final table = compound ? labels.compound : labels.simple;
        int gridOf(Iterable<Fraction> onsets) {
          var n = 1;
          for (final t in onsets) {
            if (t < starts[b] || t >= starts[b] + lengths[b]) continue;
            final d = ((t - starts[b]) / lengths[b]).denominator;
            n = n * d ~/ _gcd(n, d);
          }
          return n;
        }

        bool usable(int n) => n == 1 || table.containsKey(n);
        final all = gridOf([...handOnsets, ...footOnsets]);
        final hands = gridOf(handOnsets);
        // The shared grid only when one voice's grid contains the other's (16ths over 8ths);
        // triplets over 8ths are counted in the hands' triplets, not in sextuplets.
        if (usable(all) && (all == hands || all == gridOf(footOnsets))) return all;
        if (usable(hands)) return hands;
        final feetPlay = footOnsets.any((t) => t >= starts[b] && t < starts[b] + lengths[b]);
        final feet = gridOf(footOnsets);
        if (feetPlay && usable(feet)) return feet;
        return compound ? 3 : 2;
      }(),
  ];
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
