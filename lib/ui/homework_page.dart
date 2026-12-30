import 'package:material_ui/material_ui.dart';

import '../audio/metronome.dart';
import '../library/library.dart';
import '../practice_log.dart';
import 'common.dart';
import 'library_page.dart';
import 'shortcuts.dart';
import 'variation_highlight.dart';

/// The versions of every entry of a lesson, page by page.
Iterable<List<AssignmentItem>> _entries(List<AssignmentItem> items) {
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
    final log = PracticeScope.of(context);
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
              subtitle: dates.isEmpty && a.notes == null
                  ? null
                  : Text([if (dates.isNotEmpty) dates, ?a.notes].join('\n')),
            ),
            for (final versions in _entries(a.items)) _entry(context, versions, log),
          ],
        ),
      ),
    );
  }

  Widget _entry(BuildContext context, List<AssignmentItem> versions, PracticeLog? log) {
    final theme = Theme.of(context);
    final first = versions.first;
    final exercise = first.exercise;
    final details = [
      ?exercise?.collection.pages[exercise.page],
      if (first.tempo != null) '${first.tempo!.round()} bpm',
    ].join(' · ');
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
                  children: [
                    Expanded(
                      child: Text(
                        [
                          exercise?.titleWithBook ?? '${first.exerciseId} (missing)',
                          if (first.item != null) 'No. ${first.item}',
                        ].join(', '),
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    if (exercise?.pad == true) const PadBadge(),
                  ],
                ),
                if (details.isNotEmpty) Text(details, style: theme.textTheme.bodySmall),
                if (first.note != null) Text(first.note!, style: theme.textTheme.bodySmall),
                if (first.start case final start?)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text.rich(
                      highlightVariation(start.source.trim(), theme.colorScheme),
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.4),
                    ),
                  ),
              ],
            ),
          ),
          for (final (i, version) in versions.indexed)
            if (!version.handsSwapped) _version(context, version, versions.elementAtOrNull(i + 1), log),
        ],
      ),
    );
  }

  /// One version to play; [next] is the same with the hands swapped, if it is that.
  Widget _version(BuildContext context, AssignmentItem item, AssignmentItem? next, PracticeLog? log) {
    final swapped = next?.handsSwapped == true ? next : null;
    final last = _last(item, log);
    final lastSwapped = swapped == null ? null : _last(swapped, log);
    final text = item.versionSummary.join('; ');
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      leading: const Icon(Icons.play_circle_outline),
      enabled: item.exercise != null,
      title: Text(text.isNotEmpty ? text : (item.start == null ? 'As written' : 'Basic version')),
      subtitle: last == null ? null : Text('Last: $last bpm'),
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

  int? _last(AssignmentItem item, PracticeLog? log) =>
      item.exercise == null ? null : log?.last(item.exercise!.fullId, _versionKey(item))?.bpm;

  String _versionKey(AssignmentItem item) => [
    if (item.item != null && item.exercise != null && item.item! <= item.exercise!.items.length)
      item.exercise!.items[item.item! - 1].label,
    for (final v in item.variationDefs) v.name,
    if (item.custom != null && item.custom!.trim().isNotEmpty)
      item.custom!.trim().replaceAll(RegExp(r'\s*\n\s*'), '; '),
  ].join(' · ');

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

/// All homework lessons, searchable and filterable by book/collection.
class HomeworkPage extends StatefulWidget {
  final List<Assignment> homework;
  final ClickSound clickSound;

  const HomeworkPage({super.key, required this.homework, required this.clickSound});

  @override
  State<HomeworkPage> createState() => _HomeworkPageState();
}

class _HomeworkPageState extends State<HomeworkPage> {
  final _search = TextEditingController();
  String? _book;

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

  List<String> get _books {
    final seen = <String>[];
    for (final a in widget.homework) {
      for (final item in a.items) {
        final title = item.exercise?.collection.title;
        if (title != null && !seen.contains(title)) seen.add(title);
      }
    }
    return seen;
  }

  bool _matches(Assignment a, List<String> words) {
    if (_book != null && !a.items.any((i) => i.exercise?.collection.title == _book)) return false;
    if (words.isEmpty) return true;
    final haystack = [
      a.title,
      ?a.notes,
      for (final i in a.items) ...[
        i.exerciseId,
        ?i.exercise?.title,
        ?i.exercise?.titleWithBook,
        ?i.exercise?.collection.title,
        ?i.exercise?.collection.author,
        ...i.summary,
        ?i.note,
      ],
    ].join(' ').toLowerCase();
    return words.every(haystack.contains);
  }

  @override
  Widget build(BuildContext context) {
    final words = _search.text.trim().toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final books = _books;
    final shown = [
      for (final a in widget.homework)
        if (_matches(a, words)) a,
    ];
    return GoBackOnEscape(
      child: Scaffold(
        appBar: AppBar(title: Text('Homework (${widget.homework.length})')),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: TextField(
                controller: _search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: 'Search books, authors, pages, changes',
                  isDense: true,
                  border: const OutlineInputBorder(),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(icon: const Icon(Icons.clear), onPressed: _search.clear),
                ),
              ),
            ),
            if (books.length > 1)
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: const Text('All'),
                        selected: _book == null,
                        onSelected: (_) => setState(() => _book = null),
                      ),
                    ),
                    for (final b in books)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: Text(b),
                          selected: _book == b,
                          onSelected: (_) => setState(() => _book = _book == b ? null : b),
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: shown.isEmpty
                  ? const Center(child: Text('No lessons match'))
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: shown.length,
                      itemBuilder: (context, i) => AssignmentCard(
                        assignment: shown[i],
                        clickSound: widget.clickSound,
                        expanded: i == 0 && words.isEmpty && _book == null,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
