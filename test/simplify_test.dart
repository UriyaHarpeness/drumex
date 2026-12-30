import 'package:drumex/library/library.dart';
import 'package:drumex/library/simplify.dart';
import 'package:drumex/library/version.dart';
import 'package:flutter_test/flutter_test.dart';

final _exercise = Library.parse(const {
  'beats.yaml': '''
collection: Beats
exercises:
  - id: a
    tab: |
      sn | x.xx.xx.x.x.x.xx | x.x.x.x.xx.x.x.x |
      bd | x...x...x...x... | x...x...x...x... |
''',
}, showcase: false).exercise('beats/a')!;

void main() {
  test('lines that take turns are written in one, with the same notes', () {
    for (final (text, line, count, simpler) in [
      (
        'repeat 3\nadd hh on 1 of every 3/32\nadd open hh on 2 of every 3/32\nadd hf on 3 of every 3/32',
        2,
        3,
        'add hh, open hh, hf in turn on every 1/32',
      ),
      (
        'add hh on 1, 2 and 4 of every 4/16\n  add ghost t1 on 3rd of every 4/16',
        1,
        2,
        'add hh, hh, ghost t1, hh in turn on every 1/16',
      ),
      ('ghost sn on 2 of every 2 sn\naccent sn on 1 of every 2 sn\nswing', 1, 2, 'accent, ghost sn in turn'),
    ]) {
      expect(simplify(text), (line: line, count: count, text: simpler), reason: text);
      final lines = text.split('\n')..replaceRange(line - 1, line - 1 + count, [simpler]);
      String? music(String custom) => ExerciseVersion(_exercise, custom: custom).music;
      expect(music(text), isNotNull, reason: text);
      expect(music(lines.join('\n')), music(text), reason: text);
    }
  });

  test('other lines are left alone', () {
    for (final text in [
      'add hh on 1 of every 3/32\nadd hf on 3 of every 3/32', // a slot is empty
      'add hh on 1 of every 2/16\nadd hf on 2 of every 2/32', // different groups
      'add hh on 1 of every 2/16\nadd hf on 1 and 2 of every 2/16', // both on one slot
      'add hh on 1 of every 2/16\nswing\nadd hf on 2 of every 2/16', // something in between
      'add hh on 1 and 2 of every 2/16', // already one line
      'accent sn on 1 of every 2 sn\nghost sn on 2 of every 2 notes', // counting other notes
      'add hh on 1 of every 2/16 in bar 1\nadd hf on 2 of every 2/16 in bar 1',
      'add hh, hf in turn on every 1/16',
      '',
    ]) {
      expect(simplify(text), isNull, reason: text);
    }
  });
}
