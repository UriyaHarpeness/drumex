import 'dart:io';

import 'package:drum_notation/drum_notation.dart';
import 'package:drumex/library/completion.dart';
import 'package:drumex/library/library.dart';
import 'package:drumex/library/tab.dart';
import 'package:drumex/library/variation.dart';
import 'package:flutter_test/flutter_test.dart';

final _rock = parseTab('hh | xxxxxxxx |\nsn | ..x...x. |\nbd | x...x.x. |');

List<IdleChange> _idle(String source) {
  final out = <IdleChange>[];
  applyVariation(_rock, source, null, out.add);
  return out;
}

void main() {
  group('lines that change nothing', () {
    test('say why', () {
      for (final (source, reason) in [
        ('add hh on 4& with splash', 'only where spl already plays'),
        ('replace hh with splash on 4& with splash', 'only where spl already plays'),
        ('replace ride with crash', 'there is no rd here'),
        ('add cr on every ride', 'there is no rd here'),
        ('add sn on 2 and 4', 'already there'),
        ('accent hh in bar 3', 'only 1 bar'),
        ('accent sn on 1', 'no notes are played there'),
        ('remove ghost notes', 'no notes are of that kind'),
        ('plain sn', 'already like that'),
        ('straight', 'already like that'),
        ('fill 8ths with hh', 'already there'),
      ]) {
        final idle = _idle(source);
        expect(idle, hasLength(1), reason: source);
        expect(idle.single.reason, contains(reason), reason: source);
      }
    });

    test('lines that do something are not reported', () {
      expect(_idle('replace hh with ride\nadd hh on 4& with sn\naccent sn'), hasLength(1));
      expect(_idle('replace hh with ride\nadd hf on 2 and 4\ntime 6/8\nflam sn'), isEmpty);
    });

    test('the line is the one in the text', () {
      expect(_idle('# note\naccent sn\naccent sn').single.line, 3);
    });

    test('on a page, only when no item changes', () {
      final lib = Library.parse({
        'p.yaml': 'collection: P\nexercises:\n  - id: a\n    items:\n      - bd | x... |\n      - cr | x... |\n',
      }, showcase: false);
      final e = lib.exercise('p/a')!;
      expect(e.checkCustom('accent bd').idle, isEmpty);
      expect(e.checkCustom('accent bd', item: 1).idle, hasLength(1));
      expect(e.checkCustom('accent ride').idle, hasLength(1));
      expect(e.checkCustom('accnt ride').error!.message, contains('did you mean'));
    });
  });

  test('double asks whether "every" is the distance or the notes', () {
    for (final (line, length) in [('double sn every 1/32', '1/32'), ('double ghost sn every 16th', '16th')]) {
      expect(
        () => Variation.parse(line),
        throwsA(isA<SourceError>().having((e) => e.message, 'message', contains('"by $length"'))),
        reason: line,
      );
    }
    for (final line in ['double sn on every 1/8', 'double sn by 1/32 on every 8th', 'double sn in every 2nd bar']) {
      expect(() => Variation.parse(line), returnsNormally, reason: line);
    }
  });

  test('note-group slots pick specific hits, with numbers or ordinals', () {
    final p = applyVariation(_rock, 'add lh on 1 of every 3/32');
    List<bool> lhAccents(String change) => [
      for (final h in applyVariation(p, change).hits.where((h) => h.instrument == Drums.leftHand))
        h.articulations.contains(Articulation.accent),
    ];
    final first = lhAccents('accent lh on 1 of every 2 lh');
    final second = lhAccents('accent lh on 2 of every 2 lh');
    expect(first.length, greaterThan(4));
    for (var i = 0; i < first.length; i++) {
      expect(first[i], i.isEven);
      expect(second[i], i.isOdd);
    }
    expect(lhAccents('accent lh on the second of every 2 lh'), second);
    expect(lhAccents('accent lh on 2nd hit of every 2 lh'), second);
    expect(lhAccents('accent lh on 1st and 3rd of every 4 lh').take(4), [true, false, true, false]);
    expect(
      applyVariation(
        p,
        'ghost lh on first of every 2 lh',
      ).hits.where((h) => h.instrument == Drums.leftHand).take(4).map((h) => h.modifiers.contains(NoteModifier.ghost)),
      [true, false, true, false],
    );
    expect(() => Variation.parse('accent on 2 of every 3 notes'), returnsNormally);
    expect(() => Variation.parse('accent lh on 3 of every 2 lh'), throwsA(isA<SourceError>()));
  });

  group('completions', () {
    List<String> after(String line, {Set<String> playing = const {}}) => [
      for (final c in completionsFor(line, playing: playing, parts: ['ostinato'])) c.text,
    ];

    test('follow the grammar', () {
      expect(after(''), containsAll(['replace', 'add']));
      expect(after('rep'), ['replace', 'repeat']);
      expect(after('replace '), contains('hh'));
      expect(after('replace hh '), ['with']);
      expect(after('replace hh with ri'), contains('ride'));
      expect(after('add spl on '), containsAll(['beats', 'last 1/16']));
      expect(after('add spl on last '), contains('triplet'));
      expect(after('add spl on 4let in '), contains('last bar'));
      expect(after('add spl on 4let in last '), ['bar']);
      expect(after('accent ghost '), contains('sn'));
      expect(after('layer '), ['ostinato']);
      expect(after('add sn # '), isEmpty);
      expect(after('time 6/8 '), isEmpty);
    });

    test('instruments already playing come first', () {
      expect(after('accent ', playing: {Drums.bass}).first, 'bd');
    });

    test('replace only the word being typed', () {
      expect(after('accent, '), contains('ghost'));
      expect(after('accent, ghost sn '), contains('in turn'));
      expect(after('add hh, ', playing: {'hihat'}), contains('hh'));
      expect(after('add hh, hf in '), contains('turn'));
      final c = completionsFor('replace hh with ri').first;
      expect('replace hh with ri'.replaceRange(c.start, null, c.text), startsWith('replace hh with ri'));
      expect(c.start, 'replace hh with '.length);
    });

    test('finished with a complete ending, they all parse', () {
      for (final prefix in [
        'add hf on ',
        'accent hh on ',
        'accent hh on every ',
        'add hf on last ',
        'accent hh in ',
        'accent ',
        'remove ',
        'double sn by ',
        'shift bd by ',
        'time ',
        'sticking ',
        'accent hh in every ',
        'replace hh with ',
        'accent hh with ',
        'dynamic ',
        'play 16ths as ',
        'crescendo from ',
      ]) {
        for (final c in after(prefix)) {
          final line = '$prefix$c${c == 'every other' ? ' 8th' : ''}${noteKindWords.contains(c) ? ' sn' : ''}';
          expect(() => Variation.parse(line), returnsNormally, reason: line);
        }
      }
    });
  });

  test('variations in the library that change nothing', () {
    final lib = Library.parse({
      for (final f in Directory('assets/library').listSync().whereType<File>())
        if (f.path.endsWith('.yaml')) f.uri.pathSegments.last: f.readAsStringSync(),
    });
    final idle = [
      for (final e in lib.exercises)
        if (e.supportsVariations)
          for (final v in e.variations)
            for (final i in e.checkCustom(v.source).idle) '${e.fullId} "${v.name}" line ${i.line}: ${i.reason}',
    ];
    expect(idle, isEmpty, reason: idle.join('\n'));
  });
}
