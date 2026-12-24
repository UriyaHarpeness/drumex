import 'package:drumex/library/tab.dart';
import 'package:drumex/library/variation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('doc examples', () async {
    final base = parseTab('hh | xxxxxxxx |\nsn | ..x...x. |\nbd | x...x.x. |\n');
    for (final v in [
      'add bd on every sn',
      'accent every other hh',
      'add crash on sn in bar 1',
      'add sn 1/16 after every bd',
      'add hf an 8th before 3',
      'shift bd by half',
      'shift bd by 1/2',
      'shift bd by quarter-note',
      'shift bd by dotted 8th',
      'fill 16th-notes with ghost sn',
      'fill 64ths with ghost sn',
      'accent every dotted 8th',
      'accent the and of 2',
      'crescendo from p to f in bar 2',
      'dynamic ff on 1 in bar 4',
      'dynamic sfz',
      'add buzz snare on 2 and 4',
      'add accented flam sn on 4',
      'add rimshot sn on 3',
      'fill 16ths with ghost buzz sn',
      'add bell on 1',
      'add bd on 1, 3 and 4 of every 5/16',
      'add bd on every 5/16 at 1/16, 3/16 and 4/16',
      'add splash on last 1/16 in bar 2',
      'add sn on last triplet of every beat',
      'add sn on 1 and last 1/16 of beat 2',
      'accent hh in every 4th bar',
      'accent hh in every other bar',
      'accent hh in every 2 bars',
    ]) {
      expect(() => applyVariation(base, 'repeat 4\n$v'), returnsNormally, reason: v);
    }
  });
}
