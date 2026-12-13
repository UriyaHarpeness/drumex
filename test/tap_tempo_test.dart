import 'package:drumex/tap_tempo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tap tempo averages the last gaps and starts over after a pause', () {
    var now = Duration.zero;
    final tap = TapTempo(now: () => now);
    double? at(int ms) {
      now = Duration(milliseconds: ms);
      return tap.tap();
    }

    expect(at(0), isNull);
    expect(at(500), closeTo(120, 1e-9));
    expect(at(1000), closeTo(120, 1e-9));
    expect(at(1600), closeTo(60 / 0.5333333, 0.01));

    expect(at(5000), isNull, reason: 'a long pause starts over');
    expect(at(5600), closeTo(100, 1e-9));

    for (var i = 1; i <= 6; i++) {
      at(5600 + i * 400);
    }
    expect(at(5600 + 7 * 400), closeTo(150, 1e-9), reason: 'only the last gaps count');
  });
}
