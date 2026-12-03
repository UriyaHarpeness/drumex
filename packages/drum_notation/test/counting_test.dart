import 'package:drum_notation/drum_notation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const ts = TimeSignature(4, 4);
  const labels = CountLabels();
  List<Fraction> at(List<(int, int)> fs) => [for (final (n, d) in fs) Fraction(n, d)];

  test('16ths over 8ths share the 16th grid', () {
    final hands = at([for (var i = 0; i < 16; i++) (i, 16)]);
    final feet = at([(0, 1), (1, 8)]);
    expect(countGrids(ts, hands, feet, labels).first, 4);
  });

  test('triplets over 8ths count the hands, not sextuplets', () {
    final hands = at([(0, 1), (1, 12), (1, 6)]);
    final feet = at([(0, 1), (1, 8)]);
    final grids = countGrids(ts, hands, feet, labels);
    expect(grids.first, 3);
    expect(countOnGrid(ts, Fraction(1, 12), 3, labels), 'trip');
    expect(countOnGrid(ts, Fraction(1, 8), 3, labels), '');
  });

  test('unlabelled grids fall back to the feet, then to 8ths', () {
    final hands = at([(0, 1), (1, 60)]);
    expect(countGrids(ts, hands, at([(0, 1), (1, 8)]), labels).first, 2);
    expect(countGrids(ts, hands, const [], labels).first, 2);
    expect(countGrids(const TimeSignature(6, 8), hands, const [], labels).first, 3);
  });
}
