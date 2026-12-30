import 'package:drumex/library/library.dart';
import 'package:drumex/library/library_source.dart';
import 'package:drumex/library/user_library.dart';
import 'package:drumex/main.dart';
import 'package:drumex/ui/homework_editor.dart';
import 'package:drumex/ui/homework_page.dart';
import 'package:drumex/ui/variation_editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _files = {
  'book.yaml': '''
source: The Book
pages:
  1: |
    sn | x.x.x.x. |
  2: |
    sn | xxxxxxxx |
  4: |
    bd | x...x... |
''',
  'beats.yaml': '''
collection: Beats
exercises:
  - id: rock
    title: Rock
    tab: |
      hh | xxxxxxxx |
      sn | ..x...x. |
    variations:
      - name: Loud
        do: accent sn
''',
  'homework.yaml': '''
homework:
  - items:
      - exercise: book/1
        swap-hands: true
''',
};

Future<LibrarySource> _source({Map<String, String> files = _files}) async {
  final source = LibrarySource.withFiles(() async => files, showcase: false, user: UserLibrary());
  await source.load();
  return source;
}

SavedLesson _lesson(String id, {bool older = false, DateTime? date}) => SavedLesson(
  id: id,
  title: id,
  older: older,
  date: date,
  entries: const [SavedEntry(exercise: 'book/2')],
);

void main() {
  group('saved lessons', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('join the homework with everything in them, and are remembered', () async {
      final source = await _source();
      source.user!.saveLesson(
        SavedLesson(
          id: source.user!.newLessonId(),
          title: 'Week "1": #2',
          date: DateTime(2020, 3, 9),
          notes: 'Slowly\n- and evenly',
          entries: const [
            SavedEntry(
              exercise: 'book/1-2, 4',
              start: '  accent sn on 1\n# why\nadd bd on 1',
              versions: [
                (name: null, changes: ''),
                (name: null, changes: 'Loud'),
                (name: null, changes: 'ghost sn on 2\nswing'),
                (name: 'My: name', changes: 'swing'),
              ],
              tempo: 65,
              swapHands: true,
              note: 'Relax: always',
            ),
            SavedEntry(exercise: 'beats/rock'),
          ],
        ),
      );
      void check(Library library) {
        expect(library.issues, isEmpty);
        // Dated, so before the undated one.
        final lesson = library.homework.first;
        expect(
          (lesson.title, lesson.date, lesson.notes),
          ('Week "1": #2', DateTime(2020, 3, 9), 'Slowly\n- and evenly'),
        );
        expect(lesson.items, hasLength(3 * 4 * 2 + 1));
        final [basic, _, loud, _, ghost, swapped, named, ...] = lesson.items;
        expect((basic.exerciseId, basic.tempo, basic.note), ('book/1', 65, 'Relax: always'));
        expect(basic.custom, '  accent sn on 1\n# why\nadd bd on 1');
        // Never taken for the name of a variation.
        expect(loud.versionSummary, ['Loud']);
        expect((ghost.versionSummary.single, ghost.handsSwapped), ('ghost sn on 2; swing', false));
        expect(swapped.handsSwapped, isTrue);
        expect(named.versionSummary, ['My: name']);
      }

      check(source.library!);
      check((await _source()).library!);
      // The exported file next to what the app keeps: each lesson once.
      final both = {..._files, 'export.yaml': source.user!.toYaml(), UserLibrary.fileName: source.user!.toYaml()};
      expect(Library.parse(both, showcase: false).homework, hasLength(2));
    });

    test('are the newest or the oldest, and move past the others', () async {
      final source = await _source();
      final user = source.user!;
      List<String> titles() => [for (final a in source.library!.homework) a.title];
      user
        ..saveLesson(_lesson('b'))
        ..saveLesson(_lesson('a'))
        ..saveLesson(_lesson('y', older: true))
        ..saveLesson(_lesson('z', older: true));
      const file = 'The Book p. 1';
      expect(titles(), ['a', 'b', file, 'y', 'z']);
      user.moveLesson('a', other: 'b');
      expect(titles(), ['b', 'a', file, 'y', 'z']);
      user.moveLesson('a');
      expect(titles(), ['b', file, 'a', 'y', 'z']);
      user.moveLesson('a');
      expect(titles(), ['b', 'a', file, 'y', 'z']);
      user.saveLesson(_lesson('y', older: true, date: DateTime(2026)));
      expect(titles(), ['y', 'b', 'a', file, 'z']);
      user.deleteLesson('y');
      expect(titles(), ['b', 'a', file, 'z']);
      // Without lessons from files, neighbors are on different sides of where they would be.
      final alone = await _source(files: {'book.yaml': _files['book.yaml']!});
      alone.user!.moveLesson('a', other: 'z');
      expect([for (final a in alone.library!.homework) a.title], ['b', 'z', 'a']);
    });
  });

  group('the editor', () {
    Future<LibrarySource> pumpApp(WidgetTester tester, {Size size = const Size(1200, 1000)}) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final source = (await tester.runAsync(_source))!;
      await tester.pumpWidget(DrumexApp(source: source));
      await tester.pumpAndSettle();
      return source;
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> type(WidgetTester tester, String label, String text) async {
      await tester.enterText(find.widgetWithText(TextField, label), text);
      await tester.pumpAndSettle();
    }

    Future<void> change(WidgetTester tester, String text) async {
      await tester.enterText(find.descendant(of: find.byType(VariationEditor), matching: find.byType(TextField)), text);
      await tester.pumpAndSettle();
      await tap(tester, find.text('Apply'));
    }

    bool enabled(WidgetTester tester, String label) =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, label)).onPressed != null;

    for (final size in [const Size(1200, 1000), const Size(400, 900)]) {
      testWidgets('writes a lesson, ${size.width.round()} wide', (tester) async {
        final source = await pumpApp(tester, size: size);
        await tap(tester, find.byTooltip('Add homework'));
        expect(enabled(tester, 'Save'), isFalse);
        await tap(tester, find.text('Add an exercise'));

        // The book of the latest homework, with the hands swapped as they were there.
        expect(find.text('First pick what to play.'), findsOneWidget);
        await type(tester, 'Pages', '1, 3');
        expect(find.text('book has no page 3'), findsOneWidget);
        expect(enabled(tester, 'Done'), isFalse);
        await type(tester, 'Pages', 'one');
        expect(find.text('Page numbers, like 13, 15-17'), findsOneWidget);
        await type(tester, 'Pages', '1–2');
        await type(tester, 'Tempo', '65');
        await tap(tester, find.widgetWithText(TextButton, 'Add'));
        await change(tester, 'add bd on 1');
        await tap(tester, find.text('Add a version'));
        await change(tester, 'accent sn on 2');
        expect(find.text('Also with only the setup'), findsOneWidget);
        expect(find.byType(EntryView), findsNWidgets(2));
        expect(enabled(tester, 'Done'), isTrue);
        await tap(tester, find.text('Done'));
        expect(find.byType(EntryView), findsNWidgets(2));
        await tap(tester, find.text('Save'));

        final entry = source.user!.lessons.single.entries.single;
        expect((entry.exercise, entry.tempo, entry.swapHands, entry.start), ('book/1-2', 65, true, 'add bd on 1'));
        expect(entry.versions, [(name: null, changes: ''), (name: null, changes: 'accent sn on 2')]);
        expect(find.text('The Book p. 1, 2'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a collection offers its exercises and their variations', (tester) async {
      final source = await pumpApp(tester);
      await tap(tester, find.byTooltip('Add homework'));
      await tap(tester, find.text('Add an exercise'));
      await tap(tester, find.byType(DropdownMenu<Collection>));
      await tap(tester, find.text('Beats').last);
      await tap(tester, find.byType(DropdownMenu<Exercise>));
      await tap(tester, find.text('Rock').last);
      await tap(tester, find.text('Pick a variation'));
      await tap(tester, find.text('Loud').last);
      await tap(tester, find.text('Also as written'));
      await tap(tester, find.text('Done'));
      await tap(tester, find.text('Oldest lesson'));
      await tap(tester, find.text('Save'));
      expect(source.library!.homework.last.items.single.versionSummary, ['Loud']);
      expect(source.user!.lessons.single.older, isTrue);
    });

    testWidgets('a lesson is edited, moved and deleted on the homework page', (tester) async {
      final source = await pumpApp(tester);
      source.user!
        ..saveLesson(_lesson('First'))
        ..saveLesson(_lesson('Second'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('All homework (3)'));
      await tap(tester, find.text('Second'));
      final menu = find.byTooltip('Edit, move or delete the lesson');
      await tap(tester, menu);
      expect(find.text('Move up (newer)'), findsNothing);
      await tap(tester, find.text('Edit lesson'));
      await type(tester, 'Title', 'Renamed');
      await tap(tester, find.byType(BackButton));
      await tap(tester, find.text('Keep editing'));
      await tap(tester, find.text('Save'));
      expect(find.byType(LessonEditor), findsNothing);
      expect(find.text('Renamed'), findsOneWidget);

      await tap(tester, menu);
      await tap(tester, find.text('Move down (older)'));
      expect(source.library!.homework.map((a) => a.title), ['First', 'Renamed', 'The Book p. 1']);
      await tester.enterText(find.byType(TextField), 'renamed');
      await tester.pumpAndSettle();
      await tap(tester, menu);
      await tap(tester, find.text('Delete lesson'));
      await tap(tester, find.text('Delete'));
      expect(find.text('No homework matches'), findsOneWidget);
      expect(source.user!.lessons.single.title, 'First');
      expect(tester.takeException(), isNull);
    });
  });
}
