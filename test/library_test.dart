import 'dart:io';

import 'package:drum_notation/drum_notation.dart';
import 'package:drumex/library/library.dart';
import 'package:drumex/library/pattern.dart';
import 'package:drumex/library/tab.dart';
import 'package:drumex/library/variation.dart';
import 'package:flutter_test/flutter_test.dart';

const rock = '''
hh | xxxxxxxx |
sn | ..x...x. |
bd | x...x.x. |
''';

List<String> times(Pattern p, String instrument) => [
  for (final h in p.hits)
    if (h.instrument == instrument) h.time.toString(),
];

/// Every element of a voice, flattened to "kind:duration" strings.
List<String> shape(List<VoiceElement> voice) => [
  for (final e in voice)
    switch (e) {
      NoteEvent() => 'n${e.duration}',
      Rest() => 'r${e.duration}',
      Tuplet() => 't${e.actual}:${e.normal}[${shape(e.children).join(' ')}]',
    },
];

void main() {
  group('tab', () {
    test('beats, subdivisions and strokes', () {
      final p = parseTab(rock);
      expect(p.length, Fraction(1));
      expect(times(p, Drums.snare), ['1/4', '3/4']);
      expect(times(p, Drums.bass), ['0', '1/2', '3/4']);
      final s = p.toScore();
      expect(shape(s.measures.single.up).length, 8);
      expect(shape(s.measures.single.down), ['n1/4', 'r1/4', 'n1/4', 'n1/4']);
    });

    test('groups set tuplets, 2: spans beats', () {
      final p = parseTab('''
sn | xxx xxxxx x.x. 2:xxx |
''', time: const TimeSignature(5, 4));
      final up = p.toScore().measures.single.up;
      expect(shape(up), [
        't3:2[n1/8 n1/8 n1/8]',
        't5:4[n1/16 n1/16 n1/16 n1/16 n1/16]',
        'n1/8',
        'n1/8',
        't3:2[n1/4 n1/4 n1/4]',
      ]);
    });

    test('sticking, accents and errors with positions', () {
      final p = parseTab('''
sn | XgxgXgxg |
st | RLRLRLRL |
''');
      expect(p.hits.first.articulations, {Articulation.accent});
      expect(p.hits[1].modifiers, {NoteModifier.ghost});
      expect(p.hits.map((h) => h.sticking).join(), 'RLRLRLRL');
      expect(
        () => parseTab('snr | x... |'),
        throwsA(isA<SourceError>().having((e) => e.message, 'm', contains('did you mean'))),
      );
      expect(
        () => parseTab('sn | x... |\nbd | x... | x... |'),
        throwsA(isA<SourceError>().having((e) => e.line, 'line', 2)),
      );
      expect(
        () => parseTab('sn | x x x |'),
        throwsA(isA<SourceError>().having((e) => e.message, 'm', contains('3 of 4'))),
      );
    });

    test('time directive and blank lines continue the part', () {
      final p = parseTab('''
sn | x... x... x... x... |

time 3/4
sn | x x x |
''');
      expect(p.bars.map((b) => b.time.beats), [4, 3]);
      expect(p.length, Fraction(7, 4));
    });

    test('repeating an instrument starts the next line', () {
      final p = parseTab('''
sn | x.....x.x..x.... | ..x............. |
sn | x............... | ...............x |
st | R............... | ...............L |
''');
      expect(p.bars, hasLength(4));
      expect(times(p, Drums.snare), ['0', '3/8', '1/2', '11/16', '9/8', '2', '63/16']);
      expect(p.hits.last.sticking, 'L');
    });
  });

  group('variations', () {
    final base = parseTab(rock);

    test('replace, add, remove, keep', () {
      final p = applyVariation(base, '''
replace hh with ride
add hf on 2 and 4
remove bd on 3
''');
      expect(times(p, Drums.ride).length, 8);
      expect(times(p, Drums.hihatFoot), ['1/4', '3/4']);
      expect(times(p, Drums.bass), ['0', '3/4']);
      expect(applyVariation(base, 'keep only sn').hits.length, 2);
    });

    test('positions: labels, every nth, bars', () {
      final sn = parseTab('sn | xxxx xxxx xxxx xxxx |');
      for (final where in ['on every 16th', 'on 16ths', 'everywhere']) {
        expect(times(applyVariation(sn, 'add hh $where'), Drums.hihat), hasLength(16), reason: where);
      }
      expect(times(applyVariation(sn, 'add hh on every 8th'), Drums.hihat), hasLength(8));
      expect(times(applyVariation(sn, 'add hh on 8ths'), Drums.hihat), hasLength(8));
      for (final where in ['eighth note', 'eighth']) {
        expect(times(applyVariation(sn, 'add hh on every $where'), Drums.hihat), hasLength(8), reason: where);
      }
      expect(times(applyVariation(sn, 'add hh on every eighth sn'), Drums.hihat), ['0', '1/2']);
      expect(times(applyVariation(sn, 'add hh on every other 8th'), Drums.hihat), ['0', '1/4', '1/2', '3/4']);
      expect(times(applyVariation(sn, 'add hh on every 4th note'), Drums.hihat), ['0', '1/4', '1/2', '3/4']);
      final fine = parseTab('sn | x... x... x... x... |');
      expect(times(applyVariation(fine, 'add hh on every 32nd'), Drums.hihat), hasLength(32));
      expect(times(applyVariation(fine, 'add hh on every 3rd 32th'), Drums.hihat), hasLength(11));
      expect(times(applyVariation(sn, 'add hh on every 3 16ths'), Drums.hihat), hasLength(6));
      expect(times(applyVariation(sn, 'accent sn on every dotted 8th'), Drums.snare), hasLength(16));
      expect(
        [
          for (final h in applyVariation(sn, 'accent sn on every dotted 8th').hits)
            if (h.articulations.isNotEmpty) h.time.toString(),
        ],
        ['0', '3/16', '3/8', '9/16', '3/4', '15/16'],
      );
      expect(times(applyVariation(sn, 'add bd on 1 and the and of 2'), Drums.bass), ['0', '3/8']);
      expect(times(applyVariation(sn, 'add bd on the e of 3'), Drums.bass), ['9/16']);
      final p = applyVariation(base, 'accent hh on &');
      expect(
        [
          for (final h in p.hits)
            if (h.articulations.isNotEmpty) h.time.toString(),
        ],
        ['1/8', '3/8', '5/8', '7/8'],
      );
      final q = applyVariation(base, 'repeat 2\naccent hh every 3rd note');
      expect(
        [
          for (final h in q.hits)
            if (h.articulations.isNotEmpty) h.time.toString(),
        ],
        ['0', '3/8', '3/4', '9/8', '3/2', '15/8'],
      );
      final r = applyVariation(base, 'repeat 2\nadd crash with bd in bar 2');
      expect(times(r, Drums.crash), ['1', '3/2', '7/4']);
    });

    test('fill, double, shift, sticking', () {
      final f = applyVariation(base, 'fill 16ths with ghost sn');
      final ghosts = [
        for (final h in f.hits)
          if (h.modifiers.contains(NoteModifier.ghost)) h,
      ];
      expect(ghosts.length, 8);
      final d = applyVariation(base, 'double sn by 16th');
      expect(times(d, Drums.snare), ['1/4', '5/16', '3/4', '13/16']);
      final s = applyVariation(base, 'shift bd by 8th');
      expect(times(s, Drums.bass), ['1/8', '5/8', '7/8']);
      final st = applyVariation(base, 'sticking paradiddle');
      expect(
        [
          for (final h in st.hits)
            if (h.sticking != null) h.sticking,
        ].join(),
        'RLRRLRLL',
      );
    });

    test('4/4 to 6/8: lines fill, backbeat stays on the beat', () {
      final p = applyVariation(base, 'time 6/8');
      expect(p.bars.single.time, const TimeSignature(6, 8));
      expect(times(p, Drums.hihat).length, 6);
      expect(times(p, Drums.snare), ['3/8']);
      final c = applyVariation(base, 'time 6/8 continuous');
      expect(c.bars.length, 2);
      expect(times(c, Drums.snare), ['3/8', '9/8']);
    });

    test('play 16ths as triplets lines up after three bars', () {
      final cell = parseCell('x..x', Drums.snare, Fraction(1, 16));
      final p = applyVariation(cell, 'play 16ths as triplets').fitted();
      expect(p.barCount, 1);
      expect(p.length, Fraction(1));
      final score = p.toScore();
      expect(shape(score.measures.single.up)[1], startsWith('t3:2'));
    });

    test('errors name the line and suggest', () {
      expect(
        () => Variation.parse('tempo 90\nreplase hh with ride'),
        throwsA(
          isA<SourceError>()
              .having((e) => e.line, 'line', 2)
              .having((e) => e.message, 'message', contains('did you mean "replace"')),
        ),
      );
      expect(() => Variation.parse('add sn'), throwsA(isA<SourceError>()));
      expect(() => applyVariation(base, 'bars 3'), throwsA(isA<SourceError>()));
    });
  });

  group('cells and layering', () {
    test('three over four lines up after three bars', () {
      final three = parseCell('x..', Drums.snare, Fraction(1, 16));
      final four = parseCell('x...', Drums.bass, Fraction(1, 16));
      final layered = three.layer(four);
      expect(layered.length, Fraction(3, 4));
      final p = layered.fitted();
      expect(p.toScore().measures.length, 3);
      expect(times(p, Drums.snare).length, 16);
    });
  });

  group('positions from other instruments', () {
    final base = parseTab(rock);

    test('on every snare, an offset after every bass drum', () {
      expect(times(applyVariation(base, 'add bd on every snare'), Drums.bass), ['0', '1/4', '1/2', '3/4']);
      expect(times(applyVariation(base, 'add sn 1/16 after every bd'), Drums.snare), [
        '1/16',
        '1/4',
        '9/16',
        '3/4',
        '13/16',
      ]);
      expect(times(applyVariation(base, 'add sn an 8th before 3'), Drums.snare), ['1/4', '3/8', '3/4']);
      expect(times(applyVariation(base, 'add cr on every other bd'), Drums.crash), ['0', '3/4']);
      final accented = applyVariation(base, 'accent hh on every sn');
      expect(
        [
          for (final h in accented.hits)
            if (h.articulations.isNotEmpty) h.time.toString(),
        ],
        ['1/4', '3/4'],
      );
    });

    test('offsets wrap around the pattern', () {
      expect(times(applyVariation(base, 'add hf a 16th before every bd'), Drums.hihatFoot), ['7/16', '11/16', '15/16']);
    });
  });

  group('grids and bars', () {
    final base = parseTab(rock);

    test('fractions and note names are grids', () {
      for (final g in ['1/4', 'quarter-notes', '4ths']) {
        expect(times(applyVariation(base, 'add cr on every $g'), Drums.crash), hasLength(4), reason: g);
      }
      expect(times(applyVariation(base, 'add cr on every 1/2'), Drums.crash), ['0', '1/2']);
      expect(times(applyVariation(base, 'add cr on every half-note'), Drums.crash), ['0', '1/2']);
      expect(
        times(applyVariation(base, 'fill 1/16 with ghost sn'), Drums.snare),
        times(applyVariation(base, 'fill 16ths with ghost sn'), Drums.snare),
      );
      expect(times(applyVariation(base, 'add cr on every 3rd triplet'), Drums.crash), ['0', '1/4', '1/2', '3/4']);
    });

    group('last', () {
      List<String> splash(String where, {Pattern? on}) =>
          times(applyVariation(on ?? base, 'add splash $where'), Drums.splash);

      test('is the end of the bar', () {
        for (final unit in ['1/16', '16th', '16th note']) {
          expect(splash('on last $unit'), ['15/16'], reason: unit);
        }
        expect(splash('on the last triplet'), ['11/12']);
        expect(splash('on last 2 8ths'), ['3/4', '7/8']);
        expect(splash('on last beat'), ['3/4']);
        expect(splash('on 1 and last 1/16'), ['0', '15/16']);
        expect(splash('on 1/16 before last beat'), ['11/16']);
        expect(splash('on last 1/16 in bar 2', on: base.repeated(2)), ['31/16']);
        expect(splash('on last 1/16 in last bar', on: base.repeated(2)), ['31/16']);
        expect(splash('on last 1/16 in every other bar', on: base.repeated(4)), ['31/16', '63/16']);
      });

      test('is the end of a beat', () {
        for (final beat in ['on beat 2', 'of beat 2', 'in beat 2', 'of 2']) {
          expect(splash('on last 1/16 $beat'), ['7/16'], reason: beat);
        }
        expect(splash('on last 1/16 on beat 2 in bar 2', on: base.repeated(2)), ['23/16']);
        expect(splash('on last 1/16 of beats 2 and 4'), ['7/16', '15/16']);
        expect(splash('on last triplet of every beat'), ['1/6', '5/12', '2/3', '11/12']);
        expect(splash('on last 1/16 of beats'), ['3/16', '7/16', '11/16', '15/16']);
      });

      test('follows the time signature', () {
        final seven = applyVariation(base, 'time 7/8');
        expect(splash('on last 1/8 in bar 1', on: seven), ['3/4']);
        expect(splash('on last beat in bar 1', on: seven), ['1/2']);
      });

      test('explains what it cannot do', () {
        Matcher error(String text) => throwsA(predicate((e) => '$e'.contains(text), 'mentions "$text"'));
        expect(() => splash('on last 1/2 of beat 2'), error('not a position in 4/4'));
        expect(() => splash('on last 1/16 of beat 5'), error('not a position in 4/4'));
        expect(() => splash('on last bar'), error('in last bar'));
        expect(() => splash('on last'), error('last 2 8ths'));
        expect(() => splash('on last 0 8ths'), error('last 2 8ths'));
      });
    });

    test('"beat 2" is the same as "2"', () {
      expect(times(applyVariation(base, 'add cr on beat 2'), Drums.crash), ['1/4']);
      expect(times(applyVariation(base, 'add cr on beats 2 and 4'), Drums.crash), ['1/4', '3/4']);
    });

    test('every nth bar', () {
      final four = applyVariation(base, 'repeat 4');
      expect(times(applyVariation(four, 'add cr on 1 in every 4th bar'), Drums.crash), ['3']);
      expect(times(applyVariation(four, 'add cr on 1 in every other bar'), Drums.crash), ['1', '3']);
    });
  });

  group('dynamics', () {
    final base = parseTab(rock).repeated(2);

    test('a crescendo runs from the first to the last selected note', () {
      final p = applyVariation(base, 'crescendo in bar 2 from p to f');
      final marked = [
        for (final h in p.hits)
          if (h.hairpin != null || h.dynamic != null) (h.time.toString(), h.hairpin, h.dynamic),
      ];
      expect(marked, [('1', HairpinMark.crescendo, Dynamic.p), ('15/8', HairpinMark.end, Dynamic.f)]);
      final score = p.toScore();
      expect(score.measures[1].up.whereType<NoteEvent>().first.hairpin, HairpinMark.crescendo);
    });

    test('a dynamic goes on the first note, or on every "on" position', () {
      final first = applyVariation(base, 'dynamic mf in bar 2');
      expect(
        [
          for (final h in first.hits)
            if (h.dynamic != null) h.time.toString(),
        ],
        ['1'],
      );
      final each = applyVariation(base, 'dynamic sfz sn on 2');
      expect(
        [
          for (final h in each.hits)
            if (h.dynamic != null) h.time.toString(),
        ],
        ['1/4', '5/4'],
      );
    });
  });

  group('errors point at the words', () {
    SourceError error(String source) {
      try {
        applyVariation(parseTab(rock), source);
      } on SourceError catch (e) {
        return e;
      }
      fail('no error for "$source"');
    }

    test('unknown words, extra words and bad positions', () {
      var e = error('add snair on 1');
      expect((e.column, e.length), (5, 5));
      e = error('accent hh on 1 please');
      expect((e.column, e.length), (16, 6));
      e = error('  add sn on 9');
      expect((e.column, e.length), (13, 1));
      e = error('tempo 80\nflamm sn');
      expect((e.line, e.column, e.length), (2, 1, 5));
    });
  });

  group('pages of numbered items', () {
    final library = Library.parse({
      'page.yaml': '''
collection: Page
parts:
  hands: |
    hh | xxxxxxxx |
    sn | ..x...x. |
exercises:
  - id: bd
    title: Bass drum
    over: hands
    items:
      - bd | x...x... |
      - title: Two bars
        tab: bd | x.x..... | x...x.x. |
    variations:
      - name: Twice
        do: repeat 2
''',
      'homework.yaml': '''
homework:
  - title: Lesson
    items:
      - exercise: page/bd
        item: 2
      - exercise: page/bd
        item: 9
''',
    }, showcase: false);
    final e = library.exercise('page/bd')!;

    test('one item is played over the shared part', () {
      final score = e.build(item: 1);
      expect(score.measures, hasLength(2));
      expect(score.subtitle, 'No. 2: Two bars');
      expect(times(e.pattern(item: 1), Drums.hihat), hasLength(16));
    });

    test('the whole page numbers each item', () {
      final score = e.build(applied: [e.variations.single]);
      expect([for (final m in score.measures) m.label], ['1', null, '2', null, null, null]);
      expect(score.measures[1].barline, BarlineType.double);
    });

    test('homework opens an item and reports a bad number', () {
      final items = library.homework.single.items;
      expect(items.first.item, 2);
      expect(items.last.item, isNull);
      expect(library.issues.single.message, contains('from 1 to 2'));
    });
  });

  group('homework', () {
    Library parse(String items) => Library.parse({
      'book.yaml': '''
source: Book
pages:
  1: "sn | x...x... |"
  2: "sn | x.x.x.x. |"
  4:
    items:
      - sn | x....... |
      - sn | ....x... |
variations:
  - name: Loud
    do: accent sn
''',
      'homework.yaml': 'homework:\n  - title: Week 1\n    items:\n$items',
    }, showcase: false);

    test('written changes are versions of their own, over the named variations', () {
      final lib = parse('''
      - exercise: book/1
        variations:
          - loud
          - |
            replace sn with rh
            tempo 75
          - name: Doubled
            do: double sn by 1/32
          - flam sn
        do: repeat 2
''');
      expect(lib.validate(), isEmpty);
      final items = lib.homework.single.items;
      expect(
        [for (final i in items) i.summary],
        [
          ['loud', 'replace sn with rh; tempo 75', 'repeat 2'],
          ['loud', 'Doubled', 'repeat 2'],
          ['loud', 'flam sn', 'repeat 2'],
        ],
      );
      expect(items.first.custom, 'replace sn with rh\ntempo 75\nrepeat 2');
      expect(items.first.variationDefs.single.name, 'Loud');
    });

    test('page lists give an item for each page', () {
      final lib = parse('      - exercise: book/1, 2-4\n      - exercise: book/4.1-2\n        tempo: 80\n');
      expect(lib.validate(), isEmpty);
      expect(
        [for (final i in lib.homework.single.items) (i.exerciseId, i.item, i.tempo)],
        [('book/1', null, null), ('book/2', null, null), ('book/4', null, null), ('book/4', 1, 80), ('book/4', 2, 80)],
      );
    });

    test('problems are reported on their lines', () {
      List<(int?, String)> problems(String items) => [for (final i in parse(items).validate()) (i.line, i.message)];
      expect(problems('      - exercise: book/1, 3\n').single, (4, 'book has no page 3'));
      final (line, message) = problems(
        '      - exercise: book/1\n        variations:\n          - |\n            accent sn\n            acent sn\n',
      ).single;
      expect(line, 8);
      expect(message, contains('did you mean "accent"'));
      expect(
        problems('      - exercise: book/1\n        variations: [Lowd]\n').single.$2,
        contains('no variation named "Lowd"'),
      );
      expect(problems('      - exercise: book/1\n        do: acent sn\n').single.$1, 5);
    });

    test('keys and values that mean nothing are reported', () {
      List<String> messages(String entry) => [
        for (final i in parse('      - exercise: book/1\n        $entry\n').validate()) i.message,
      ];
      expect(messages('swap-hand: true').single, 'unknown "swap-hand" (did you mean "swap-hands"?)');
      expect(messages('swap-hands: yes').single, contains('true or false'));
      expect(messages('tempo: 75 bpm').single, contains('must be a number'));
    });

    test('start, swap-hands, optional title and file order', () {
      final lib = Library.parse({
        'book.yaml': 'source: Book\npages:\n  1: "sn | x...x... |"\n  2: "sn | x.x.x.x. |"\n',
        'homework.yaml': '''
homework:
  - items:
      - exercise: book/1
        swap-hands: true
        start: |
          replace sn with rh
          add lh on 2 and 4
        variations:
          -
          - double rh by 1/16
  - items:
      - exercise: book/2
''',
      }, showcase: false);
      expect(lib.validate(), isEmpty);
      expect([for (final a in lib.homework) a.title], ['Book p. 1', 'Book p. 2']);
      final items = lib.homework.first.items;
      expect(items, hasLength(4));
      expect(items[1].summary.last, 'Swap hands');
      // lead left swaps rh and lh.
      final normal = items[0].exercise!.build(applied: items[0].changes);
      final swapped = items[1].exercise!.build(applied: items[1].changes);
      expect(normal.measures.length, swapped.measures.length);
      final p0 = applyVariation(items[0].exercise!.pattern(), items[0].custom!);
      final p1 = applyVariation(items[1].exercise!.pattern(), items[1].custom!);
      expect(
        p0.hits.where((h) => h.instrument == Drums.rightHand).map((h) => h.time),
        p1.hits.where((h) => h.instrument == Drums.leftHand).map((h) => h.time),
      );
      expect(
        p0.hits.where((h) => h.instrument == Drums.leftHand).map((h) => h.time),
        p1.hits.where((h) => h.instrument == Drums.rightHand).map((h) => h.time),
      );
    });
  });

  test('every library file builds, with every variation', () {
    final dir = Directory('assets/library');
    final files = {
      for (final f in dir.listSync().whereType<File>())
        if (f.path.endsWith('.yaml')) f.uri.pathSegments.last: f.readAsStringSync(),
    };
    expect(files, isNotEmpty);
    final library = Library.parse(files);
    final issues = library.validate();
    expect(issues, isEmpty, reason: issues.join('\n'));
    expect(library.exercises.length, greaterThan(10));
  });

  test('add and fill take any technique', () {
    final sn = parseTab('sn | ........ |');
    final p = applyVariation(sn, 'add buzz snare on 2 and 4');
    expect(p.hits.map((h) => (h.time, h.buzz)), [(Fraction(1, 4), true), (Fraction(3, 4), true)]);
    final f = applyVariation(sn, 'add accented flam sn on 1').hits.single;
    expect(f.grace, Grace.flam);
    expect(f.articulations, {Articulation.accent});
  });

  group('positions inside groups', () {
    final two = parseTab('sn | ................ |\nsn | ................ |');
    List<int> bd(Pattern p) => [
      for (final h in p.hits)
        if (h.instrument == Drums.bass) (h.time * Fraction(16)).numerator,
    ]..sort();

    test('slots of every 5/16 run across barlines and the last group is cut', () {
      const expected = [0, 2, 3, 5, 7, 8, 10, 12, 13, 15, 17, 18, 20, 22, 23, 25, 27, 28, 30];
      expect(bd(applyVariation(two, 'add bd on 1, 3 and 4 of every 5/16')), expected);
      expect(bd(applyVariation(two, 'add bd on every 5/16 at 1/16, 3/16 and 4/16')), expected);
    });

    test('repeating first lines the groups up', () {
      final p = applyVariation(two, 'repeat 5\nadd bd on 1, 3 and 4 of every 5/16');
      expect(bd(p), hasLength(96));
      expect(bd(p).last, 158);
    });

    test('slots use the group note value', () {
      expect(bd(applyVariation(two, 'add bd on 1 and 3 of every 3/8')).take(4), [0, 4, 6, 10]);
      expect(bd(applyVariation(two, 'add bd on 2 of every dotted 8th')).take(3), [1, 4, 7]);
    });

    test('other verbs select inside groups', () {
      final p = applyVariation(parseTab('hh | xxxxxxxxxxxxxxxx |'), 'accent hh on 1 of every 5/16');
      expect(p.hits.where((h) => h.articulations.contains(Articulation.accent)).length, 4);
    });

    test('slots outside the group are errors', () {
      expect(
        () => applyVariation(two, 'add bd on 6 of every 5/16'),
        throwsA(isA<SourceError>().having((e) => e.message, 'message', contains('has 5 slots'))),
      );
      expect(() => applyVariation(two, 'add bd on every 5/16 at 6/16'), throwsA(isA<SourceError>()));
    });
  });

  group('bar layout hints', () {
    Exercise one(String layout) {
      final lib = Library.parse({
        'x.yaml': 'collection: X\nexercises:\n  - id: a\n    title: A\n    tab: "sn | x... |"\n    layout:\n$layout',
      });
      expect(lib.issues, isEmpty);
      return lib.collections.firstWhere((c) => c.id == 'x').exercises.single;
    }

    test('bars-per-line implies even bars', () {
      final l = one('      bars-per-line: 4\n').layout!;
      expect((l.even, l.perLine, l.proportional), (true, 4, false));
    });

    test('even bars and proportional spacing', () {
      final l = one('      even-bars: true\n      proportional: true\n').layout!;
      expect((l.even, l.perLine, l.proportional), (true, 0, true));
    });

    test('staff, and inheriting the file\'s layout', () {
      expect(one('      staff: two-lines\n').layout!.staff, DrumStaff.twoLines);
      final lib = Library.parse({
        'b.yaml':
            'source: B\nlayout:\n  bars-per-line: 4\n  staff: two-lines\npages:\n  1: "sn | x... |"\n'
            '  2:\n    layout: {staff: five-lines}\n    tab: "sn | x... |"\n',
        'x.yaml':
            'collection: X\nlayout: {proportional: true}\nexercises:\n'
            '  - {id: a, title: A, tab: "sn | x... |"}\n'
            '  - {id: b, title: B, tab: "sn | x... |", layout: {bars-per-line: 2}}\n',
      });
      expect(lib.issues, isEmpty);
      BarLayout? of(String c, String e) =>
          lib.collections.firstWhere((x) => x.id == c).exercises.firstWhere((x) => x.id == e).layout;
      final pages = lib.collections.firstWhere((x) => x.id == 'b').exercises.map((e) => e.layout).toList();
      expect((pages[0]!.perLine, pages[0]!.staff), (4, DrumStaff.twoLines));
      expect((pages[1]!.perLine, pages[1]!.staff), (4, DrumStaff.fiveLines));
      expect(of('x', 'a')!.proportional, isTrue);
      expect((of('x', 'b')!.proportional, of('x', 'b')!.perLine), (true, 2));
    });

    test('bad options are reported', () {
      final lib = Library.parse({
        'x.yaml':
            'collection: X\nexercises:\n  - id: a\n    title: A\n    tab: "sn | x... |"\n    layout:\n      bars: 4\n',
      });
      expect(lib.issues.single.message, contains('unknown layout option "bars"'));
    });

    test('the syncopation page suggests four bars per line', () {
      final lib = Library.parse({'reading.yaml': File('assets/library/reading.yaml').readAsStringSync()});
      final e = lib.collections
          .firstWhere((c) => c.id == 'reading')
          .exercises
          .firstWhere((e) => e.id == 'syncopation-16ths');
      expect(e.layout?.perLine, 4);
    });
  });

  group('hands on a pad', () {
    List<String> hands(Pattern p, String hand) => [
      for (final h in p.hits)
        if (h.instrument == hand) h.time.toString(),
    ];

    test('a row per hand is written on two lines', () {
      final p = parseTab('R | x.x.x.x. |\nL | ..x...x. |');
      expect(hands(p, Drums.rightHand), hasLength(4));
      expect(p.isHandsOnly, isTrue);
      expect(p.hasBothHands, isTrue);
      expect(p.toScore().staffLines, 2);
    });

    test('B in the sticking splits into both hands; letters stay on one line', () {
      final p = parseTab('sn | xxxxxxxx |\nst | BLRLBLRL |');
      expect(p.isHandsOnly, isTrue);
      final two = p.withHandsView(HandsView.auto);
      expect(hands(two, Drums.rightHand), hasLength(4));
      expect(hands(two, Drums.leftHand), hasLength(6));
      expect(two.hits.every((h) => h.sticking == null), isTrue);
      expect(two.toScore().staffLines, 2);
      final one = p.withHandsView(HandsView.sticking);
      expect(one.toScore().staffLines, 5);
      expect(one.hits.map((h) => h.sticking).join(), 'BLRLBLRL');
    });

    test('alternating singles stay on one line unless asked', () {
      final p = parseTab('sn | xxxxxxxx |\nst | RLRLRLRL |');
      expect(p.hasBothHands, isFalse);
      expect(p.withHandsView(HandsView.auto).toScore().staffLines, 5);
      expect(p.withHandsView(HandsView.voices).toScore().staffLines, 2);
    });

    test('hand lines merge back to sticking letters', () {
      final p = parseTab('R | X.x. |\nL | x..x |').withHandsView(HandsView.sticking);
      expect(
        [for (final h in p.hits) (h.instrument, h.sticking)],
        [(Drums.snare, 'B'), (Drums.snare, 'R'), (Drums.snare, 'L')],
      );
      expect(p.hits.first.articulations, {Articulation.accent});
    });

    test('parts with feet or other drums are left alone', () {
      final p = parseTab(rock);
      expect(p.isHandsOnly, isFalse);
      expect(identical(p.withHandsView(HandsView.voices), p), isTrue);
    });

    test('a flam on one hand is played by the other', () {
      final score = parseTab('R | f... |').toScore();
      final first = score.measures.first.up.first as NoteEvent;
      expect(first.grace?.instrument, Drums.leftHand);
    });

    test('variations put a part in one hand and a figure in the other', () {
      final p = applyVariation(
        parseTab('sn | x.....x.x..x.... |'),
        'replace sn with rh\nadd lh on 1, 3 and 4 of every 5/16',
      );
      expect(hands(p, Drums.rightHand), hasLength(4));
      expect(hands(p, Drums.leftHand), isNotEmpty);
      expect(p.isHandsOnly, isTrue);
    });

    test('the pad collection', () {
      final lib = Library.parse({
        for (final f in ['pad.yaml', 'reading.yaml', 'the-new-breed.yaml', 'groupings.yaml'])
          f: File('assets/library/$f').readAsStringSync(),
      });
      expect(lib.validate(), isEmpty);
      final pad = lib.collections.firstWhere((c) => c.id == 'pad');
      final odd = pad.exercises.firstWhere((e) => e.id == 'syncopation-odd-groupings');
      expect(odd.variations.map((v) => v.name), [
        'Left hand in threes',
        'Left hand in fives',
        'Left hand in sevens',
        'Lines 1 and 2 only',
      ]);
      expect(pad.exercises.every((e) => e.pad), isTrue);
      final fives = pad.exercises.firstWhere((e) => e.id == 'syncopation-over-fives');
      final r = fives.render();
      expect(r.handsOnly, isTrue);
      expect(r.score.staffLines, 2);
      expect(fives.render(hands: HandsView.sticking).score.staffLines, 5);
      final singles = pad.exercises.firstWhere((e) => e.id == 'accented-singles').render();
      expect((r.handsOnly, singles.score.staffLines), (true, 5));
    });

    test('bad kit values are reported', () {
      final lib = Library.parse({
        'x.yaml': 'collection: X\nexercises:\n  - id: a\n    title: A\n    kit: tabla\n    tab: "sn | x... |"\n',
      });
      expect(lib.issues.single.message, contains('kit must be'));
    });
  });

  group('sources', () {
    const book = '''
source: Stick Control
author: G. L. Stone
tempo: 80
pages:
  5: "sn | xxxx |"
  6:
    title: Doubles
    tab: "sn | x.x. |"
  8: "sn | ..xx |"
variations:
  - name: Bass on beats
    do: add bd on beats
  - set: extras
variation-sets:
  extras:
    - name: Hi-hat foot
      do: add hf on 2 and 4
''';

    test('pages open on their own, under Sources', () {
      final lib = Library.parse({'stone.yaml': book});
      expect(lib.issues, isEmpty);
      final c = lib.collections.firstWhere((c) => c.id == 'stone');
      expect((c.isSource, c.category, c.author), (true, 'Sources', 'G. L. Stone'));
      expect(c.exercises.map((e) => e.title), ['Page 5', 'Page 6: Doubles', 'Page 8']);
      expect(c.exercises.map((e) => e.fullId), ['stone/5', 'stone/6', 'stone/8']);
      final page = c.exercises[1];
      expect(page.tempo, 80);
      expect(page.variations.map((v) => v.name), ['Bass on beats', 'Hi-hat foot']);
      expect(lib.validate(), isEmpty);
      expect(lib.categories, contains('Sources'));
    });

    test('a source with only variation sets stays off the home screen', () {
      final lib = Library.parse({
        'sets.yaml': 'source: Sets\nvariation-sets:\n  a:\n    - add bd on beats\n',
        'x.yaml':
            'collection: X\nexercises:\n  - id: a\n    title: A\n    tab: "sn | x... |"\n'
            '    variations:\n      - set: sets/a\n',
      });
      expect(lib.issues, isEmpty);
      expect(lib.categories, isNot(contains('Sources')));
      expect(lib.collections.firstWhere((c) => c.id == 'x').exercises.single.variations.single.file, 'sets.yaml');
    });

    test('page lists join pages with a label on each', () {
      final lib = Library.parse({
        'stone.yaml': book,
        'x.yaml':
            'collection: X\nexercises:\n  - id: a\n    title: A\n    part: stone/5-8\n'
            '  - id: b\n    title: B\n    part: stone/8, 5\n  - id: c\n    title: C\n    part: stone/6\n',
      });
      expect(lib.issues, isEmpty);
      final x = lib.collections.firstWhere((c) => c.id == 'x');
      final a = x.exercises[0].pattern();
      expect(a.barCount, 3);
      expect(a.labels, {0: 'p. 5', 1: 'p. 6', 2: 'p. 8'});
      expect(x.exercises[1].pattern().labels, {0: 'p. 8', 1: 'p. 5'});
      expect(x.exercises[2].pattern().labels, isEmpty);
      final score = x.exercises[0].build();
      expect(score.measures.map((m) => m.label), ['p. 5', 'p. 6', 'p. 8']);
      expect(applyVariation(a, 'bars 2-3').labels, {0: 'p. 6', 1: 'p. 8'});
      final twice = lib.resolvePart('stone/5, 8 x2', x, file: 'x.yaml', line: 1);
      expect(twice.labels, {0: 'p. 5', 1: 'p. 8', 2: 'p. 5', 3: 'p. 8'});
    });

    test('mistakes are reported where they are written', () {
      final lib = Library.parse({
        'stone.yaml': book,
        'x.yaml':
            'collection: X\nexercises:\n  - id: a\n    title: A\n    part: stone/7\n'
            '    variations:\n      - set: stone/extra\n',
      });
      expect(lib.issues.single.toString(), contains('did you mean "stone/extras"'));
      final issues = lib.validate().map((i) => i.toString());
      expect(issues, contains(contains('stone has no page 7')));
      final bad = Library.parse({'b.yaml': 'source: B\npages:\n  one: "sn | x |"\n'});
      expect(bad.issues.single.message, contains('numbered'));
    });

    test('sets from another file point at that file', () {
      final lib = Library.parse({
        'sets.yaml': 'source: Sets\nvariation-sets:\n  a:\n    - name: Bad\n      do: add zz on beats\n',
        'x.yaml':
            'collection: X\nexercises:\n  - id: a\n    title: A\n    tab: "sn | x... |"\n'
            '    variations:\n      - set: sets/a\n',
      });
      expect(lib.validate().single.file, 'sets.yaml');
    });

    const grooves = '''
source: Groove book
pages:
  12:
    title: Bass drum variations
    tempo: 90
    over: hh | xxxxxxxx |
    items:
      - bd | x...x... |
      - bd | x.x.x... |
      - title: Two bars
        tab: |
          bd | x..x.x.. | x.x.x..x |
  13: "sn | ..x...x. |"
''';

    test('a page can hold several numbered exercises', () {
      final lib = Library.parse({'grooves.yaml': grooves});
      expect(lib.validate(), isEmpty);
      final c = lib.collections.firstWhere((c) => c.id == 'grooves');
      final page = c.exercises.first;
      expect((page.title, page.tempo, page.items.length), ('Page 12: Bass drum variations', 90, 3));
      expect(page.items.last.label, 'No. 3: Two bars');
      final one = page.pattern(item: 1);
      expect(one.hits.where((h) => h.instrument == Drums.hihat), hasLength(8));
      expect(c.exercises.last.hasItems, isFalse);
    });

    test('page items are parts: 12.3, ranges and whole pages', () {
      final lib = Library.parse({
        'grooves.yaml': grooves,
        'x.yaml':
            'collection: X\nexercises:\n'
            '  - {id: a, title: A, part: grooves/12.2}\n'
            '  - {id: b, title: B, part: "grooves/12.1-2, 13"}\n'
            '  - {id: c, title: C, part: grooves/12}\n'
            '  - {id: d, title: D, part: grooves/12.4}\n'
            '  - {id: e, title: E, part: grooves/13.1}\n',
      });
      final x = lib.collections.firstWhere((c) => c.id == 'x');
      final a = x.exercises[0].pattern();
      expect(a.barCount, 1);
      expect(a.labels, isEmpty);
      expect(a.hits.where((h) => h.instrument == Drums.hihat), hasLength(8));
      expect(x.exercises[1].pattern().labels, {0: '12.1', 1: '12.2', 2: 'p. 13'});
      final whole = x.exercises[2].pattern();
      expect(whole.barCount, 4);
      expect(whole.labels, {0: '12.1', 1: '12.2', 2: '12.3'});
      final issues = lib.validate().map((i) => i.message).toList();
      expect(issues, contains('page 12 of grooves has exercises 1 to 3'));
      expect(issues, contains('page 13 of grooves has no numbered exercises'));
    });

    test('homework can name an exercise on a page', () {
      final lib = Library.parse({
        'grooves.yaml': grooves,
        'homework.yaml':
            'homework:\n  - title: Week 1\n    items:\n      - exercise: grooves/12.3\n'
            '      - exercise: grooves/12.9\n',
      });
      final items = lib.homework.single.items;
      expect((items.first.exercise?.id, items.first.item), ('12', 3));
      expect(lib.issues.single.message, contains('from 1 to 3'));
    });
  });

  group('kinds of notes', () {
    List<Hit> sn(Pattern p) =>
        p.hits.where((h) => h.instrument == Drums.snare).toList()..sort((a, b) => a.time.compareTo(b.time));

    test('doubling only the plain notes keeps the accents single', () {
      final p = applyVariation(
        parseTab('sn | x.......x....... |'),
        'accent on sd\nadd sn every sixteenth\nsticking rl\ndouble plain sn by 1/32',
      );
      final times = {for (final h in sn(p)) h.time};
      expect(times.length, 16 + 14);
      expect(times.contains(Fraction(1, 32)), isFalse);
      expect(times.contains(Fraction(3, 32)), isTrue);
      expect(sn(p).where((h) => h.articulations.contains(Articulation.accent)).length, 2);
    });

    test('kinds pick notes in positions, with, remove and replace', () {
      final tab = parseTab('hh | xxxxxxxx |\nsn | ..X.g.X. |\nbd | x.....x. |');
      List<Fraction> at(Pattern p, String inst) => [
        for (final h in p.hits)
          if (h.instrument == inst) h.time,
      ]..sort();
      expect(at(applyVariation(tab, 'remove ghost notes'), Drums.snare), [Fraction(1, 4), Fraction(3, 4)]);
      expect(at(applyVariation(tab, 'remove unaccented sn'), Drums.snare), [Fraction(1, 4), Fraction(3, 4)]);
      expect(at(applyVariation(tab, 'add cr on every accented sn'), Drums.crash), [Fraction(1, 4), Fraction(3, 4)]);
      expect(at(applyVariation(tab, 'add cr with ghost sn'), Drums.crash), [Fraction(1, 2)]);
      expect(at(applyVariation(tab, 'replace accented sn with t1'), Drums.highTom), [Fraction(1, 4), Fraction(3, 4)]);
      final opened = applyVariation(tab, 'open hh on 4&\nremove open hh');
      expect(at(opened, Drums.hihat).length, 7);
    });

    test('a kind word alone is still an instrument or a verb', () {
      final tab = parseTab('rb | x.x.x.x. |');
      expect(applyVariation(tab, 'remove bell on 1').hits.length, 3);
      expect(
        applyVariation(parseTab('sn | x.x.x.x. |'), 'ghost sn on 2').hits.where((h) => h.modifiers.isNotEmpty),
        hasLength(1),
      );
      expect(() => Variation.parse('double plain'), throwsA(isA<SourceError>()));
    });
  });

  group('double strokes, between and natural sticking', () {
    String sticking(Pattern p) {
      final hits = [...p.hits]..sort((a, b) => a.time.compareTo(b.time));
      return [for (final h in hits) h.sticking ?? '-'].join();
    }

    test('doubled notes keep their sticking', () {
      final p = applyVariation(
        parseTab('sn | x.......x....... |'),
        'accent on sd\nadd ghost sn every sixteenth\nsticking rl\ndouble ghost sn by 1/32',
      );
      final hits = [...p.hits]..sort((a, b) => a.time.compareTo(b.time));
      expect(hits.take(5).map((h) => h.sticking).join(), 'RLLRR');
      expect(hits.every((h) => h.sticking != null), isTrue);
    });

    test('between runs from each start note up to the next end note', () {
      final tab = parseTab('sn | ..X...x...X..... |\nbd | x.....x......x.. |');
      final p = applyVariation(tab, 'add hh on every 16th between accented sn and bd');
      final hh = [
        for (final h in p.hits)
          if (h.instrument == Drums.hihat) (h.time / Fraction(1, 16)).numerator,
      ]..sort();
      expect(hh, [2, 3, 4, 5, 10, 11, 12]);
    });

    test('between wraps around the pattern', () {
      final tab = parseTab('sn | ............X... |\nbd | ..x............. |');
      final p = applyVariation(tab, 'add hh on every 8th between sn and bd');
      final hh = [
        for (final h in p.hits)
          if (h.instrument == Drums.hihat) (h.time / Fraction(1, 16)).numerator,
      ]..sort();
      expect(hh, [0, 12, 14]);
    });

    test('natural sticking follows the grid', () {
      final p = applyVariation(parseTab('sn | x..xx.x..x.x.... |'), 'sticking natural');
      expect(sticking(p), 'RLRRLL');
      expect(sticking(applyVariation(parseTab('sn | x..xx.x..x.x.... |'), 'sticking natural lead left')), 'LRLLRR');
      expect(
        () => applyVariation(parseTab('sn | x..xx.x..x.x.... |'), 'sticking natural 8ths'),
        throwsA(isA<SourceError>().having((e) => e.message, 'message', contains('8th grid'))),
      );
    });
  });

  group('hands and turns', () {
    test('notes by hand', () {
      final p = applyVariation(parseTab('sn | xxxxxxxx |'), 'sticking rrl\nreplace left-hand sn with ft');
      final ft = [
        for (final h in p.hits)
          if (h.instrument == Drums.floorTom) (h.time / Fraction(1, 8)).numerator,
      ]..sort();
      expect(ft, [2, 5]);
      final accents = applyVariation(parseTab('sn | xxxx |'), 'sticking natural 4ths\nsticking rl\naccent right sn');
      expect(accents.hits.where((h) => h.articulations.isNotEmpty), hasLength(2));
      expect(applyVariation(parseTab('R | x.x. |\nL | .x.x |'), 'remove right').hits, hasLength(2));
    });

    test('changes and added notes take turns', () {
      final sn = parseTab('sn | xxxx xxxx xxxx xxxx |\nhh | x.x. x.x. x.x. x.x. |');
      void same(String a, String b, [Pattern? on]) {
        List<String> notes(String source) => [
          for (final h in applyVariation(on ?? sn, source).hits)
            '${h.time} ${h.instrument} ${h.modifiers} ${h.articulations} ${h.grace} ${h.buzz}',
        ]..sort();
        expect(notes(a), notes(b), reason: a);
      }

      same('accent, ghost sn in turn', 'accent sn on the first of every 2 sn\nghost sn on the second of every 2 sn');
      same('accent, -, and flam sn in turn', 'accent sn on 1 of every 3 sn\nflam sn on 3 of every 3 sn');
      same('accent, ghost sn in turn on 8ths', 'accent sn on beats\nghost sn on &');
      same('accent, ghost sn on 8ths in turn', 'accent sn on beats\nghost sn on &');
      same('open, close in turn', 'open hh on beats\nclose hh on &');
      same(
        'repeat 3\nadd hh, open hh, hf in turn on every 1/32',
        'repeat 3\nadd hh on 1 of every 3/32\nadd open hh on 2 of every 3/32\nadd hf on 3 of every 3/32',
      );
      same('add rd, bell rd, - in turn on every 16th', 'add rd on 1 of every 3/16\nadd bell rd on 2 of every 3/16');
      same('replace sn with t1, - in turn', 'replace sn with t1 on 8ths');
      // Without a comma it still picks the ghost notes.
      same('ghost sn on &\naccent ghost sn', 'accent sn on &');
      for (final (source, message) in [
        ('accent, ghost sn', 'add "in turn"'),
        ('add hh, hf on beats', 'add "in turn"'),
        ('accent sn in turn', 'at least two steps'),
        ('add -, - in turn on beats', 'every step is "-"'),
        ('accent, tempo sn in turn', 'take turns'),
        ('remove sn in turn', 'after "in"'),
      ]) {
        expect(
          () => Variation.parse(source),
          throwsA(isA<SourceError>().having((e) => e.message, 'message', contains(message))),
          reason: source,
        );
      }
    });

    test('replace in turn', () {
      final p = applyVariation(
        parseTab('sn | X.x.X.x.X.x.X.x. |\nbd | x.......x....... |'),
        'replace accented sn with t1, t2, ft in turn',
      );
      final moved = [
        for (final h in [...p.hits]..sort((a, b) => a.time.compareTo(b.time)))
          if (h.articulations.isNotEmpty) h.instrument,
      ];
      expect(moved, [Drums.highTom, Drums.midTom, Drums.floorTom, Drums.highTom]);
      expect(p.hits.where((h) => h.instrument == Drums.snare), hasLength(4));
      final noTurn = applyVariation(parseTab('sn | x.x. |'), 'replace sn with t1 and t2 on 1 and 3');
      expect({for (final h in noTurn.hits) h.instrument}, {Drums.highTom, Drums.midTom});
    });
  });
}
