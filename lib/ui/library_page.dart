import 'package:material_ui/material_ui.dart';

import '../library/library.dart';
import '../library/library_source.dart';
import '../library/user_library.dart';
import '../audio/metronome.dart';
import '../practice_log.dart';
import 'common.dart';
import 'exercise_page.dart';
import 'help_page.dart';
import 'my_exercises.dart';
import 'shortcuts.dart';

void openExercise(
  BuildContext context,
  Exercise exercise,
  ClickSound clickSound, {
  List<VariationDef> variations = const [],
  String? custom,
  double? tempo,
  String? note,
  int? item,
}) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ExercisePage(
        exercise: exercise,
        clickSound: clickSound,
        initialVariations: variations,
        initialCustom: custom,
        tempo: tempo,
        note: note,
        initialItem: item,
      ),
    ),
  );
}

/// Home: homework, then collections by category; search across every exercise.
class LibraryPage extends StatefulWidget {
  final Library library;
  final ClickSound clickSound;

  /// An exercise id to open right away, with variation names to apply.
  final String? openAtLaunch;
  final List<String> variationsAtLaunch;

  const LibraryPage({
    super.key,
    required this.library,
    this.clickSound = const SilentClickSound(),
    this.openAtLaunch,
    this.variationsAtLaunch = const [],
  });

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  bool _searching = false;
  List<LibraryIssue> _issues = const [];

  Library get _lib => widget.library;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    _check();
    final open = widget.openAtLaunch == null ? null : _lib.exercise(widget.openAtLaunch!);
    if (open != null) {
      final names = widget.variationsAtLaunch.map((n) => n.toLowerCase()).toList();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        openExercise(
          context,
          open,
          widget.clickSound,
          variations: [for (final n in names) ...open.variations.where((v) => v.name.toLowerCase() == n)],
        );
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final issues = await _lib.validateGradually(() => mounted);
    if (issues != null && issues.isNotEmpty && mounted) setState(() => _issues = issues);
  }

  List<Exercise> _results(String query) {
    final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return [
      for (final e in _lib.exercises)
        if (words.every(
          (w) => [
            e.title,
            e.description ?? '',
            e.collection.title,
            ...e.tags,
            if (e.level != null) levelNames[e.level] ?? '',
          ].any((s) => s.toLowerCase().contains(w)),
        ))
          e,
    ];
  }

  void _openSearch() {
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _searchFocus.requestFocus());
  }

  void _closeSearch() => setState(() {
    _searching = false;
    _search.clear();
  });

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim();
    final source = LibraryScope.of(context);
    return ShortcutKeys(
      autofocus: true,
      bindings: {
        Shortcut.search: (_) => _openSearch(),
        Shortcut.closeSearch: _searching ? (_) => _closeSearch() : null,
        Shortcut.chooseFolder: source != null && source.canPickFolder ? (_) => source.pickFolder() : null,
        Shortcut.reloadLibrary: source?.folder != null ? (_) => source!.reload() : null,
      },
      child: _scaffold(context, query),
    );
  }

  Widget _scaffold(BuildContext context, String query) {
    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _search,
                focusNode: _searchFocus,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Search exercises, tags, levels', border: InputBorder.none),
              )
            : const Text('DrumEx'),
        actions: [
          IconButton(
            tooltip: _searching ? 'Close search (Esc)' : 'Search (${Shortcut.search.keys})',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: _searching ? _closeSearch : _openSearch,
          ),
          if (_issues.isNotEmpty)
            IconButton(
              tooltip: '${_issues.length} problems in the library files',
              icon: Badge(label: Text('${_issues.length}'), child: const Icon(Icons.report_problem_outlined)),
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProblemsPage(issues: _issues))),
            ),
          if (LibraryScope.of(context)?.user case final user?) MyExercisesButton(user: user),
          if (LibraryScope.of(context) case final source? when source.canPickFolder)
            LibraryFolderButton(source: source),
          const ThemeButton(),
          const HelpButton(),
        ],
      ),
      body: query.isNotEmpty ? _searchResults(query) : _home(context),
    );
  }

  Widget _searchResults(String query) {
    final results = _results(query);
    if (results.isEmpty) return const Center(child: Text('No exercises match'));
    return ListView(
      children: [
        for (final e in results) ExerciseTile(exercise: e, showCollection: true, clickSound: widget.clickSound),
      ],
    );
  }

  Widget _home(BuildContext context) {
    final theme = Theme.of(context);
    final homework = _lib.homework;
    final folderError = LibraryScope.of(context)?.folderError;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        if (folderError != null)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            color: theme.colorScheme.errorContainer,
            child: ListTile(
              leading: Icon(Icons.folder_off_outlined, color: theme.colorScheme.onErrorContainer),
              title: Text(folderError, style: TextStyle(color: theme.colorScheme.onErrorContainer)),
            ),
          ),
        if (homework.isNotEmpty) ...[
          _heading(context, 'Homework'),
          _AssignmentCard(assignment: homework.first, clickSound: widget.clickSound, expanded: true),
          if (homework.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ExpansionTile(
                title: Text('Earlier homework (${homework.length - 1})', style: theme.textTheme.titleSmall),
                children: [
                  for (final a in homework.skip(1)) _AssignmentCard(assignment: a, clickSound: widget.clickSound),
                ],
              ),
            ),
        ],
        for (final category in _lib.categories) ...[
          _heading(context, category),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final columns = (constraints.maxWidth / 360).floor().clamp(1, 4);
                final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in _lib.collections.where((c) => c.visible && c.category == category))
                      SizedBox(
                        width: width,
                        child: _CollectionCard(collection: c, clickSound: widget.clickSound),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _CollectionCard extends StatelessWidget {
  final Collection collection;
  final ClickSound clickSound;

  const _CollectionCard({required this.collection, required this.clickSound});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = collection;
    final levels = [for (final e in c.exercises) ?e.level]..sort();
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CollectionPage(collection: c, clickSound: clickSound),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(c.title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                [
                  c.isSource
                      ? '${c.exercises.length} ${c.exercises.length == 1 ? 'page' : 'pages'}'
                      : '${c.exercises.length} exercises',
                  if (c.author != null) c.author!,
                  if (levels.isNotEmpty)
                    levels.first == levels.last
                        ? levelNames[levels.first]!
                        : '${levelNames[levels.first]} to ${levelNames[levels.last]!.toLowerCase()}',
                ].join(' · '),
                style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              if (c.description != null) ...[
                const SizedBox(height: 8),
                Text(c.description!.trim(), maxLines: 3, overflow: TextOverflow.ellipsis),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AssignmentCard extends StatelessWidget {
  final Assignment assignment;
  final ClickSound clickSound;
  final bool expanded;

  const _AssignmentCard({required this.assignment, required this.clickSound, this.expanded = false});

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
              subtitle: Text([if (dates.isNotEmpty) dates, ?a.notes].join('\n')),
            ),
            for (final item in a.items)
              ListTile(
                dense: true,
                leading: const Icon(Icons.play_circle_outline),
                enabled: item.exercise != null,
                trailing: item.exercise?.pad == true ? const PadBadge() : null,
                title: Text(
                  [
                    item.exercise?.title ?? '${item.exerciseId} (missing)',
                    if (item.item != null) 'No. ${item.item}',
                  ].join(', '),
                ),
                subtitle: Text(
                  [
                    if (item.variations.isNotEmpty) item.variations.join(' + '),
                    if (item.custom != null) item.custom!.trim().replaceAll('\n', '; '),
                    if (item.tempo != null) '${item.tempo!.round()} bpm',
                    ?item.note,
                  ].join('\n'),
                ),
                onTap: item.exercise == null
                    ? null
                    : () => openExercise(
                        context,
                        item.exercise!,
                        clickSound,
                        variations: item.variationDefs,
                        custom: item.custom,
                        tempo: item.tempo,
                        note: item.note,
                        item: item.item,
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One collection's exercises, filterable by tag and level.
class CollectionPage extends StatefulWidget {
  final Collection collection;
  final ClickSound clickSound;

  const CollectionPage({super.key, required this.collection, this.clickSound = const SilentClickSound()});

  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  final Set<String> _tags = {};
  int? _level;

  @override
  Widget build(BuildContext context) {
    // The current version of it, after the library was read again.
    final source = LibraryScope.of(context);
    final c = source?.library?.collections.where((c) => c.id == widget.collection.id).firstOrNull ?? widget.collection;
    final user = c.id == UserLibrary.collectionId ? source?.user : null;
    final theme = Theme.of(context);
    final levels = {for (final e in c.exercises) ?e.level}.toList()..sort();
    final tags = c.tags.toList()..sort();
    final shown = [
      for (final e in c.exercises)
        if ((_level == null || e.level == _level) && _tags.every(e.tags.contains)) e,
    ];
    return GoBackOnEscape(
      child: Scaffold(
        appBar: AppBar(
          title: Text(c.title),
          actions: [
            if (user != null) MyExercisesButton(user: user),
            const ThemeButton(),
            const HelpButton(),
          ],
        ),
        body: ListView(
          children: [
            if (c.description != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(c.description!.trim(), style: theme.textTheme.bodyMedium),
              ),
            if (levels.length > 1 || tags.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final l in levels)
                      ChoiceChip(
                        label: Text(levelNames[l] ?? 'Level $l'),
                        selected: _level == l,
                        onSelected: (v) => setState(() => _level = v ? l : null),
                      ),
                    for (final t in tags)
                      FilterChip(
                        label: Text(t),
                        selected: _tags.contains(t),
                        onSelected: (v) => setState(() => v ? _tags.add(t) : _tags.remove(t)),
                      ),
                  ],
                ),
              ),
            if (shown.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: Text('No exercises match the filters')),
              ),
            for (final e in shown) ExerciseTile(exercise: e, clickSound: widget.clickSound),
          ],
        ),
      ),
    );
  }
}

class ExerciseTile extends StatelessWidget {
  final Exercise exercise;
  final ClickSound clickSound;
  final bool showCollection;

  const ExerciseTile({super.key, required this.exercise, required this.clickSound, this.showCollection = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = exercise;
    final last = PracticeScope.of(context)?.latest(e.fullId);
    final details = [
      if (last != null) 'Last practiced ${shortDate(last.day)} at ${last.bpm} bpm',
      if (showCollection) e.collection.title,
      if (e.tempo != null) '${e.tempo!.round()} bpm',
      if (e.hasItems) '${e.items.length} exercises',
      if (e.variations.isNotEmpty) '${e.variations.length} variations',
      if (e.tags.isNotEmpty) e.tags.join(', '),
    ].join(' · ');
    return ListTile(
      title: Row(
        children: [
          Flexible(child: Text(e.title)),
          if (e.level != null) ...[const SizedBox(width: 8), LevelBadge(e.level!)],
          if (e.pad) ...[const SizedBox(width: 6), const PadBadge()],
        ],
      ),
      subtitle: Text(
        [details, if (e.description != null) e.description!.trim().split('\n').join(' ')].join('\n'),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall,
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => openExercise(context, e, clickSound),
    );
  }
}

/// Problems found in the library files, for authors.
class ProblemsPage extends StatelessWidget {
  final List<LibraryIssue> issues;

  const ProblemsPage({super.key, required this.issues});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${issues.length} problems')),
    body: ListView(
      children: [
        for (final i in issues)
          ListTile(
            leading: const Icon(Icons.error_outline),
            title: Text(i.message),
            subtitle: Text(
              '${i.file}${i.line == null ? '' : ', line ${i.line}'}${i.where == null ? '' : ' · ${i.where}'}',
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ),
      ],
    ),
  );
}

/// The library folder: choose one, read it again, or go back to the built-in library.
class LibraryFolderButton extends StatelessWidget {
  final LibrarySource source;

  const LibraryFolderButton({super.key, required this.source});

  @override
  Widget build(BuildContext context) {
    final folder = source.folder;
    final name = folder?.split(RegExp(r'[/\\]')).where((p) => p.isNotEmpty).lastOrNull;
    return PopupMenuButton<String>(
      tooltip: folder == null ? 'Library folder' : 'Library folder: $folder',
      icon: Icon(folder == null ? Icons.folder_outlined : Icons.folder),
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Text(
            folder == null
                ? 'Built-in library only'
                : '$name: ${source.folderFiles.length} ${source.folderFiles.length == 1 ? 'file' : 'files'}',
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'pick',
          child: Text(
            '${folder == null ? 'Choose a library folder…' : 'Choose another folder…'}  (${Shortcut.chooseFolder.keys})',
          ),
        ),
        if (folder != null) ...[
          PopupMenuItem(value: 'reload', child: Text('Read the folder again  (${Shortcut.reloadLibrary.keys})')),
          const PopupMenuItem(value: 'forget', child: Text('Use the built-in library only')),
        ],
      ],
      onSelected: (v) => switch (v) {
        'pick' => source.pickFolder(),
        'reload' => source.reload(),
        'forget' => source.forgetFolder(),
        _ => null,
      },
    );
  }
}
