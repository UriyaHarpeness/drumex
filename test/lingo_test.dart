import 'package:drumex/library/completion.dart';
import 'package:drumex/library/library.dart';
import 'package:drumex/library/library_source.dart';
import 'package:drumex/library/tab.dart';
import 'package:drumex/library/variation.dart';
import 'package:drumex/library/version.dart';
import 'package:drumex/main.dart';
import 'package:drumex/ui/accents.dart';
import 'package:drumex/ui/variation_highlight.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _lingo = '''
lingo:
  var 2: add <inst> on 2, 3, and 4 of every 4/16
  var 2 open: add open <inst> on 2 of every 4/16
  1/8 off accented a: add -, ghost <inst>, -, accent <inst> in turn on every 1/16
  slow sixes: |
    tempo 60
    add <inst> on 6 of every 6/16
''';

const _beats = '''
collection: Beats
exercises:
  - id: rock
    title: Rock
    tab: |
      sn | ....x.......x... |
  - id: slow
    from: beats/rock
    do: var 2 on rd
''';

Library _library({String lingo = _lingo, String homework = ''}) => Library.parse({
  'beats.yaml': _beats,
  'lingo.yaml': lingo,
  if (homework.isNotEmpty) 'homework.yaml': homework,
}, showcase: false);

void main() {
  final library = _library();
  final rock = library.exercise('beats/rock')!;
  String? music(String changes) => ExerciseVersion(rock, custom: changes).music;

  test('a name plays what it stands for, on any instrument and next to other changes', () {
    expect(library.validate(), isEmpty);
    for (final (named, written) in [
      ('var 2 on rd', 'add rd on 2, 3, and 4 of every 4/16'),
      ('VAR  2 on hi-hat foot  # twice', 'add hf on 2, 3, and 4 of every 4/16'),
      ('var 2 open on hh', 'add open hh on 2 of every 4/16'),
      ('1/8 off accented a on rh', 'add -, ghost rh, -, accent rh in turn on every 1/16'),
      ('repeat 3\nvar 2 on rd\nremove sn', 'repeat 3\nadd rd on 2, 3, and 4 of every 4/16\nremove sn'),
      ('slow sixes on bd', 'tempo 60\nadd bd on 6 of every 6/16'),
    ]) {
      expect(music(named), isNotNull, reason: named);
      expect(music(named), music(written), reason: named);
    }
    expect(music('var 2 on rd'), isNot(music('var 2 on hh')));
    // In an exercise's own changes too.
    expect(ExerciseVersion(library.exercise('beats/slow')!).music, music('var 2 on rd'));
  });

  test('without the lingo the language knows no names', () {
    expect(() => Variation.parse('var 2 on rd'), throwsA(isA<SourceError>()));
  });

  test('problems are about the words that were written', () {
    LibraryIssue problem(String changes) => rock.checkCustom(changes).error!;
    for (final incomplete in ['var 2', 'var 2 rd', 'var 2 on', 'var 2 on snair', 'var 2 on rd in bar 1']) {
      expect(problem('repeat 2\n$incomplete').message, contains('"var 2 on sn"'), reason: incomplete);
      expect(problem('repeat 2\n$incomplete').line, 2);
    }
    final typo = problem('  vra 2 on rd');
    expect((typo.message, typo.column, typo.length), ('unknown change "vra 2" (did you mean "var 2"?)', 3, 5));
    // A mistake in a change isn't taken for a name.
    expect(problem('add rd om 2').message, isNot(contains('did you mean "var')));
  });

  test('a name that changes nothing says so once', () {
    expect(rock.checkCustom('var 2 on rd\nvar 2 on rd').idle.map((i) => (i.line, i.reason)), [
      (2, 'those notes are already there'),
    ]);
  });

  test('names that could be confused, or cannot work, are reported where they are defined', () {
    List<(int?, String)> issues(String lingo) => [
      for (final i in _library(lingo: 'lingo:\n$lingo').issues)
        if (i.file == 'lingo.yaml') (i.line, i.message),
    ];
    expect(issues('  double threes: add <inst> on 2').single.$2, contains('can\'t start with "double"'));
    expect(issues('  Accents: add <inst> on 2').single.$2, contains('can\'t start with "accents"'));
    expect(issues('  "a, b": add <inst> on 2').single.$2, contains('can\'t have'));
    expect(issues('  threes: add <inst> on 2\n  THREES: add <inst> on 3').single, (
      3,
      '"THREES" is already defined in lingo.yaml, line 2',
    ));
    expect(issues('  threes: |\n    add <inst> on 2\n    add <inst> om 3').single.$1, 4);
    expect(issues('  threes:\n    - add <inst> on 2').single.$2, contains('must be text'));
    expect(
      _library(lingo: 'lingo: var 2').issues.map((i) => i.message),
      contains('"lingo" must be a map of name: changes'),
    );
  });

  test('a name can use the names above it, and no others', () {
    Library withLingo(String text) => _library(lingo: 'lingo:\n$text');
    final built = withLingo(
      '  threes: add <inst> on 1 of every 3/16\n'
      '  slow threes: |\n    tempo 60\n    threes on <inst>\n'
      '  slower: |\n    slow threes on <inst>\n    tempo 50\n',
    );
    expect(built.issues.where((i) => i.file == 'lingo.yaml'), isEmpty);
    expect(built.lingo.writtenOut('slower on rd'), 'tempo 60\nadd rd on 1 of every 3/16\ntempo 50');
    final beat = built.exercise('beats/rock')!;
    expect(ExerciseVersion(beat, custom: 'slower on rd').music, music('add rd on 1 of every 3/16'));

    // Itself, or one that comes later, isn't known yet: nothing can go around in circles.
    for (final circular in ['  loop: loop on <inst>\n', '  one: two on <inst>\n  two: one on <inst>\n']) {
      final broken = withLingo(circular);
      expect(broken.issues.where((i) => i.file == 'lingo.yaml').first.message, contains('unknown change'));
      expect(broken.exercise('beats/rock')!.checkCustom('${broken.lingo.terms.first.name} on rd').error, isNotNull);
    }
    // The blank only means something in a definition.
    expect(beat.checkCustom('threes on <inst>').error!.message, contains('needs an instrument'));
  });

  test('homework uses names, and its tempo can come from one', () {
    final lib = _library(
      homework: '''
homework:
  - items:
      - exercise: beats/rock
        start: var 2 on hf
        variations:
          - var 2 on rd
          - slow sixes on bd
''',
    );
    expect(lib.validate(), isEmpty);
    final items = lib.homework.single.items;
    expect(items.map((i) => i.versionSummary.single), ['var 2 on rd', 'slow sixes on bd']);
    expect(items.map((i) => i.practiceTempo), [null, 60]);
  });

  test('names are suggested as a whole, then their instrument', () {
    List<Completion> after(String line) => completionsFor(line, playing: {'ride'}, lingo: library.lingo);
    List<String> texts(String line) => [for (final c in after(line)) c.text];
    expect(texts(''), containsAll(['var 2', 'add']));
    expect(texts('var'), ['var 2', 'var 2 open']);
    expect(after('  1/8 off acc').single, (
      text: '1/8 off accented a',
      start: 2,
      hint: 'add -, ghost <inst>, -, accent <inst> in turn on every 1/16',
    ));
    expect(texts('var 2 '), ['var 2 open', 'on']);
    expect(texts('var 2 on ').first, 'rd');
    expect(texts('var 2 on rd '), isEmpty);
    expect(texts('add '), isNot(contains('var 2')));
  });

  test('a name without <inst> is used on its own', () {
    final lib = _library(
      lingo: '''
lingo:
  hihat threes: |
    remove hh
    add hh, open hh, hf in turn on every 1/32
  three bar hihat threes: |
    repeat 3
    hihat threes
''',
    );
    expect(lib.issues.where((i) => i.file == 'lingo.yaml'), isEmpty);
    final beat = lib.exercise('beats/rock')!;
    expect(
      ExerciseVersion(beat, custom: 'three bar hihat threes').music,
      music('repeat 3\nremove hh\nadd hh, open hh, hf in turn on every 1/32'),
    );
    expect(lib.lingo.usesIn('three bar hihat threes # comment').single.instrument, isNull);
    expect(beat.checkCustom('hihat threes on rd').error!.message, contains('takes nothing after it'));
    expect(completionsFor('hihat threes ', lingo: lib.lingo), isEmpty);
  });

  test('a name has its own color, and the rest of the line its usual ones', () {
    final scheme = ColorScheme.fromSeed(seedColor: Colors.indigo);
    Map<String?, Color?> colors(TextSpan span) => {
      for (final s in span.children!.cast<TextSpan>()) s.text: s.style?.color,
    };
    final c = colors(highlightVariation(' 1/8 off accented a on rd', scheme, lingo: library.lingo));
    expect(c['1/8 off accented a'], Accents.of(scheme).term);
    expect(c['on'], scheme.onSurfaceVariant);
    expect(c['rd'], scheme.tertiary);
    expect(colors(highlightVariation('add rd on 2', scheme, lingo: library.lingo))['add'], scheme.primary);
  });

  testWidgets('a lesson shows what its names stand for, and is found by it', (tester) async {
    final source = LibrarySource.fixed(
      _library(
        homework: '''
homework:
  - items:
      - exercise: beats/rock
        variations: [var 2 on rd]
  - items:
      - exercise: beats/slow
''',
      ),
      showcase: false,
    );
    await tester.pumpWidget(DrumexApp(source: source));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('What the names stand for'));
    await tester.pumpAndSettle();
    expect(find.text('add rd on 2, 3, and 4 of every 4/16'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('All homework'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'every 4/16');
    await tester.pumpAndSettle();
    expect(find.textContaining('Lesson 2'), findsOneWidget);
    expect(find.textContaining('Lesson 1'), findsNothing);
  });

  testWidgets('the exercise page shows what custom names stand for and lists them in the reference', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(DrumexApp(source: LibrarySource.fixed(_library(), showcase: false)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beats'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rock'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('What the names stand for'), findsNothing);
    await tester.tap(find.text('Write your own'));
    await tester.pumpAndSettle();
    expect(find.text('Expand'), findsNothing);
    await tester.enterText(find.byType(TextField), 'var 2 on rd');
    await tester.pumpAndSettle();
    expect(find.text('Expand'), findsOneWidget);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('What the names stand for'));
    await tester.pumpAndSettle();
    expect(find.text('add rd on 2, 3, and 4 of every 4/16'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Your changes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expand'));
    await tester.pumpAndSettle();
    expect(find.text('add rd on 2, 3, and 4 of every 4/16'), findsOneWidget);
    expect(find.text('Contract'), findsOneWidget);
    await tester.tap(find.text('Contract'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(TextField), matching: find.text('var 2 on rd')), findsOneWidget);
    expect(find.text('Expand'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.f1);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Writing changes'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'Your own names'));
    await tester.pumpAndSettle();
    expect(find.text('var 2 on sn').hitTestable(), findsOneWidget);
  });
}
