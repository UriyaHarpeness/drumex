import 'dart:io';
import 'dart:math';

import 'package:drum_notation/drum_notation.dart';
import 'package:drumex/library/completion.dart';
import 'package:drumex/library/library.dart';
import 'package:drumex/library/pattern.dart';
import 'package:drumex/library/tab.dart';
import 'package:drumex/library/variation.dart';
import 'package:drumex/ui/variation_highlight.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Random changes, tabs and library files, right and wrong. The same ones on every run; to look
/// further: `SEED=7 RUNS=20000 flutter test test/random_test.dart`.
final _runs = int.parse(Platform.environment['RUNS'] ?? '600');
final _random = Random(int.parse(Platform.environment['SEED'] ?? '1'));

final _files = {
  for (final f in Directory('assets/library').listSync().whereType<File>())
    f.uri.pathSegments.last: f.readAsStringSync(),
};
final _library = Library.parse(_files);
final _exercises = [for (final c in _library.collections) ...c.exercises];

/// Every line of the reference and of the library's variations.
final _lines = {
  for (final h in variationReference) ...h.example.split('\n'),
  for (final e in _exercises)
    for (final v in e.variations) ...v.source.trim().split('\n'),
}.toList();

final _words = {
  for (final l in _lines) ...l.split(RegExp(r'\s+')),
  ...const ['0', '-1', '99', '12345', '99999999999999999999', '1/0', '1/3', '1/128', '1/9999', '7/16', ',', '#', '('],
}.toList();

T _pick<T>(List<T> list) => list[_random.nextInt(list.length)];

/// [line] with some words replaced, added, dropped or swapped.
String _broken(String line) {
  final words = line.split(' ');
  for (var n = _random.nextInt(3); n >= 0; n--) {
    final i = _random.nextInt(words.length), j = _random.nextInt(words.length);
    switch (_random.nextInt(4)) {
      case 0:
        words[i] = _pick(_words);
      case 1:
        words.insert(i, _pick(_words));
      case 2 when words.length > 1:
        words.removeAt(i);
      default:
        final word = words[i];
        words[i] = words[j];
        words[j] = word;
    }
  }
  return words.join(' ');
}

/// Runs [body]; a failure says what [input] it was about.
void _about(String input, void Function() body) {
  try {
    body();
  } catch (e, stack) {
    Error.throwWithStackTrace('$e\n\nwith:\n$input', stack);
  }
}

/// Whether what is written is what is played, and can be drawn.
void _checkMusic(Pattern pattern) {
  final fitted = pattern.fitted();
  final score = pattern.toScore();
  final plan = PracticePlan(score, const PracticeSettings(playNotes: true, click: false));
  expect(fitted.hits.where((h) => h.time < Fraction.zero || h.time >= fitted.length), isEmpty);
  expect({for (final h in fitted.hits) (h.time, h.instrument)}, hasLength(fitted.hits.length));

  // Grace notes and buzzes are played as more than one note.
  if (fitted.hits.every((h) => h.grace == null && !h.buzz)) {
    int compare((String, double) a, (String, double) b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2);
    final written = [for (final h in fitted.hits) (h.instrument, plan.timeline.secondsAt(h.time.toDouble()))]
      ..sort(compare);
    final played = [for (final n in plan.notesBetween(-1, double.maxFinite)) (n.instrument, n.time)]..sort(compare);
    expect(played, hasLength(written.length));
    for (final (i, (instrument, time)) in written.indexed) {
      expect(played[i].$1, instrument);
      expect(played[i].$2, closeTo(time, 1e-6));
    }
  }

  expect(describeScore(score), isNotEmpty);
  final layout = NotationLayouter(score, const NotationStyle()).layout(width: _pick([360, 900]));
  expect(layout.commands.where((c) => !c.bounds.isFinite), isEmpty);
}

void main() {
  for (final (name, change, atLeast) in [
    ('changes are played as they are written', (String line) => line, 0.4),
    ('broken changes are explained, or work', _broken, 0.01),
  ]) {
    test(name, () {
      var worked = 0;
      for (var run = 0; run < _runs; run++) {
        final exercise = _pick(_exercises);
        final item = exercise.hasItems ? _random.nextInt(exercise.items.length) : null;
        final text = [for (var n = _random.nextInt(3); n >= 0; n--) change(_pick(_lines))].join('\n');
        _about('$text\non ${exercise.fullId}, item $item', () {
          final List<Pattern> made;
          try {
            made = exercise.patterns(custom: text, item: item);
          } on LibraryIssue {
            return;
          }
          worked++;
          _checkMusic(made.single);
        });
      }
      expect(worked, greaterThan(_runs * atLeast));
    });
  }

  test('any text can be colored and completed, and stays as it is', () {
    const scheme = ColorScheme.light();
    for (var run = 0; run < _runs; run++) {
      final text = [for (var n = _random.nextInt(2); n >= 0; n--) _broken(_pick(_lines))].join('\n');
      _about(text, () {
        final problem = (line: 1, message: '', column: 1 + _random.nextInt(8), length: 1 + _random.nextInt(30));
        expect(highlightVariation(text, scheme, lingo: _library.lingo).toPlainText(), text);
        expect(highlightVariation(text, scheme, problem: problem).toPlainText(), text);
        final line = text.split('\n').last;
        final typed = line.substring(0, _random.nextInt(line.length + 1));
        for (final c in completionsFor(typed, lingo: _library.lingo)) {
          expect(c.start, inInclusiveRange(0, typed.length));
        }
      });
    }
  });

  test('broken tabs are explained, or work', () {
    final row = RegExp(r'^\s*\w+ \| .*$', multiLine: true);
    final rows = [for (final text in _files.values) ...row.allMatches(text).map((m) => m[0]!.trim())];
    final characters = 'xXog.-|: 3452fFdzrcbkehRL+()[],/9'.split('');
    var worked = 0;
    for (var run = 0; run < _runs; run++) {
      var tab = [for (var n = _random.nextInt(3); n >= 0; n--) _pick(rows)].join('\n');
      for (var n = _random.nextInt(4); n > 0; n--) {
        final i = _random.nextInt(tab.length);
        tab = tab.replaceRange(i, i + _random.nextInt(2), _pick(characters));
      }
      _about(tab, () {
        final Pattern pattern;
        try {
          pattern = parseTab(tab);
        } on SourceError {
          return;
        }
        worked++;
        _checkMusic(pattern);
      });
    }
    expect(worked, greaterThan(_runs * 0.1));
  });

  test('a broken library file never stops the library from loading', () {
    const values = ['', ' 3', ' 0', ' -1', ' 1.5', ' true', ' x', ' [1, 2]', ' {a: b}', ' 2027-13-45', ' 37 x99999999'];
    for (var run = 0; run < _runs ~/ 10; run++) {
      final name = _pick(_files.keys.toList());
      final lines = _files[name]!.split('\n');
      for (var n = _random.nextInt(3); n >= 0; n--) {
        final i = _random.nextInt(lines.length);
        switch (_random.nextInt(5)) {
          case 0:
            lines.removeAt(i);
          case 1:
            lines[i] = '  ${lines[i]}';
          case 2:
            lines[i] = lines[i].trimLeft();
          case 3:
            lines.insert(i, _pick(lines));
          default:
            lines[i] = lines[i].replaceFirst(RegExp(':.*'), ':${_pick(values)}');
        }
      }
      final text = lines.join('\n');
      _about('$name:\n$text', () {
        final library = Library.parse({..._files, name: text});
        expect(library.collections, isNotEmpty);
        if (run % 10 == 0) library.validate();
      });
    }
  });

  // What the tests above found.
  group('is explained:', () {
    final rock = parseTab('sn | xxxx |');
    for (final (text, message) in [
      (',', 'expected a change'),
      ('add sn on 1/0', '"1/0" is not a duration'),
      ('add sn on every 1/9999', '"1/9999" is not a duration'),
      ('repeat 99999999999999999999', 'too large a number'),
      ('repeat 32\nrepeat 32', 'the most is 1000'),
    ]) {
      test(text.replaceAll('\n', ', '), () {
        expect(
          () => applyVariation(rock, text),
          throwsA(isA<SourceError>().having((e) => e.message, 'message', contains(message))),
        );
      });
    }

    for (final (field, line) in [('tempo: fast', 5), ('level: [1]', 5)]) {
      test(field, () {
        final library = Library.parse({
          'a.yaml':
              'collection: A\nexercises:\n  - id: bad\n    tab: sn | x |\n    $field\n  - id: good\n    tab: sn | x |\n',
        }, showcase: false);
        expect(library.issues.single.toString(), contains('${field.split(':').first} must be a number'));
        expect(library.issues.single.line, line);
        expect(library.exercises.single.id, 'good');
      });
    }
  });
}
