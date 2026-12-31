import 'package:material_ui/material_ui.dart';

import '../audio/metronome.dart';
import '../library/library.dart';
import '../library/library_source.dart';
import '../library/variation.dart';
import '../library/version.dart';
import '../practice_log.dart';
import 'common.dart';
import 'homework_editor.dart';
import 'library_page.dart';
import 'lingo.dart';
import 'shortcuts.dart';
import 'variation_highlight.dart';

/// The versions of every entry of a lesson, page by page.
Iterable<List<AssignmentItem>> entriesOf(List<AssignmentItem> items) {
  final entries = <(int, String, int?), List<AssignmentItem>>{};
  for (final item in items) {
    (entries[(item.entry, item.exerciseId, item.item)] ??= []).add(item);
  }
  return entries.values;
}

/// One lesson: each exercise once, with its versions under it.
class AssignmentCard extends StatelessWidget {
  final Assignment assignment;
  final ClickSound clickSound;
  final bool expanded;

  const AssignmentCard({super.key, required this.assignment, required this.clickSound, this.expanded = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = assignment;
    final dates = [
      if (a.date != null) 'Given ${shortDate(a.date!)}',
      if (a.due != null) 'due ${shortDate(a.due!)}',
    ].join(', ');
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: expanded ? theme.colorScheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              title: Text(a.title, style: theme.textTheme.titleMedium),
              trailing: LessonMenu.of(context, a, clickSound),
              subtitle: dates.isEmpty && a.notes == null
                  ? null
                  : Text([if (dates.isNotEmpty) dates, ?a.notes].join('\n')),
            ),
            for (final versions in entriesOf(a.items)) EntryView(versions, clickSound: clickSound),
          ],
        ),
      ),
    );
  }
}

/// One entry of a lesson: the exercise and its setup, then each version to play.
class EntryView extends StatelessWidget {
  final List<AssignmentItem> versions;
  final ClickSound clickSound;

  /// Off where everything is about the same exercise.
  final bool named;

  const EntryView(this.versions, {super.key, required this.clickSound, this.named = true});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final log = PracticeScope.of(context);
    final first = versions.first;
    final exercise = first.exercise;
    final page = exercise?.collection.pages[exercise.page];
    final number = first.item == null ? null : 'No. ${first.item}';
    // One tempo for the entry, or each version with its own.
    final tempos = {for (final v in versions) v.practiceTempo};
    final tempo = tempos.length == 1 ? tempos.single : null;
    final heading = named
        ? [exercise?.titleWithBook ?? '${first.exerciseId} (missing)', ?number].join(', ')
        : [?page, ?number].join(', ');
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    if (named && exercise?.collection.isSource == true) BookDot(exercise!.collection),
                    Expanded(
                      child: Text(heading, style: named ? theme.textTheme.titleSmall : theme.textTheme.bodySmall),
                    ),
                    LingoButton([
                      for (final v in versions)
                        for (final c in v.changes) c.source,
                    ]),
                    if (tempo != null) TempoBadge(tempo),
                    if (named && exercise?.pad == true) const PadBadge(),
                  ],
                ),
                if (named && page != null) Text(page, style: theme.textTheme.bodySmall),
                if (first.note != null) Text(first.note!, style: theme.textTheme.bodySmall),
                if (first.start case final start?)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text.rich(
                      highlightVariation(start.source.trim(), theme.colorScheme, lingo: lingoOf(context)),
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.4),
                    ),
                  ),
              ],
            ),
          ),
          for (final (i, version) in versions.indexed)
            if (!version.handsSwapped)
              _version(
                context,
                version,
                versions.elementAtOrNull(i + 1),
                log,
                tempo: tempos.length == 1 ? null : version.practiceTempo,
              ),
        ],
      ),
    );
  }

  /// One version to play; [next] is the same with the hands swapped, if it is that. [tempo] is its own,
  /// when it isn't that of the whole entry.
  Widget _version(
    BuildContext context,
    AssignmentItem item,
    AssignmentItem? next,
    PracticeLog? log, {
    required double? tempo,
  }) {
    final swapped = next?.handsSwapped == true ? next : null;
    final last = _last(item, log);
    final lastSwapped = swapped == null ? null : _last(swapped, log);
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      leading: const Icon(Icons.play_circle_outline),
      enabled: item.exercise != null,
      title: _versionTitle(context, item),
      subtitle: last == null && tempo == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [if (tempo != null) TempoBadge(tempo), if (last != null) Text('Last: $last bpm')],
              ),
            ),
      trailing: swapped == null
          ? null
          : TextButton.icon(
              icon: const Icon(Icons.swap_horiz, size: 18),
              label: Text(lastSwapped == null ? 'Swapped' : 'Swapped, last: $lastSwapped'),
              onPressed: swapped.exercise == null ? null : () => _open(context, swapped),
            ),
      onTap: item.exercise == null ? null : () => _open(context, item),
    );
  }

  Widget _versionTitle(BuildContext context, AssignmentItem item) {
    final scheme = Theme.of(context).colorScheme;
    final parts = <Widget>[
      if (item.variations.isNotEmpty) Text(item.variations.join(' + ')),
      for (final c in item.versionChanges)
        c.isWritten
            ? Text.rich(
                highlightVariation(c.source.trim(), scheme, lingo: lingoOf(context)),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.4),
              )
            : Text(c.name),
    ];
    if (parts.isEmpty) return Text(item.start == null ? 'As written' : 'Basic version');
    if (parts.length == 1) return parts.single;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: parts);
  }

  int? _last(AssignmentItem item, PracticeLog? log) => switch (item.version) {
    null => null,
    final version => log?.last(version)?.bpm,
  };

  void _open(BuildContext context, AssignmentItem item) => openExercise(
    context,
    item.exercise!,
    clickSound,
    variations: item.variationDefs,
    custom: item.custom,
    tempo: item.tempo,
    note: item.note,
    item: item.item,
  );
}

/// One entry of a lesson, with what the homework page needs to find it.
class _Entry {
  final Assignment lesson;

  /// Counted from the oldest lesson, so that it stays the same when a new one is added.
  final int number;
  final List<AssignmentItem> versions;

  /// Everything a search looks in, in lower case.
  final String text;

  _Entry(this.lesson, this.number, this.versions) : text = _textOf(lesson, versions);

  Exercise? get exercise => versions.first.exercise;

  static String _textOf(Assignment lesson, List<AssignmentItem> versions) {
    final first = versions.first;
    final exercise = first.exercise;
    return [
      if (lesson.isTitled) lesson.title,
      ?lesson.notes,
      first.exerciseId,
      ?exercise?.title,
      ?exercise?.titleWithBook,
      ?exercise?.collection.title,
      ?exercise?.collection.author,
      ?first.note,
      for (final v in versions) ...[
        ...v.summary,
        // Found by what a name stands for as well.
        if (exercise != null)
          for (final c in v.changes)
            for (final use in exercise.collection.library.lingo.usesIn(c.source)) use.term.on(use.instrument),
      ],
    ].join(' ').toLowerCase();
  }
}

/// What is typed in the search: words that all have to be there, and "lesson 12" or "#12".
class _Query {
  static final _lesson = RegExp(r'(?:\blesson\s*|#)(\d+)');
  static final _number = RegExp(r'^\d+$');

  final int? lesson;
  final List<Pattern> _words;

  _Query._(this.lesson, this._words);

  factory _Query(String typed) {
    final text = typed.toLowerCase();
    return _Query._(int.tryParse(_lesson.firstMatch(text)?[1] ?? ''), [
      for (final word in text.replaceAll(_lesson, ' ').split(RegExp(r'\s+')))
        // A number is a page or a tempo: "3" isn't in "13" or "1/3".
        if (word.isNotEmpty) _number.hasMatch(word) ? RegExp('(?<![\\d/])$word(?![\\d/])') : word,
    ]);
  }

  bool get isEmpty => lesson == null && _words.isEmpty;

  bool matches(_Entry e) => (lesson == null || e.number == lesson) && _words.every(e.text.contains);
}

/// Every homework lesson, newest first, or every page that was given with the lessons it was in.
/// Made for years of lessons: a lesson is a line until it is opened, and a search shows only what
/// it found. With [exercise], shows only what was given on it.
class HomeworkPage extends StatefulWidget {
  final ClickSound clickSound;
  final Exercise? exercise;

  const HomeworkPage({super.key, required this.clickSound, this.exercise});

  static Route<void> route({required ClickSound clickSound, Exercise? exercise}) => MaterialPageRoute(
    builder: (_) => HomeworkPage(clickSound: clickSound, exercise: exercise),
  );

  @override
  State<HomeworkPage> createState() => _HomeworkPageState();
}

class _HomeworkPageState extends State<HomeworkPage> {
  final _search = TextEditingController();
  Collection? _book;
  bool _byPage = false;

  Library? _library;
  List<_Entry> _all = const [];
  Set<Collection> _books = const {};

  /// Reads the homework again whenever the library changes, like after a lesson is edited.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final library = LibraryScope.of(context)?.library;
    if (library == null || identical(library, _library)) return;
    _library = library;
    final homework = library.homework;
    _all = [
      for (final (i, lesson) in homework.indexed)
        for (final versions in entriesOf(lesson.items))
          if (widget.exercise == null || versions.first.exerciseId == widget.exercise!.fullId)
            _Entry(lesson, homework.length - i, versions),
    ];
    _books = {for (final e in _all) ?e.exercise?.collection};
    _book = _books.where((b) => b.id == _book?.id).firstOrNull;
  }

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _Query(_search.text);
    final found = [
      for (final e in _all)
        if ((_book == null || e.exercise?.collection == _book) && query.matches(e)) e,
    ];
    final exercise = widget.exercise;
    return GoBackOnEscape(
      child: Scaffold(
        appBar: AppBar(
          // Room for the title next to the switch on a phone.
          titleSpacing: MediaQuery.sizeOf(context).width < 600 ? 0 : null,
          title: Text(exercise?.titleWithBook ?? 'Homework'),
          actions: [
            if (exercise == null)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SegmentedButton<bool>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  segments: const [
                    ButtonSegment(value: false, label: Text('Lessons')),
                    ButtonSegment(value: true, label: Text('Pages')),
                  ],
                  selected: {_byPage},
                  onSelectionChanged: (s) => setState(() => _byPage = s.single),
                ),
              ),
            if (exercise == null) AddHomeworkButton(clickSound: widget.clickSound),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: TextField(
                controller: _search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: exercise == null ? 'Search books, pages, changes, lesson 12' : 'Search changes',
                  isDense: true,
                  border: const OutlineInputBorder(),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(icon: const Icon(Icons.clear), onPressed: _search.clear),
                ),
              ),
            ),
            if (_books.length > 1) _bookFilter(),
            Expanded(
              child: found.isEmpty
                  ? const Center(child: Text('No homework matches'))
                  : _byPage
                  ? _pageList(found)
                  : _lessonList(found, open: !query.isEmpty || exercise != null),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bookFilter() => SizedBox(
    height: 44,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        for (final book in [null, ..._books])
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: FilterChip(
              avatar: book?.isSource == true ? BookDot(book) : null,
              label: Text(book?.title ?? 'All'),
              selected: _book == book,
              onSelected: (_) => setState(() => _book = _book == book ? null : book),
            ),
          ),
      ],
    ),
  );

  /// The lessons with [found] entries: a line each, or with what was found in them when [open].
  Widget _lessonList(List<_Entry> found, {required bool open}) {
    final lessons = <int, List<_Entry>>{};
    for (final e in found) {
      (lessons[e.number] ??= []).add(e);
    }
    final list = lessons.values.toList();
    return ListView.builder(
      // A list of its own for each way to show it, so each keeps its place.
      key: PageStorageKey(open ? 'found' : 'lessons'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: list.length,
      itemBuilder: (context, i) => open ? _foundIn(context, list[i]) : _lesson(context, list[i]),
    );
  }

  static String? _about(Assignment lesson) {
    final lines = [if (lesson.date != null) 'Given ${shortDate(lesson.date!, withYear: true)}', ?lesson.notes];
    return lines.isEmpty ? null : lines.join('\n');
  }

  /// The first version of each entry on one line, without repeating what several start with.
  static TextSpan _changesOf(List<_Entry> entries, ColorScheme scheme, Lingo? lingo) {
    final firsts = {for (final e in entries) e.versions.first.summary.join('; '): e.versions.first}..remove('');
    return TextSpan(
      children: [
        for (final (i, item) in firsts.values.indexed) ...[
          if (i > 0) const TextSpan(text: ' · '),
          for (final (j, span) in [
            if (item.variations.isNotEmpty) TextSpan(text: item.variations.join(' + ')),
            for (final c in item.changes)
              c.isWritten ? highlightOnOneLine(c.source, scheme, lingo: lingo) : TextSpan(text: c.name),
          ].indexed) ...[if (j > 0) const TextSpan(text: '; '), span],
        ],
      ],
    );
  }

  Widget _lesson(BuildContext context, List<_Entry> entries) {
    final theme = Theme.of(context);
    final _Entry(:lesson, :number) = entries.first;
    return ExpansionTile(
      key: PageStorageKey(number),
      leading: SizedBox(
        width: 36,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text('$number', style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.primary)),
            Wrap(
              spacing: 3,
              runSpacing: 3,
              children: [
                for (final book in {for (final e in entries) ?e.exercise?.collection}) BookDot(book),
              ],
            ),
          ],
        ),
      ),
      title: Text(lesson.title, maxLines: 3, overflow: TextOverflow.ellipsis),
      subtitle: switch (_about(lesson)) {
        final about? => Text(about, maxLines: 1, overflow: TextOverflow.ellipsis),
        null => Text.rich(
          _changesOf(entries, theme.colorScheme, lingoOf(context)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      },
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in entries) EntryView(e.versions, clickSound: widget.clickSound),
        if (LessonMenu.of(context, lesson, widget.clickSound) case final menu?)
          Align(alignment: Alignment.centerRight, child: menu),
      ],
    );
  }

  Widget _foundIn(BuildContext context, List<_Entry> entries) {
    final _Entry(:lesson, :number) = entries.first;
    final about = _about(lesson);
    final single = widget.exercise != null;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(single ? 'Lesson $number' : 'Lesson $number · ${lesson.title}'),
            subtitle: about == null ? null : Text(about),
            trailing: LessonMenu.of(context, lesson, widget.clickSound),
          ),
          for (final e in entries) EntryView(e.versions, clickSound: widget.clickSound, named: !single),
        ],
      ),
    );
  }

  /// The pages in [found], book by book, each opening everything that was given on it.
  Widget _pageList(List<_Entry> found) {
    final books = <Collection?, Map<String, List<_Entry>>>{};
    for (final e in found) {
      final book = books[e.exercise?.collection] ??= {};
      (book[e.versions.first.exerciseId] ??= []).add(e);
    }
    final rows = <Widget Function(BuildContext)>[
      for (final MapEntry(key: book, value: pages) in books.entries) ...[
        (context) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Row(
            spacing: 8,
            children: [
              if (book?.isSource == true) BookDot(book),
              Expanded(child: Text(book?.title ?? 'Missing', style: Theme.of(context).textTheme.titleMedium)),
            ],
          ),
        ),
        for (final entries in pages.values.toList()..sort(_byPageNumber)) (_) => _page(entries),
      ],
    ];
    return ListView.builder(
      key: const PageStorageKey('pages'),
      padding: const EdgeInsets.only(bottom: 8),
      itemCount: rows.length,
      itemBuilder: (context, i) => rows[i](context),
    );
  }

  static int _byPageNumber(List<_Entry> a, List<_Entry> b) =>
      (a.first.exercise?.page ?? 0).compareTo(b.first.exercise?.page ?? 0);

  Widget _page(List<_Entry> entries) {
    final exercise = entries.first.exercise;
    final lessons = {for (final e in entries) e.number};
    return ListTile(
      title: Text(exercise?.title ?? entries.first.versions.first.exerciseId),
      subtitle: Text(
        lessons.length == 1
            ? 'In lesson ${lessons.single}'
            : 'In ${lessons.length} lessons, last in lesson ${lessons.first}',
      ),
      trailing: const Icon(Icons.chevron_right),
      enabled: exercise != null,
      onTap: () => Navigator.of(context).push(HomeworkPage.route(clickSound: widget.clickSound, exercise: exercise)),
    );
  }
}

/// On an exercise that was given as homework: opens everything that was given on it.
class HomeworkLink extends StatelessWidget {
  final Exercise exercise;
  final ClickSound clickSound;

  const HomeworkLink({super.key, required this.exercise, required this.clickSound});

  @override
  Widget build(BuildContext context) {
    final homework = exercise.collection.library.homework;
    final count = homework.where((a) => a.items.any((i) => i.exerciseId == exercise.fullId)).length;
    if (count == 0) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        icon: const Icon(Icons.assignment_outlined, size: 18),
        label: Text(count == 1 ? 'In 1 homework lesson' : 'In $count homework lessons'),
        onPressed: () => Navigator.of(context).push(HomeworkPage.route(clickSound: clickSound, exercise: exercise)),
      ),
    );
  }
}

/// Opens the form for a new lesson; nothing where it couldn't be saved.
class AddHomeworkButton extends StatelessWidget {
  final ClickSound clickSound;

  const AddHomeworkButton({super.key, required this.clickSound});

  @override
  Widget build(BuildContext context) => LibraryScope.of(context)?.user == null
      ? const SizedBox.shrink()
      : IconButton(
          tooltip: 'Add homework',
          icon: const Icon(Icons.add),
          onPressed: () => LessonEditor.open(context, clickSound: clickSound),
        );
}
