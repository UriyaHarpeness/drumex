import 'package:material_ui/material_ui.dart';

import '../audio/metronome.dart';
import '../library/library.dart';
import '../library/library_source.dart';
import '../library/user_library.dart';
import '../practice_panel.dart';
import 'common.dart';
import 'homework_page.dart';
import 'my_exercises.dart';
import 'variation_editor.dart';
import 'lingo.dart';
import 'variation_highlight.dart';

/// What [entries] come to in [library]: every version to play, and what is wrong with them.
({List<AssignmentItem> items, List<String> problems}) _read(Library library, List<SavedEntry> entries) {
  final read = library.readHomework(UserLibrary.homeworkYaml([SavedLesson(id: 'new', entries: entries)]));
  final pages = {for (final i in read.items) i.exerciseId};
  final problems = {for (final i in read.issues) i.message};
  for (final i in read.items) {
    final exercise = i.exercise;
    final custom = i.custom;
    if (exercise == null || custom == null) continue;
    final error = exercise.checkCustom(custom, item: i.item == null ? null : i.item! - 1).error;
    if (error != null) problems.add('${pages.length > 1 ? '${exercise.titleWithBook}: ' : ''}${error.message}');
  }
  return (items: read.items, problems: problems.toList());
}

/// Writes or edits a homework lesson, and saves it in the app.
class LessonEditor extends StatefulWidget {
  final Library library;
  final UserLibrary user;
  final ClickSound clickSound;

  /// The lesson to edit; null to write a new one.
  final SavedLesson? initial;

  const LessonEditor({super.key, required this.library, required this.user, required this.clickSound, this.initial});

  /// Opens the editor; does nothing where nothing can be saved.
  static void open(BuildContext context, {required ClickSound clickSound, SavedLesson? initial}) {
    final source = LibraryScope.read(context);
    final (library, user) = (source?.library, source?.user);
    if (library == null || user == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LessonEditor(library: library, user: user, clickSound: clickSound, initial: initial),
      ),
    );
  }

  @override
  State<LessonEditor> createState() => _LessonEditorState();
}

class _LessonEditorState extends State<LessonEditor> {
  late final _title = TextEditingController(text: widget.initial?.title);
  late final _notes = TextEditingController(text: widget.initial?.notes);
  late DateTime? _date = widget.initial?.date;
  late bool _older = widget.initial?.older ?? false;

  /// The entries, each with what it comes to.
  late final List<(SavedEntry, List<AssignmentItem>)> _entries = [
    for (final e in widget.initial?.entries ?? const <SavedEntry>[]) _withItems(e),
  ];
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _notes]) {
      c.addListener(() => setState(() => _changed = true));
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  (SavedEntry, List<AssignmentItem>) _withItems(SavedEntry e) => (e, _read(widget.library, [e]).items);

  void _change(VoidCallback change) => setState(() {
    change();
    _changed = true;
  });

  /// Opens the form on the entry at [index], or on a new one.
  Future<void> _edit([int? index]) async {
    final entry = await Navigator.of(context).push(
      MaterialPageRoute<SavedEntry>(
        builder: (_) => _EntryForm(
          library: widget.library,
          clickSound: widget.clickSound,
          initial: index == null ? null : _entries[index].$1,
          before: _entries.lastOrNull?.$1,
        ),
      ),
    );
    if (entry == null || !mounted) return;
    _change(() => index == null ? _entries.add(_withItems(entry)) : _entries[index] = _withItems(entry));
  }

  void _move(int from, int to) => _change(() => _entries.insert(to, _entries.removeAt(from)));

  void _save() {
    String? text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    widget.user.saveLesson(
      SavedLesson(
        id: widget.initial?.id ?? widget.user.newLessonId(),
        title: text(_title),
        date: _date,
        notes: text(_notes),
        entries: [for (final (entry, _) in _entries) entry],
        older: _older,
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(1980),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (date != null && mounted) _change(() => _date = date);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) confirmLeaving(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.initial == null ? 'New homework' : 'Edit homework'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(onPressed: _entries.isEmpty ? null : _save, child: const Text('Save')),
            ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              children: [
                if (_entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
                    child: Text(
                      'Add each exercise or page your teacher gave, with what to do on it.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                for (final (i, (_, items)) in _entries.indexed) _entry(i, items),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.add),
                    label: const Text('Add an exercise'),
                    onPressed: _edit,
                  ),
                ),
                if (widget.initial == null && widget.library.homework.isNotEmpty && _date == null) _place(theme),
                ExpansionTile(
                  title: const Text('Title, date and notes'),
                  subtitle: const Text('Optional'),
                  initiallyExpanded: [_title, _notes].any((c) => c.text.isNotEmpty) || _date != null,
                  childrenPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [_details()],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _entry(int i, List<AssignmentItem> items) => Card(
    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: Column(
      children: [
        for (final versions in entriesOf(items)) EntryView(versions, clickSound: widget.clickSound),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton.icon(
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Edit'),
              onPressed: () => _edit(i),
            ),
            PopupMenuButton<VoidCallback>(
              tooltip: 'Copy, move or remove',
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: () => _change(() => _entries.insert(i + 1, _entries[i])),
                  child: const Text('Copy'),
                ),
                if (i > 0) PopupMenuItem(value: () => _move(i, i - 1), child: const Text('Move up')),
                if (i + 1 < _entries.length)
                  PopupMenuItem(value: () => _move(i, i + 1), child: const Text('Move down')),
                PopupMenuItem(value: () => _change(() => _entries.removeAt(i)), child: const Text('Remove')),
              ],
            ),
          ],
        ),
      ],
    ),
  );

  Widget _place(ThemeData theme) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
    child: Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Add it as the', style: theme.textTheme.bodyMedium),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Newest lesson')),
            ButtonSegment(value: true, label: Text('Oldest lesson')),
          ],
          selected: {_older},
          onSelectionChanged: (s) => _change(() => _older = s.single),
        ),
      ],
    ),
  );

  Widget _details() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 12,
    children: [
      TextField(
        controller: _title,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder()),
      ),
      InputChip(
        avatar: const Icon(Icons.event_outlined, size: 18),
        label: Text(_date == null ? 'Add a date' : 'Given ${shortDate(_date!, withYear: true)}'),
        onPressed: _pickDate,
        onDeleted: _date == null ? null : () => _change(() => _date = null),
      ),
      TextField(
        controller: _notes,
        minLines: 1,
        maxLines: 5,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Notes', border: OutlineInputBorder()),
      ),
    ],
  );
}

/// One entry of a lesson: what to play, at which tempo, and with which changes. Pops with it.
class _EntryForm extends StatefulWidget {
  final Library library;
  final ClickSound clickSound;
  final SavedEntry? initial;

  /// The entry above a new one, which is likely from the same book.
  final SavedEntry? before;

  const _EntryForm({required this.library, required this.clickSound, this.initial, this.before});

  @override
  State<_EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<_EntryForm> {
  static final _pageList = RegExp(r'^\d+(\.\d+)?(\s*[-,]\s*\d+(\.\d+)?)*$');

  late final List<Collection> _collections = [
    ...widget.library.books,
    for (final c in widget.library.collections)
      if (c.visible && !c.isSource && c.exercises.any((e) => e.supportsVariations)) c,
  ];
  Collection? _collection;

  /// The exercise, in a collection that isn't a book, and the one to play of its numbered ones.
  Exercise? _exercise;
  int? _item;
  late final TextEditingController _pages;
  late final _tempo = TextEditingController(text: widget.initial?.tempo?.round().toString());
  late final _note = TextEditingController(text: widget.initial?.note);
  late bool _swapHands;
  late String _start = widget.initial?.start ?? '';

  /// The changes to play, one after the other; and whether to play it without any of them too.
  late final List<SavedVersion> _versions = [
    for (final v in widget.initial?.versions ?? const <SavedVersion>[])
      if (v.changes.trim().isNotEmpty) v,
  ];
  late bool _basic = widget.initial?.versions.any((v) => v.changes.trim().isEmpty) ?? true;

  bool _changed = false;
  List<AssignmentItem> _items = const [];
  List<String> _problems = const [];

  @override
  void initState() {
    super.initState();
    final entry = widget.initial;
    final id = (entry ?? widget.before)?.exercise ?? widget.library.homework.firstOrNull?.items.firstOrNull?.exerciseId;
    final slash = id?.indexOf('/') ?? -1;
    if (slash > 0) _collection = _collections.where((c) => c.id == id!.substring(0, slash)).firstOrNull;
    _collection ??= _collections.firstOrNull;
    _pages = TextEditingController(text: entry != null && _isBook ? entry.exercise.substring(slash + 1) : null);
    if (entry != null && !_isBook) {
      _exercise = widget.library.exercise(entry.exercise);
      _item = entry.item;
    }
    _swapHands = entry?.swapHands ?? _usuallySwaps(_collection);
    _update();
    for (final c in [_pages, _tempo, _note]) {
      var text = c.text;
      c.addListener(() {
        // Also hears the cursor move.
        if (c.text == text) return;
        text = c.text;
        _change(() {});
      });
    }
  }

  @override
  void dispose() {
    for (final c in [_pages, _tempo, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _isBook => _collection?.isSource ?? false;

  /// Whether the latest homework from [collection] was to be played with the hands swapped too.
  bool _usuallySwaps(Collection? collection) {
    final before = widget.before;
    if (before != null && before.exercise.startsWith('${collection?.id}/')) return before.swapHands;
    for (final lesson in widget.library.homework) {
      final items = lesson.items.where((i) => i.exercise?.collection == collection);
      if (items.isNotEmpty) return items.any((i) => i.handsSwapped);
    }
    return false;
  }

  void _change(VoidCallback change) => setState(() {
    change();
    _changed = true;
    _update();
  });

  void _update() {
    final entry = _entry;
    final read = entry == null ? null : _read(widget.library, [entry]);
    _items = read?.items ?? const [];
    _problems = read?.problems ?? const [];
  }

  String get _pagesText => _pages.text.trim().replaceAll('–', '-').replaceAll(RegExp(r',\s*$'), '');

  String? get _pagesError =>
      _pagesText.isEmpty || _pageList.hasMatch(_pagesText) ? null : 'Page numbers, like 13, 15-17';

  int? get _bpm => int.tryParse(_tempo.text.trim());

  String? get _tempoError {
    if (_tempo.text.trim().isEmpty) return null;
    final bpm = _bpm;
    return bpm == null || bpm < PracticeSheet.minBpm || bpm > PracticeSheet.maxBpm
        ? '${PracticeSheet.minBpm} to ${PracticeSheet.maxBpm}'
        : null;
  }

  /// What the form says; null until it says what to play.
  SavedEntry? get _entry {
    final String exercise;
    if (_isBook) {
      if (_pagesText.isEmpty || _pagesError != null) return null;
      exercise = '${_collection!.id}/$_pagesText';
    } else {
      final picked = _exercise;
      if (picked == null) return null;
      exercise = picked.fullId;
    }
    return SavedEntry(
      exercise: exercise,
      item: _isBook ? null : _item,
      start: _start.trim().isEmpty ? null : _start.trim(),
      versions: _versions.isEmpty ? const [] : [if (_basic) (name: null, changes: ''), ..._versions],
      tempo: _tempoError == null ? _bpm?.toDouble() : null,
      swapHands: _swapHands,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
    );
  }

  bool get _canSave => _items.isNotEmpty && _problems.isEmpty && _tempoError == null;

  /// Opens the editor on [text], with the first page to check it on. Null when nothing was written.
  Future<String?> _edit(String text, {required String title, required String subtitle, bool onStart = true}) async {
    final item = _items.firstOrNull;
    final exercise = item?.exercise;
    if (exercise == null) return null;
    final edited = await editVariation(
      context,
      exercise,
      text: text,
      title: title,
      subtitle: subtitle,
      applied: [if (onStart && _start.trim().isNotEmpty) VariationDef(name: 'Setup', source: _start)],
      item: item!.item == null ? null : item.item! - 1,
    );
    return mounted ? edited?.text.trim() : null;
  }

  Future<void> _editStart() async {
    final text = await _edit(
      _start,
      title: 'Setup',
      subtitle: 'One change per line. Every version starts with these.',
      onStart: false,
    );
    if (text != null) _change(() => _start = text);
  }

  /// Edits the version at [index], or adds one, starting from [text].
  Future<void> _editVersion({int? index, String text = ''}) async {
    final changes = await _edit(
      text,
      title: index == null ? 'New version' : 'Edit version',
      subtitle: _start.trim().isEmpty ? 'One change per line.' : 'One change per line, applied after the setup.',
    );
    if (changes == null) return;
    // A name is that of a variation, which this no longer is once it changes.
    if (index != null && changes == _versions[index].changes.trim()) return;
    _change(() {
      if (index == null) {
        if (changes.isNotEmpty) _versions.add((name: null, changes: changes));
      } else if (changes.isEmpty) {
        _versions.removeAt(index);
      } else {
        _versions[index] = (name: null, changes: changes);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) confirmLeaving(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.initial == null ? 'Add an exercise' : 'Edit exercise'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: _canSave ? () => Navigator.pop(context, _entry) : null,
                child: const Text('Done'),
              ),
            ),
          ],
        ),
        body: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 520,
                    child: ListView(padding: const EdgeInsets.all(16), children: _form(context)),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: ListView(padding: const EdgeInsets.symmetric(vertical: 16), children: _preview(context)),
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.symmetric(vertical: 16),
                children: [
                  for (final w in _form(context))
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: w),
                  const Divider(height: 32),
                  ..._preview(context),
                ],
              ),
      ),
    );
  }

  List<Widget> _form(BuildContext context) {
    final theme = Theme.of(context);
    const gap = SizedBox(height: 16);
    const border = OutlineInputBorder();
    final ready = _items.any((i) => i.exercise != null);
    return [
      DropdownMenu<Collection>(
        label: const Text('Book or collection'),
        expandedInsets: EdgeInsets.zero,
        requestFocusOnTap: false,
        initialSelection: _collection,
        dropdownMenuEntries: [
          for (final c in _collections)
            DropdownMenuEntry(value: c, label: c.title, leadingIcon: c.isSource ? BookDot(c) : null),
        ],
        onSelected: (c) => _change(() {
          if (c == null || c == _collection) return;
          _collection = c;
          _exercise = null;
          _item = null;
          _swapHands = _usuallySwaps(c);
        }),
      ),
      gap,
      if (_isBook)
        TextField(
          controller: _pages,
          autofocus: widget.initial == null,
          decoration: InputDecoration(
            labelText: 'Pages',
            hintText: '13, 15-17',
            helperText: _pageRange(_collection!),
            errorText: _pagesError,
            border: border,
          ),
        )
      else ...[
        DropdownMenu<Exercise>(
          // A new one for each collection, since it keeps the text of what was picked.
          key: ValueKey(_collection),
          label: const Text('Exercise'),
          expandedInsets: EdgeInsets.zero,
          enableFilter: true,
          requestFocusOnTap: true,
          menuHeight: 360,
          initialSelection: _exercise,
          dropdownMenuEntries: [
            for (final e in _collection?.exercises ?? const <Exercise>[])
              if (e.supportsVariations) DropdownMenuEntry(value: e, label: e.title),
          ],
          onSelected: (e) => _change(() {
            _exercise = e;
            _item = null;
          }),
        ),
        if (_exercise?.hasItems ?? false) ...[
          gap,
          DropdownMenu<int?>(
            key: ValueKey(_exercise),
            label: const Text('Number'),
            expandedInsets: EdgeInsets.zero,
            requestFocusOnTap: false,
            menuHeight: 360,
            initialSelection: _item,
            dropdownMenuEntries: [
              const DropdownMenuEntry(value: null, label: 'All of them'),
              for (final i in _exercise!.items) DropdownMenuEntry(value: i.number, label: i.label),
            ],
            onSelected: (n) => _change(() => _item = n),
          ),
        ],
      ],
      gap,
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          SizedBox(
            width: 120,
            child: TextField(
              controller: _tempo,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Tempo',
                suffixText: 'bpm',
                errorText: _tempoError,
                border: border,
              ),
            ),
          ),
          Expanded(
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Swap hands too'),
              value: _swapHands,
              onChanged: (v) => _change(() => _swapHands = v),
            ),
          ),
        ],
      ),
      const SizedBox(height: 24),
      Text('Changes', style: theme.textTheme.titleMedium),
      if (!ready)
        Text('First pick what to play.', style: theme.textTheme.bodySmall)
      else ...[
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Setup'),
          subtitle: _start.trim().isEmpty ? const Text('Changes that every version starts with') : _code(_start),
          trailing: _start.trim().isEmpty
              ? TextButton(onPressed: _editStart, child: const Text('Add'))
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(tooltip: 'Edit the setup', icon: const Icon(Icons.edit_outlined), onPressed: _editStart),
                    IconButton(
                      tooltip: 'Remove the setup',
                      icon: const Icon(Icons.close),
                      onPressed: () => _change(() => _start = ''),
                    ),
                  ],
                ),
        ),
        const Divider(height: 8),
        for (final (i, v) in _versions.indexed) _version(i, v),
        if (_versions.isNotEmpty)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            dense: true,
            title: Text(_start.trim().isEmpty ? 'Also as written' : 'Also with only the setup'),
            value: _basic,
            onChanged: (v) => _change(() => _basic = v!),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              icon: const Icon(Icons.add),
              label: const Text('Add a version'),
              onPressed: _editVersion,
            ),
            if (_items.first.exercise?.variations case final variations? when variations.isNotEmpty)
              _VariationPicker(
                variations: variations,
                onPick: (v) => _change(() => _versions.add((name: v.name, changes: v.source.trim()))),
              ),
          ],
        ),
      ],
      const SizedBox(height: 24),
      TextField(
        controller: _note,
        minLines: 1,
        maxLines: 4,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Note (optional)', border: border),
      ),
    ];
  }

  static String? _pageRange(Collection book) {
    final pages = book.pages.keys.toList()..sort();
    if (pages.isEmpty) return null;
    return pages.length <= 6 ? 'It has ${pages.join(', ')}' : 'From ${pages.first} to ${pages.last}';
  }

  Widget _code(String text) => Text.rich(
    highlightVariation(text.trim(), Theme.of(context).colorScheme, lingo: lingoOf(context)),
    style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.4),
  );

  Widget _version(int i, SavedVersion v) => ListTile(
    contentPadding: EdgeInsets.zero,
    dense: true,
    title: v.name == null ? _code(v.changes) : Text(v.name!),
    onTap: () => _editVersion(index: i, text: v.changes),
    trailing: PopupMenuButton<VoidCallback>(
      tooltip: 'Edit, copy, move or remove',
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () => _editVersion(index: i, text: v.changes),
          child: const Text('Edit'),
        ),
        PopupMenuItem(
          value: () => _editVersion(text: v.changes),
          child: const Text('Copy and change'),
        ),
        if (i > 0)
          PopupMenuItem(
            value: () => _change(() => _versions.insert(i - 1, _versions.removeAt(i))),
            child: const Text('Move up'),
          ),
        PopupMenuItem(value: () => _change(() => _versions.removeAt(i)), child: const Text('Remove')),
      ],
    ),
  );

  List<Widget> _preview(BuildContext context) {
    final theme = Theme.of(context);
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text('In the lesson', style: theme.textTheme.titleMedium),
      ),
      const SizedBox(height: 8),
      for (final problem in _problems)
        ListTile(
          dense: true,
          leading: Icon(Icons.error_outline, color: theme.colorScheme.error),
          title: Text(problem, style: TextStyle(color: theme.colorScheme.error)),
        ),
      for (final versions in entriesOf(_items)) EntryView(versions, clickSound: widget.clickSound),
    ];
  }
}

/// Adds a version from the variations the exercise already has.
class _VariationPicker extends StatelessWidget {
  final List<VariationDef> variations;
  final ValueChanged<VariationDef> onPick;

  const _VariationPicker({required this.variations, required this.onPick});

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [for (final v in variations) MenuItemButton(onPressed: () => onPick(v), child: Text(v.name))],
    builder: (_, menu, _) => OutlinedButton.icon(
      icon: const Icon(Icons.arrow_drop_down),
      label: const Text('Pick a variation'),
      onPressed: () => menu.isOpen ? menu.close() : menu.open(),
    ),
  );
}

/// What can be done with a lesson written in the app.
class LessonMenu extends StatelessWidget {
  final SavedLesson lesson;
  final ClickSound clickSound;

  const LessonMenu._(this.lesson, this.clickSound);

  /// The menu of [lesson]; null when it comes from a library file, which the app doesn't change.
  static Widget? of(BuildContext context, Assignment lesson, ClickSound clickSound) {
    if (lesson.file != UserLibrary.fileName) return null;
    final saved = LibraryScope.of(context)?.user?.lesson(lesson.id);
    return saved == null ? null : LessonMenu._(saved, clickSound);
  }

  @override
  Widget build(BuildContext context) {
    final source = LibraryScope.of(context)!;
    final user = source.user!;
    final homework = source.library!.homework;
    final at = homework.indexWhere((a) => a.file == UserLibrary.fileName && a.id == lesson.id);

    /// Lessons with a date are in the order of their dates.
    PopupMenuItem<VoidCallback>? move(String label, int to) {
      if (lesson.date != null || at < 0 || to < 0 || to >= homework.length || homework[to].date != null) return null;
      final other = homework[to].file == UserLibrary.fileName ? homework[to].id : null;
      return PopupMenuItem(
        value: () => user.moveLesson(lesson.id, other: other),
        child: Text(label),
      );
    }

    return PopupMenuButton<VoidCallback>(
      tooltip: 'Edit, move or delete the lesson',
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () => LessonEditor.open(context, clickSound: clickSound, initial: lesson),
          child: const Text('Edit lesson'),
        ),
        ?move('Move up (newer)', at - 1),
        ?move('Move down (older)', at + 1),
        PopupMenuItem(
          value: () async {
            const note = 'What you practiced stays in the practice history.';
            if (await confirmDelete(context, 'this lesson', note: note)) user.deleteLesson(lesson.id);
          },
          child: const Text('Delete lesson'),
        ),
      ],
    );
  }
}
