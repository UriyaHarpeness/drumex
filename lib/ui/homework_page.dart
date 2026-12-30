import 'package:material_ui/material_ui.dart';

import '../audio/metronome.dart';
import '../library/library.dart';
import '../practice_log.dart';
import 'common.dart';
import 'library_page.dart';
import 'shortcuts.dart';

/// Groups consecutive or repeated items for the same exercise/number together.
List<(String, int?, Exercise?, List<AssignmentItem>)> _groupItems(List<AssignmentItem> items) {
  final groups = <(String, int?, Exercise?, List<AssignmentItem>)>[];
  final index = <(String, int?), int>{};
  for (final item in items) {
    final key = (item.exerciseId, item.item);
    final existing = index[key];
    if (existing != null) {
      groups[existing].$4.add(item);
    } else {
      index[key] = groups.length;
      groups.add((item.exerciseId, item.item, item.exercise, [item]));
    }
  }
  return groups;
}

/// One homework lesson card, with versions of the same exercise grouped together.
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
    final groups = _groupItems(a.items);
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
            for (final (id, number, exercise, versions) in groups)
              if (versions.length == 1)
                _singleTile(context, versions.single, log)
              else
                _groupedTile(context, id, number, exercise, versions, log),
          ],
        ),
      ),
    );
  }

  Widget _singleTile(BuildContext context, AssignmentItem item, PracticeLog? log) {
    final last = item.exercise == null ? null : log?.last(item.exercise!.fullId, _versionKey(item));
    return ListTile(
      dense: true,
      leading: const Icon(Icons.play_circle_outline),
      enabled: item.exercise != null,
      trailing: item.exercise?.pad == true ? const PadBadge() : null,
      title: Text(
        [item.exercise?.title ?? '${item.exerciseId} (missing)', if (item.item != null) 'No. ${item.item}'].join(', '),
      ),
      subtitle: Text(
        [
          ...item.summary,
          if (item.tempo != null) '${item.tempo!.round()} bpm',
          if (last != null) 'Last: ${last.bpm} bpm',
          ?item.note,
        ].join('\n'),
      ),
      onTap: item.exercise == null ? null : () => _open(context, item),
    );
  }

  Widget _groupedTile(
    BuildContext context,
    String id,
    int? number,
    Exercise? exercise,
    List<AssignmentItem> versions,
    PracticeLog? log,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  [exercise?.title ?? '$id (missing)', if (number != null) 'No. $number'].join(', '),
                  style: theme.textTheme.titleSmall,
                ),
              ),
              if (exercise?.pad == true) const PadBadge(),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (var i = 0; i < versions.length; i++) _versionChip(context, versions[i], i + 1, log)],
          ),
        ],
      ),
    );
  }

  Widget _versionChip(BuildContext context, AssignmentItem item, int index, PracticeLog? log) {
    final last = item.exercise == null ? null : log?.last(item.exercise!.fullId, _versionKey(item));
    final parts = [
      if (item.summary.isNotEmpty) item.summary.join(' · ') else 'Version $index',
      if (item.tempo != null) '${item.tempo!.round()} bpm',
      if (last != null) 'last ${last.bpm}',
    ];
    return ActionChip(
      avatar: const Icon(Icons.play_arrow, size: 16),
      label: Text(parts.join(' · '), overflow: TextOverflow.ellipsis),
      onPressed: item.exercise == null ? null : () => _open(context, item),
    );
  }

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
        ?i.exercise?.collection.title,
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
                  hintText: 'Search lessons, books, pages, changes',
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
