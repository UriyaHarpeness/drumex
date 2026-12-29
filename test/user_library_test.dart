import 'package:drumex/library/library.dart';
import 'package:drumex/library/library_source.dart';
import 'package:drumex/library/user_library.dart';
import 'package:drumex/library/variation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _beats = '''
collection: Beats
layout: {bars-per-line: 2}
parts:
  foot: |
    hf | .x.x |
exercises:
  - id: rock
    title: Rock
    level: 2
    tempo: 90
    tab: |
      hh | xxxxxxxx |
      sn | ..x...x. |
      bd | x...x... |
    variations:
      - replace hh with ride
  - id: page
    title: Page
    kit: pad
    items:
      - sn | x... |
      - sn | .x.. |
''';

Library _parse(String mine) => Library.parse({'beats.yaml': _beats, 'mine.yaml': mine}, showcase: false);

void main() {
  group('from', () {
    test('an exercise made from another takes its tempo, layout, variations and parts', () {
      final lib = _parse('''
collection: Mine
exercises:
  - id: a
    title: Rock with the foot
    from: beats/rock
    do: |
      layer foot
      tempo +10
  - id: b
    from: mine/a
    tempo: 60
    do: remove hh
  - id: c
    from: beats/page
    item: 2
  - id: d
    from: beats/page
    do: accent sn
''');
      expect(lib.validate(), isEmpty);
      final a = lib.exercise('mine/a')!;
      expect((a.tempo, a.level, a.layout!.perLine), (90, 2, 2));
      expect(a.pattern().tempo, 100);
      expect(a.pattern().hits.map((h) => h.instrument), contains('hihatFoot'));
      expect(a.variations.map((v) => v.name), ['replace hh with ride']);
      final b = lib.exercise('mine/b')!.pattern();
      expect(b.tempo, 60);
      expect(b.hits.map((h) => h.instrument).toSet(), {'snare', 'bass', 'hihatFoot'});
      final c = lib.exercise('mine/c')!;
      expect((c.hasItems, c.pad, c.pattern().hits.single.time.toDouble()), (false, true, 0.25));
      expect(lib.exercise('mine/d')!.items, hasLength(2));
    });

    test('problems are explained', () {
      final lib = _parse('''
collection: Mine
exercises:
  - {id: a, from: beats/rok}
  - {id: b, from: mine/c}
  - {id: c, from: mine/b}
  - {id: d, from: beats/page, item: 9}
  - {id: e, from: beats/rock, item: 1}
  - {id: f, from: beats/rock, tab: "sn | x... |"}
''');
      final issues = lib.validate().map((i) => i.toString()).toList();
      for (final text in [
        'no exercise "beats/rok" (did you mean "beats/rock"?)',
        'made from itself',
        'from 1 to 2',
        'has no numbered items',
        'has both "from" and "part or tab"',
      ]) {
        expect(issues.where((i) => i.contains(text)), isNotEmpty, reason: '$text in\n${issues.join('\n')}');
      }
    });
  });

  test('variations-for adds variations to exercises of other files', () {
    final lib = _parse('''
variations-for:
  beats/rock:
    - name: Loud
      do: accent hh
    - replace hh with ride
  beats/nothing:
    - swing
''');
    expect(lib.exercise('beats/rock')!.variations.map((v) => v.name), ['replace hh with ride', 'Loud']);
    expect(lib.validate().single.toString(), startsWith('mine.yaml:6: no exercise "beats/nothing"'));
  });

  group('saved in the app', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<LibrarySource> source() async {
      final s = LibrarySource.withFiles(() async => {'beats.yaml': _beats}, showcase: false, user: UserLibrary());
      await s.load();
      return s;
    }

    test('exercises and variations join the library, and are remembered', () async {
      final s = await source();
      expect(s.library!.collections, hasLength(1));
      final user = s.user!;
      const awkward = 'My "best": #1 \u00e9';
      user.saveExercise(
        SavedExercise(
          id: user.newId(awkward),
          title: awkward,
          description: 'Two lines:\n- and a dash',
          tempo: 75,
          time: '6/8',
          tab: '  hh | xxx xxx |\nsn | ... x.. |\n\n',
        ),
      );
      user.saveExercise(
        const SavedExercise(
          id: 'rock-2',
          title: 'Rock 2',
          from: 'beats/rock',
          changes: '\nreplace hh with ride\nswing',
        ),
      );
      user.saveVariation('beats/rock', (name: 'Yes: no', source: 'accent hh on 1\n# why\nadd hf on 2'));
      expect(user.newId(awkward), 'my-best-1-2');

      void check(Library lib) {
        expect(lib.validate(), isEmpty);
        final e = lib.exercise('my-exercises/my-best-1')!;
        expect((e.title, e.description, e.tempo), (awkward, 'Two lines:\n- and a dash', 75));
        expect(e.pattern().hits, hasLength(7));
        expect(lib.exercise('my-exercises/rock-2')!.pattern().hits.first.instrument, isNot('hihat'));
        final v = lib.exercise('beats/rock')!.variations.last;
        expect((v.name, v.file), ('Yes: no', UserLibrary.fileName));
        expect(Variation.parse(v.source), isNotNull);
      }

      check(s.library!);
      check((await source()).library!);
      // The exported file works on its own next to the others.
      check(Library.parse({'beats.yaml': _beats, UserLibrary.fileName: user.toYaml()}));
    });

    test('edited and deleted', () async {
      final s = await source();
      final user = s.user!
        ..saveVariation('beats/rock', (name: 'A', source: 'swing'))
        ..saveVariation('beats/rock', (name: 'B', source: 'swing'))
        ..saveVariation('beats/rock', (name: 'C', source: 'half time'), replacing: 'A');
      List<String> names() => [for (final v in s.library!.exercise('beats/rock')!.variations.skip(1)) v.name];
      expect(names(), ['C', 'B']);
      user.deleteVariation('beats/rock', 'C');
      expect(names(), ['B']);
      user
        ..saveExercise(const SavedExercise(id: 'x', title: 'X', tab: 'sn | x... |'))
        ..saveVariation('my-exercises/x', (name: 'V', source: 'accent sn'))
        ..deleteExercise('x')
        ..deleteVariation('beats/rock', 'B');
      expect(user.isEmpty, isTrue);
      expect(s.library!.collections, hasLength(1));
    });

    test('unreadable data is set aside, not lost', () async {
      SharedPreferences.setMockInitialValues({'userLibrary': '{"exercises": 3}'});
      final s = await source();
      expect(s.user!.isEmpty, isTrue);
      expect((await SharedPreferences.getInstance()).getString('userLibrary.unreadable'), '{"exercises": 3}');
    });
  });
}
