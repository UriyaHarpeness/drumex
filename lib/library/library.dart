import 'package:drum_notation/drum_notation.dart';
import 'package:drum_notation/samples.dart';
import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter/services.dart';
import 'package:yaml/yaml.dart';

import 'instruments.dart';
import 'pattern.dart';
import 'tab.dart';
import 'variation.dart';

/// A problem found while loading or building the library, pointing at a file and line.
class LibraryIssue implements Exception {
  final String file;
  final int? line;
  final String message;

  /// What was being built, like "Grooves › Rock beat › In 6/8".
  final String? where;

  /// 1-based column and length within [line], when known.
  final int? column;
  final int? length;

  const LibraryIssue(this.file, this.line, this.message, {this.where, this.column, this.length});

  @override
  String toString() => '$file${line == null ? '' : ':$line'}: ${where == null ? '' : '$where: '}$message';
}

/// A named part: a tab, or a cell (a short stream on one instrument).
class PartDef {
  final String name;
  final String file;

  /// File line of the first line of the tab.
  final int line;
  final Pattern Function() _build;

  PartDef(this.name, this.file, this.line, this._build);

  Pattern build() {
    try {
      return _build();
    } on SourceError catch (e) {
      throw LibraryIssue(file, line + e.line - 1, e.message, where: 'part "$name"');
    }
  }
}

class VariationDef {
  final String name;
  final String? description;
  final String source;
  final int line;

  /// The file it was written in, when it comes from another file's variation set.
  final String? file;

  const VariationDef({required this.name, required this.source, this.description, this.line = 1, this.file});

  /// Whether this variation has no name of its own (named after its first line).
  bool get isWritten => name == _firstLine(source);

  VariationDef inFile(String f) =>
      VariationDef(name: name, source: source, description: description, line: line, file: file ?? f);
}

/// One numbered exercise on a page of short ones (like a page of a drum book).
class ExerciseItem {
  /// 1-based, as printed.
  final int number;
  final String? title;

  /// A part expression, like [Exercise.part].
  final String part;
  final int line;

  const ExerciseItem({required this.number, required this.part, this.title, this.line = 1});

  String get label => title == null ? 'No. $number' : 'No. $number: $title';
}

/// How an exercise suggests laying out its bars; the display settings can override it.
class BarLayout {
  /// Every bar the same width, barlines lined up from line to line.
  final bool even;

  /// Bars on each line (with [even]); 0 fits as many as possible.
  final int perLine;

  /// Space notes by duration alone.
  final bool proportional;

  /// Five lines or two (hands and feet) for drum set parts; null leaves it to the reader.
  final DrumStaff? staff;

  const BarLayout({this.even = false, this.perLine = 0, this.proportional = false, this.staff});
}

/// The exercise another one is made from (`from:`), and which of its numbered items (1-based).
typedef BaseRef = ({String id, int? item, int line});

class Exercise {
  final Collection collection;
  final String id;
  final String title;
  final String? description;

  /// 1 (beginner) to 5 (advanced).
  int? get level => _level ?? base?.level;
  final int? _level;

  double? get tempo => _tempo ?? base?.tempo;
  final double? _tempo;
  final List<String> tags;

  /// Its own, or when it has none those of its [base].
  final List<VariationDef> variations;
  final int line;

  /// What it is made from; [part] and the like are unused then.
  final BaseRef? from;

  /// The exercise [from] names, or why there is none. Set once every file is read.
  Exercise? base;
  LibraryIssue? _baseIssue;

  /// A part expression like `groove`, `a + b`, `a then b` or `cells-3*`.
  final String? part;
  final int partLine;

  /// Numbered exercises (a book page). When set, [part] is unused; each item is played
  /// over [over] if given, and variations apply to every item.
  List<ExerciseItem> get items => from != null && from!.item == null ? base?.items ?? const [] : _items;
  final List<ExerciseItem> _items;

  /// A part every item is layered with (the hands, when the items are bass drum lines).
  final String? over;
  final int overLine;

  /// A fixed score (built-in showcase); variations don't apply to these.
  final Score Function()? score;

  /// The author's suggested bar layout, if any.
  BarLayout? get layout => _layout ?? base?.layout;
  final BarLayout? _layout;

  /// Practice pad homework (`kit: pad`) rather than the full drum set.
  bool get pad => _pad || (base?.pad ?? false);
  final bool _pad;

  /// Changes (`do:`) applied to the part before any variations, like giving a part to one hand.
  final VariationDef? prepare;

  Exercise({
    required this.collection,
    required this.id,
    required this.title,
    this.description,
    this._level,
    this._tempo,
    this.tags = const [],
    this.variations = const [],
    this.line = 1,
    this.from,
    this.part,
    this.partLine = 1,
    this._items = const [],
    this.over,
    this.overLine = 1,
    this.score,
    this._layout,
    this._pad = false,
    this.prepare,
  });

  String get fullId => '${collection.id}/$id';

  bool get supportsVariations => score == null;

  String get file => collection.file;

  bool get hasItems => items.isNotEmpty;

  /// The number of the book page this is, if it is one.
  int? get page => collection.isSource ? int.tryParse(id) : null;

  /// The title where exercises of several books are listed together: "The New Breed, p. 16".
  String get titleWithBook => page == null ? title : '${collection.title}, p. $page';

  /// The exercise before any variation; for a page of [items], the item at index [item].
  Pattern pattern({int item = 0}) {
    final lib = collection.library;
    Pattern p;
    if (from case final ref?) {
      final source = base;
      if (source == null) throw _baseIssue ?? LibraryIssue(file, ref.line, 'no exercise "${ref.id}"', where: title);
      p = source.pattern(item: ref.item == null ? item : ref.item! - 1);
    } else if (hasItems) {
      final it = items[item];
      final where = '$title › ${it.label}';
      p = lib.resolvePart(it.part, collection, file: file, line: it.line, where: where);
      final base = over;
      if (base != null) p = p.layer(lib.resolvePart(base, collection, file: file, line: overLine, where: where));
    } else {
      final expr = part;
      if (expr == null) throw LibraryIssue(file, line, 'exercise "$id" has no part or tab', where: title);
      p = lib.resolvePart(expr, collection, file: file, line: partLine, where: title);
    }
    final changes = prepare;
    if (changes != null) p = _vary(p, [changes]);
    // A base already has its tempo, which the changes may have adjusted.
    if (_tempo != null) p = p.copyWith(tempo: () => _tempo);
    return p.copyWith(tempo: () => p.tempo ?? 100);
  }

  /// Builds the score with [applied] variations (in order) and any [custom] text on top.
  /// For a page of [items], builds the item at index [item], or all of them in a row (each
  /// numbered) when [item] is null.
  Score build({
    List<VariationDef> applied = const [],
    String? custom,
    int? item,
    HandsView hands = HandsView.auto,
    DrumStaff staff = DrumStaff.fiveLines,
  }) => render(applied: applied, custom: custom, item: item, hands: hands, staff: staff).score;

  /// [build], also telling whether the part is for the hands only (so it can be shown as
  /// sticking letters or a line per hand).
  ({Score score, bool handsOnly}) render({
    List<VariationDef> applied = const [],
    String? custom,
    int? item,
    HandsView hands = HandsView.auto,
    DrumStaff staff = DrumStaff.fiveLines,
  }) {
    final fixed = score;
    if (fixed != null) return (score: fixed(), handsOnly: false);
    final built = patterns(applied: applied, custom: custom, item: item);
    final labels = <int, String>{};
    var all = built.first;
    if (hasItems && item == null) {
      all = all.fitted();
      labels[0] = '${items.first.number}';
      for (var i = 1; i < built.length; i++) {
        labels[all.barCount] = '${items[i].number}';
        all = all.then(built[i]);
      }
    }
    final subtitle = _subtitle([
      if (hasItems && item != null) items[item].label,
      for (final v in _changes(applied, custom)) v.name,
    ]);
    return (
      score: all.withHandsView(hands).toScore(title: title, subtitle: subtitle, labels: labels, staff: staff),
      handsOnly: all.isHandsOnly,
    );
  }

  /// The part with [applied] variations and any [custom] text on top; for a page of [items], the
  /// one at index [item], or each of them when [item] is null.
  List<Pattern> patterns({List<VariationDef> applied = const [], String? custom, int? item}) {
    final changes = _changes(applied, custom);
    return [
      for (final i in !hasItems || item != null ? [item ?? 0] : Iterable<int>.generate(items.length))
        _vary(pattern(item: i), changes),
    ];
  }

  static List<VariationDef> _changes(List<VariationDef> applied, String? custom) => [
    ...applied,
    if (custom != null && custom.trim().isNotEmpty) VariationDef(name: 'Custom', source: custom),
  ];

  /// Checks [custom] text on top of [applied] without building a score: the first error, or
  /// the lines that change nothing. On a page of items, only lines that change none of them.
  ({LibraryIssue? error, List<IdleChange> idle}) checkCustom(
    String custom, {
    List<VariationDef> applied = const [],
    int? item,
  }) {
    final changes = [VariationDef(name: 'Custom', source: custom)];
    List<IdleChange>? idle;
    try {
      for (final i in !hasItems || item != null ? [item ?? 0] : Iterable<int>.generate(items.length)) {
        final here = <IdleChange>[];
        _vary(_vary(pattern(item: i), applied), changes, onIdle: here.add);
        final lines = {for (final change in here) change.line};
        idle = idle == null
            ? here
            : [
                for (final change in idle)
                  if (lines.contains(change.line)) change,
              ];
      }
    } on LibraryIssue catch (e) {
      return (error: e, idle: const []);
    }
    return (error: null, idle: idle ?? const []);
  }

  static String? _subtitle(List<String> parts) => parts.isEmpty ? null : parts.join(' · ');

  /// The parts changes can name: this file's, and those of the exercise it's made from.
  late final VariationContext _context = switch (base) {
    null => collection.library.contextFor(collection),
    final b => VariationContext(
      parts: {...b._context.parts, ...collection.library.contextFor(collection).parts},
      lingo: collection.library.lingo,
    ),
  };

  Pattern _vary(Pattern p, List<VariationDef> changes, {void Function(IdleChange)? onIdle}) {
    for (final v in changes) {
      try {
        p = applyVariation(p, v.source, _context, onIdle);
      } on SourceError catch (e) {
        throw LibraryIssue(
          v.file ?? file,
          v.name == 'Custom' ? e.line : v.line + e.line - 1,
          e.message,
          where: '$title › ${v.name}',
          column: e.column,
          length: e.length,
        );
      }
    }
    return p;
  }
}

class Collection {
  final Library library;
  final String id;
  final String file;
  final String title;
  final String category;
  final String? description;
  final int order;
  final Map<String, PartDef> parts = {};
  final List<Exercise> exercises = [];

  /// A source file (`source:`): material for other files, like the pages of a book. Each page
  /// can also be opened on its own.
  final bool isSource;
  final String? author;

  /// Page numbers and their optional titles; each page is also the part named by its number.
  final Map<int, String?> pages = {};

  /// Pages with several numbered exercises: their items, and the part layered under each.
  final Map<int, List<ExerciseItem>> pageItems = {};
  final Map<int, (String, int)> pageOver = {};

  /// Per-page tempo, overriding the source's.
  final Map<int, double> pageTempo = {};

  /// The file's `layout`, for every exercise (or page) in it; and per-page layouts on top.
  BarLayout? layout;
  final Map<int, BarLayout> pageLayout = {};

  /// Named lists of variations other files can use (`- set: name`).
  final Map<String, List<VariationDef>> variationSets = {};

  Collection(
    this.library, {
    required this.id,
    required this.file,
    required this.title,
    required this.category,
    this.description,
    this.order = 100,
    this.isSource = false,
    this.author,
  });

  /// Shown on the home screen: everything with something to open.
  bool get visible => exercises.isNotEmpty;

  /// "Page 37" or "Page 37: Eighth-note rests".
  String pageTitle(int n) => pages[n] == null ? 'Page $n' : 'Page $n: ${pages[n]}';

  /// The named parts, without those made for inline tabs.
  List<String> get partNames => [
    for (final name in parts.keys)
      if (!name.startsWith('_')) name,
  ];

  Set<String> get tags => {for (final e in exercises) ...e.tags};
}

class AssignmentItem {
  final String exerciseId;

  /// Names of the exercise's own variations, applied in order.
  final List<String> variations;

  /// Changes written in the homework itself, applied after [variations].
  final List<VariationDef> changes;
  final double? tempo;
  final String? note;
  final Exercise? exercise;

  /// For a page of numbered exercises, the 1-based number to open.
  final int? item;

  /// Tells apart the entries of a lesson; versions of one entry share it.
  final int entry;

  /// The first of [changes], when every version of the entry starts with it.
  final VariationDef? start;

  /// The version before it with the hands swapped, by the last of [changes].
  final bool handsSwapped;

  const AssignmentItem({
    required this.exerciseId,
    this.entry = 0,
    this.start,
    this.handsSwapped = false,
    this.item,
    this.variations = const [],
    this.changes = const [],
    this.tempo,
    this.note,
    this.exercise,
  });

  /// All of [changes] as one text.
  String? get custom => changes.isEmpty ? null : changes.map((c) => c.source.trimRight()).join('\n');

  /// What to play, for people: each of [changes] by its name, or as written when it has none.
  List<String> get summary => _describe(changes);

  /// The [changes] that set this version apart from the others of its entry.
  List<VariationDef> get versionChanges =>
      changes.sublist(start == null ? 0 : 1, changes.length - (handsSwapped ? 1 : 0));

  /// What sets this version apart from the others of its entry; nothing for the basic one.
  List<String> get versionSummary => _describe(versionChanges);

  List<String> _describe(List<VariationDef> changes) => [
    if (variations.isNotEmpty) variations.join(' + '),
    for (final c in changes) c.isWritten ? c.source.trim().split('\n').map((l) => l.trim()).join('; ') : c.name,
  ];

  List<VariationDef> get variationDefs => [
    for (final name in variations) ...?exercise?.variations.where((v) => v.name.toLowerCase() == name.toLowerCase()),
  ];
}

/// One homework assignment (a lesson's worth of exercises).
class Assignment {
  /// Set on lessons written in the app; the same id in a later file replaces the lesson.
  final String? id;

  /// The file it was read from.
  final String file;
  final String title;

  /// Whether the title was written, rather than made from the exercises.
  final bool isTitled;
  final DateTime? date;
  final DateTime? due;
  final String? notes;
  final List<AssignmentItem> items;

  /// Undated, and from before the lessons of the other files (`older: true`).
  final bool older;

  const Assignment({
    required this.title,
    this.id,
    this.file = '',
    this.isTitled = true,
    this.date,
    this.due,
    this.notes,
    this.items = const [],
    this.older = false,
  });
}

/// A `set:` entry waiting for every file's variation sets.
class _SetRef {
  final Collection collection;
  final List<VariationDef> into;
  final int index;
  final String name;
  final String file;
  final int line;

  _SetRef(this.collection, this.into, this.index, this.name, this.file, this.line);
}

/// All collections, exercises and homework. See `docs/authoring.md` for the file format.
class Library {
  final List<Collection> collections = [];
  final List<Assignment> homework = [];
  final List<LibraryIssue> issues = [];

  /// The names every file (and the app) can use for changes.
  final Lingo lingo = Lingo();

  /// `- set: name` entries, filled in once every file is read.
  final List<_SetRef> _setRefs = [];

  Library._();

  Iterable<Exercise> get exercises => collections.expand((c) => c.exercises);

  Exercise? exercise(String fullId) {
    for (final e in exercises) {
      if (e.fullId == fullId) return e;
    }
    return null;
  }

  /// The collections that are books, in the order of the library.
  late final List<Collection> books = [
    for (final c in collections)
      if (c.isSource) c,
  ];

  List<String> get categories {
    final seen = <String>[];
    for (final c in collections) {
      if (c.visible && !seen.contains(c.category)) seen.add(c.category);
    }
    return seen;
  }

  /// Loads every `assets/library/*.yaml` file from [bundle].
  static Future<Library> load(AssetBundle bundle, {bool showcase = true}) async {
    final manifest = await AssetManifest.loadFromAssetBundle(bundle);
    final files = <String, String>{};
    for (final path in manifest.listAssets()) {
      if (path.startsWith('assets/library/') && (path.endsWith('.yaml') || path.endsWith('.yml'))) {
        files[path.substring('assets/library/'.length)] = await bundle.loadString(path);
      }
    }
    return Library.parse(files, showcase: showcase);
  }

  /// Parses library files (name → YAML text).
  factory Library.parse(Map<String, String> files, {bool showcase = true}) {
    final lib = Library._();
    final names = files.keys.toList()..sort();
    final pendingHomework = <(String, YamlList, num)>[];
    final pendingVariations = <(String, YamlNode)>[];
    for (final name in names) {
      try {
        final doc = loadYamlNode(files[name]!, sourceUrl: Uri.file(name));
        if (doc is! YamlMap) throw LibraryIssue(name, 1, 'expected a map with "collection:" or "homework:"');
        if (doc['homework'] != null) {
          final list = doc.nodes['homework'];
          if (list is! YamlList) throw LibraryIssue(name, _line(doc), '"homework" must be a list');
          final order = doc['order'];
          pendingHomework.add((name, list, order is num ? order : 100));
        }
        if (doc.nodes['lingo'] case final node?) lib._parseLingo(name, node);
        if (doc.nodes['variations-for'] case final node?) pendingVariations.add((name, node));
        if (doc['collection'] != null && doc['source'] != null) {
          throw LibraryIssue(name, _line(doc), 'a file is a "collection" or a "source", not both');
        }
        if (doc['collection'] != null || doc['source'] != null) lib._parseCollection(name, doc);
      } on YamlException catch (e) {
        lib.issues.add(LibraryIssue(name, (e.span?.start.line ?? 0) + 1, e.message));
      } on LibraryIssue catch (e) {
        lib.issues.add(e);
      }
    }
    lib._resolveSets();
    if (showcase) lib._addShowcase();
    for (final (name, node) in pendingVariations) {
      lib._addVariations(name, node);
    }
    lib._resolveBases();
    lib.collections.sort((a, b) => a.order != b.order ? a.order.compareTo(b.order) : a.title.compareTo(b.title));
    mergeSort(pendingHomework, compare: (a, b) => a.$3.compareTo(b.$3));
    for (final (name, list, _) in pendingHomework) {
      for (final lesson in lib._parseHomework(name, list)) {
        final same = lesson.id == null ? -1 : lib.homework.indexWhere((a) => a.id == lesson.id);
        same < 0 ? lib.homework.add(lesson) : lib.homework[same] = lesson;
      }
    }
    // Dated lessons come first (newest first); undated lessons keep the order of the files.
    mergeSort(
      lib.homework,
      compare: (a, b) {
        final byDate = (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0));
        return byDate != 0 || a.older == b.older ? byDate : (a.older ? 1 : -1);
      },
    );
    return lib;
  }

  /// `lingo`: names for changes, with `<inst>` where the instrument goes, if they take one.
  void _parseLingo(String file, YamlNode node) {
    if (node is! YamlMap) {
      issues.add(LibraryIssue(file, _line(node), '"lingo" must be a map of name: changes'));
      return;
    }
    for (final MapEntry(:key, :value) in node.nodes.entries) {
      final name = (key as YamlNode).value.toString();
      if (value is! YamlScalar || value.value == null) {
        issues.add(LibraryIssue(file, _line(key), '"$name" must be text with one change per line'));
        continue;
      }
      final term = Term(name: name, source: value.value.toString(), file: file, line: _contentLine(value));
      if (lingo.problemWith(term) case final problem?) {
        issues.add(LibraryIssue(file, _line(key), problem));
        continue;
      }
      try {
        // Before it is added: it can use the names above it, but not itself.
        Variation.parse(term.on('sn'), lingo: lingo);
      } on SourceError catch (e) {
        issues.add(LibraryIssue(file, term.line + e.line - 1, e.message, where: '"$name"'));
      }
      lingo.add(term);
    }
  }

  /// `variations-for`: variations added to exercises of other files, by their full ids.
  void _addVariations(String file, YamlNode node) {
    if (node is! YamlMap) {
      issues.add(LibraryIssue(file, _line(node), '"variations-for" must be a map of collection/exercise: variations'));
      return;
    }
    for (final MapEntry(:key, :value) in node.nodes.entries) {
      final id = (key as YamlNode).value.toString();
      try {
        final target = exercise(id);
        if (target == null) throw LibraryIssue(file, _line(key), _noExercise(id));
        if (!target.supportsVariations) throw LibraryIssue(file, _line(key), '"$id" is a fixed score; it cannot vary');
        for (final v in _variations(target.collection, value, file, sets: false)) {
          // The same variations may be both saved in the app and exported to the library folder.
          if (target.variations.any((o) => o.name == v.name && o.source.trim() == v.source.trim())) continue;
          target.variations.add(v.inFile(file));
        }
      } on LibraryIssue catch (e) {
        issues.add(e);
      }
    }
  }

  /// Connects the exercises made `from` others, now that all are known.
  void _resolveBases() {
    final derived = [
      for (final e in exercises)
        if (e.from != null) e,
    ];
    void fail(Exercise e, String message) {
      e.base = null;
      issues.add(e._baseIssue = LibraryIssue(e.file, e.from!.line, message, where: e.title));
    }

    for (final e in derived) {
      final base = exercise(e.from!.id);
      if (base == null) {
        fail(e, _noExercise(e.from!.id));
      } else if (!base.supportsVariations) {
        fail(e, '"${base.fullId}" is a fixed score; nothing can be made from it');
      } else {
        e.base = base;
      }
    }
    for (final e in derived) {
      final seen = {e};
      for (var b = e.base; b != null; b = b.base) {
        if (seen.add(b)) continue;
        fail(e, 'this exercise is made from itself');
        break;
      }
    }
    for (final e in derived) {
      final base = e.base;
      if (base == null) continue;
      final item = e.from!.item;
      if (item != null && (item < 1 || item > base.items.length)) {
        fail(
          e,
          base.hasItems
              ? '"item" must be a number from 1 to ${base.items.length}'
              : '"${base.fullId}" has no numbered items',
        );
      }
    }
    for (final e in derived) {
      // Through bases that have none of their own either.
      var b = e.base;
      while (b != null && b.variations.isEmpty) {
        b = b.base;
      }
      if (b != null && e.variations.isEmpty) e.variations.addAll([for (final v in b.variations) v.inFile(b.file)]);
    }
  }

  String _noExercise(String id) {
    final hint = suggest(id, exercises.map((e) => e.fullId));
    return 'no exercise "$id"${hint == null ? '' : ' (did you mean "$hint"?)'}; use collection/exercise ids';
  }

  void _addShowcase() {
    final c = Collection(
      this,
      id: 'showcase',
      file: '(built in)',
      title: 'Notation showcase',
      category: 'Reference',
      description: 'Every notation feature the renderer supports.',
      order: 1000,
    );
    for (final MapEntry(key: name, value: build) in sampleScores.entries) {
      c.exercises.add(
        Exercise(
          collection: c,
          id: name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-'),
          title: name,
          score: build,
          tags: const ['reference'],
        ),
      );
    }
    collections.add(c);
  }

  void _parseCollection(String file, YamlMap doc) {
    final id = file.replaceAll(RegExp(r'\.ya?ml$'), '');
    final isSource = doc['source'] != null;
    final c = Collection(
      this,
      id: id,
      file: file,
      title: _string(doc, isSource ? 'source' : 'collection', file)!,
      category: _string(doc, 'category', file) ?? (isSource ? 'Sources' : 'Exercises'),
      description: _string(doc, 'description', file),
      order: _number(doc, 'order', file)?.toInt() ?? (isSource ? 900 : 100),
      isSource: isSource,
      author: _string(doc, 'author', file),
    );
    final defaultTime = _meter(doc, file);
    try {
      c.layout = _layout(doc.nodes['layout'], file);
    } on LibraryIssue catch (e) {
      issues.add(e);
    }
    final parts = doc.nodes['parts'];
    if (parts is YamlMap) {
      for (final entry in parts.nodes.entries) {
        final name = (entry.key as YamlNode).value.toString();
        try {
          c.parts[name] = _part(name, entry.value, file, defaultTime);
        } on LibraryIssue catch (e) {
          issues.add(e);
        }
      }
    } else if (parts != null) {
      issues.add(LibraryIssue(file, _line(parts), '"parts" must be a map of name: tab'));
    }
    final cells = doc.nodes['cells'];
    if (cells != null) {
      for (final node in cells is YamlList ? cells.nodes : [cells]) {
        try {
          _cells(c, node, file, defaultTime);
        } on LibraryIssue catch (e) {
          issues.add(e);
        }
      }
    }
    final sets = doc.nodes['variation-sets'];
    if (sets is YamlMap) {
      for (final entry in sets.nodes.entries) {
        final name = (entry.key as YamlNode).value.toString();
        try {
          final list = _variations(c, entry.value, file, sets: false);
          c.variationSets[name] = [for (final v in list) v.inFile(file)];
        } on LibraryIssue catch (e) {
          issues.add(e);
        }
      }
    } else if (sets != null) {
      issues.add(LibraryIssue(file, _line(sets), '"variation-sets" must be a map of name: list of variations'));
    }
    final pages = doc.nodes['pages'];
    if (pages is YamlMap) {
      for (final entry in pages.nodes.entries) {
        final key = entry.key as YamlNode;
        try {
          final n = key.value;
          if (n is! int || n < 0) throw LibraryIssue(file, _line(key), 'pages are numbered, like "37:"');
          String? title;
          final node = entry.value;
          if (node is YamlMap) {
            title = _string(node, 'title', file);
            if (_number(node, 'tempo', file) case final tempo?) c.pageTempo[n] = tempo.toDouble();
            if (_layout(node.nodes['layout'], file, base: c.layout) case final layout?) c.pageLayout[n] = layout;
          }
          if (node is YamlMap && node['items'] != null) {
            _pageOfItems(c, n, node, file, _meter(node, file) ?? defaultTime);
          } else {
            c.parts['$n'] = _part('$n', node, file, defaultTime);
          }
          c.pages[n] = title;
        } on LibraryIssue catch (e) {
          issues.add(e);
        }
      }
    } else if (pages != null) {
      issues.add(LibraryIssue(file, _line(pages), '"pages" must be a map of page number: tab'));
    }
    if (isSource) {
      if (doc['exercises'] != null) {
        issues.add(LibraryIssue(file, _line(doc.nodes['exercises']!), 'a source has pages, not exercises'));
      }
      for (final n in c.pages.keys.toList()..sort()) {
        try {
          c.exercises.add(_pageExercise(c, n, doc, file));
        } on LibraryIssue catch (e) {
          issues.add(e);
        }
      }
      collections.add(c);
      return;
    }
    final exercises = doc.nodes['exercises'];
    if (exercises is YamlList) {
      for (final node in exercises.nodes) {
        try {
          c.exercises.add(_exercise(c, node, file, defaultTime));
        } on LibraryIssue catch (e) {
          issues.add(e);
        }
      }
    } else if (exercises != null) {
      issues.add(LibraryIssue(file, _line(exercises), '"exercises" must be a list'));
    }
    final ids = <String>{};
    for (final e in c.exercises) {
      if (!ids.add(e.id)) issues.add(LibraryIssue(file, e.line, 'duplicate exercise id "${e.id}"'));
    }
    collections.add(c);
  }

  PartDef _part(String name, YamlNode node, String file, TimeSignature? defaultTime) {
    if (node is YamlScalar) {
      final text = node.value.toString();
      final line = _contentLine(node);
      return PartDef(name, file, line, () => parseTab(text, time: defaultTime ?? TimeSignature.fourFour));
    }
    if (node is YamlMap) {
      final time = _meter(node, file) ?? defaultTime ?? TimeSignature.fourFour;
      final tab = node.nodes['tab'];
      if (tab is! YamlScalar) throw LibraryIssue(file, _line(node), 'part "$name" needs a "tab"');
      return PartDef(name, file, _contentLine(tab), () => parseTab(tab.value.toString(), time: time));
    }
    throw LibraryIssue(file, _line(node), 'part "$name" must be a tab (text) or a map with "tab"');
  }

  /// `cells: {name: 3s, grid: 16th, instrument: sn, items: [x.., .x.]}` defines parts
  /// `3s-1`, `3s-2`, ... (and `3s` for all of them in a row).
  void _cells(Collection c, YamlNode node, String file, TimeSignature? defaultTime) {
    if (node is! YamlMap) {
      throw LibraryIssue(file, _line(node), 'each "cells" entry needs name, grid, instrument and items');
    }
    final name = _string(node, 'name', file) ?? (throw LibraryIssue(file, _line(node), 'cells need a "name"'));
    final gridText = _string(node, 'grid', file) ?? '16th';
    final grid =
        parseGrid(gridText.toLowerCase()) ??
        (throw LibraryIssue(file, _line(node), '"$gridText" is not a grid (use 8th, 16th, triplet, ...)'));
    final instText = _string(node, 'instrument', file) ?? 'sn';
    final instrument =
        instrumentFor(instText) ?? (throw LibraryIssue(file, _line(node), 'unknown instrument "$instText"'));
    final items = node.nodes['items'];
    if (items is! YamlList) throw LibraryIssue(file, _line(node), 'cells need a list of "items" like [x.., .x.]');
    final time = _meter(node, file) ?? defaultTime ?? TimeSignature.fourFour;
    final names = <String>[];
    for (var k = 0; k < items.nodes.length; k++) {
      final item = items.nodes[k];
      final partName = '$name-${k + 1}';
      final text = item.value.toString();
      final line = _line(item);
      c.parts[partName] = PartDef(partName, file, line, () => parseCell(text, instrument, grid, time: time, line: 1));
      names.add(partName);
    }
    c.parts[name] = PartDef(name, file, _line(node), () {
      var p = c.parts[names.first]!.build();
      for (final n in names.skip(1)) {
        p = p.copyWith(
          hits: [...p.hits, ...c.parts[n]!.build().hits.map((h) => h.at(h.time + p.length))],
          length: p.length + c.parts[n]!.build().length,
        );
      }
      return p;
    });
  }

  Exercise _exercise(Collection c, YamlNode node, String file, TimeSignature? defaultTime) {
    if (node is! YamlMap) throw LibraryIssue(file, _line(node), 'each exercise must be a map with id, title and part');
    final line = _line(node);
    final id = _string(node, 'id', file) ?? (throw LibraryIssue(file, line, 'exercise needs an "id"'));
    final title = _string(node, 'title', file) ?? id;
    final time = _meter(node, file) ?? defaultTime;
    String? part = _string(node, 'part', file);
    var partLine = node.nodes['part'] == null ? line : _line(node.nodes['part']!);
    final tab = node.nodes['tab'];
    if (tab != null) {
      if (part != null) throw LibraryIssue(file, line, 'exercise "$id" has both "part" and "tab"; use one');
      final inline = '_${c.id}_$id';
      c.parts[inline] = _part(inline, tab, file, time);
      part = inline;
      partLine = _contentLine(tab);
    }
    BaseRef? from;
    if (node.nodes['from'] case final fromNode?) {
      final clash =
          const ['items', 'over'].where((k) => node[k] != null).firstOrNull ?? (part == null ? null : 'part or tab');
      if (clash != null) {
        throw LibraryIssue(file, _line(fromNode), 'exercise "$id" has both "from" and "$clash"; use one');
      }
      final item = node['item'];
      if (item is! int?) throw LibraryIssue(file, _line(node.nodes['item']!), '"item" must be a number');
      from = (id: fromNode.value.toString(), item: item, line: _line(fromNode));
    }
    final items = <ExerciseItem>[];
    final itemNodes = node.nodes['items'];
    if (itemNodes != null) {
      if (part != null) throw LibraryIssue(file, line, 'exercise "$id" has both "items" and a part or tab; use one');
      if (itemNodes is! YamlList || itemNodes.nodes.isEmpty) {
        throw LibraryIssue(file, _line(itemNodes), '"items" must be a list of tabs or parts');
      }
      for (final n in itemNodes.nodes) {
        items.add(_item(c, id, items.length + 1, n, file, time));
      }
    }
    String? over;
    var overLine = line;
    final overNode = node.nodes['over'];
    if (overNode != null) {
      if (items.isEmpty) throw LibraryIssue(file, _line(overNode), '"over" only applies to exercises with "items"');
      (over, overLine) = _partOrTab(c, '_${c.id}_${id}_over', overNode, file, time);
    }
    final variations = _variations(c, node.nodes['variations'], file);
    final tags = node['tags'];
    return Exercise(
      collection: c,
      id: id,
      title: title,
      description: _string(node, 'description', file)?.trim(),
      level: _number(node, 'level', file)?.toInt(),
      tempo: _number(node, 'tempo', file)?.toDouble(),
      tags: tags is List ? [for (final t in tags) t.toString()] : (tags == null ? const [] : [tags.toString()]),
      variations: variations,
      line: line,
      from: from,
      part: part,
      partLine: partLine,
      items: items,
      over: over,
      overLine: overLine,
      layout: _layout(node.nodes['layout'], file, base: c.layout) ?? c.layout,
      pad: _kit(node, file),
      prepare: switch (node.nodes['do']) {
        null => null,
        final YamlScalar s => VariationDef(name: 'Exercise', source: s.value.toString(), line: _contentLine(s)),
        final n => throw LibraryIssue(file, _line(n), '"do" must be text with one change per line'),
      },
    );
  }

  /// A list of variations: bare lines, maps with `do`, and (when [sets]) `set: name` entries
  /// that bring in a variation set from this or another file.
  List<VariationDef> _variations(Collection c, YamlNode? vs, String file, {bool sets = true}) {
    final variations = <VariationDef>[];
    if (vs == null) return variations;
    if (vs is! YamlList) throw LibraryIssue(file, _line(vs), '"variations" must be a list');
    for (final v in vs.nodes) {
      if (v is YamlScalar) {
        // A bare line is its own name.
        variations.add(VariationDef(name: v.value.toString(), source: v.value.toString(), line: _line(v)));
      } else if (v is YamlMap && v['set'] != null) {
        if (!sets) throw LibraryIssue(file, _line(v), 'a set cannot be used here');
        _setRefs.add(_SetRef(c, variations, variations.length, v['set'].toString(), file, _line(v)));
      } else if (v is YamlMap) {
        final source = v.nodes['do'];
        if (source is! YamlScalar) throw LibraryIssue(file, _line(v), 'variation needs a "do" with the changes');
        variations.add(
          VariationDef(
            name: _string(v, 'name', file) ?? _firstLine(source.value.toString()),
            description: _string(v, 'description', file),
            source: source.value.toString(),
            line: _contentLine(source),
          ),
        );
      }
    }
    return variations;
  }

  /// Fills in `set:` entries, now that every file's sets are known.
  void _resolveSets() {
    // Last first, so earlier positions in the same list stay valid.
    for (final ref in _setRefs.reversed) {
      final slash = ref.name.lastIndexOf('/');
      final owner = slash < 0
          ? ref.collection
          : collections.where((c) => c.id == ref.name.substring(0, slash)).firstOrNull;
      final setName = ref.name.substring(slash + 1);
      final set = owner?.variationSets[setName];
      if (set == null) {
        final known = [
          for (final c in collections)
            for (final s in c.variationSets.keys) c == ref.collection ? s : '${c.id}/$s',
        ];
        final hint = suggest(ref.name, known);
        issues.add(
          LibraryIssue(
            ref.file,
            ref.line,
            'no variation set named "${ref.name}"${hint == null ? '' : ' (did you mean "$hint"?)'}',
          ),
        );
        continue;
      }
      ref.into.insertAll(ref.index, set);
    }
    _setRefs.clear();
  }

  /// A page with `items` (and maybe `over`): part `12.3` is item 3 (over the `over` part), and
  /// part `12` is every item in a row, each labelled like "12.3".
  void _pageOfItems(Collection c, int n, YamlMap node, String file, TimeSignature? time) {
    if (node['tab'] != null) throw LibraryIssue(file, _line(node), 'page $n has both "items" and a "tab"; use one');
    final list = node.nodes['items'];
    if (list is! YamlList || list.nodes.isEmpty) {
      throw LibraryIssue(file, _line(list!), '"items" must be a list of tabs or parts');
    }
    final items = <ExerciseItem>[];
    for (final item in list.nodes) {
      items.add(_item(c, '$n', items.length + 1, item, file, time));
    }
    c.pageItems[n] = items;
    final overNode = node.nodes['over'];
    if (overNode != null) c.pageOver[n] = _partOrTab(c, '_${c.id}_${n}_over', overNode, file, time);
    for (final it in items) {
      c.parts['$n.${it.number}'] = PartDef('$n.${it.number}', file, it.line, () => _pageItem(c, n, it.number));
    }
    c.parts['$n'] = PartDef('$n', file, items.first.line, () {
      Pattern? all;
      for (final it in items) {
        final p = _pageItem(c, n, it.number).fitted().labelled('$n.${it.number}');
        all = all == null ? p : all.then(p);
      }
      return all!;
    });
  }

  /// Item [k] of page [n], layered over the page's `over` part.
  Pattern _pageItem(Collection c, int n, int k) {
    final it = c.pageItems[n]![k - 1];
    final where = '${c.pageTitle(n)} › ${it.label}';
    var p = resolvePart(it.part, c, file: c.file, line: it.line, where: where);
    final over = c.pageOver[n];
    if (over != null) p = p.layer(resolvePart(over.$1, c, file: c.file, line: over.$2, where: where));
    return p;
  }

  /// A page of a source, to open on its own with the source's tempo, layout and variations.
  Exercise _pageExercise(Collection c, int n, YamlMap doc, String file) {
    final tags = doc['tags'];
    final items = c.pageItems[n];
    return Exercise(
      collection: c,
      id: '$n',
      title: c.pageTitle(n),
      description: c.author == null ? null : '${c.title}, by ${c.author}.',
      level: _number(doc, 'level', file)?.toInt(),
      tempo: c.pageTempo[n] ?? _number(doc, 'tempo', file)?.toDouble(),
      tags: tags is List ? [for (final t in tags) t.toString()] : const [],
      variations: _variations(c, doc.nodes['variations'], file),
      line: _line(doc.nodes['pages']!),
      part: items == null ? '$n' : null,
      partLine: items == null ? c.parts['$n']!.line : 1,
      items: items ?? const [],
      over: c.pageOver[n]?.$1,
      overLine: c.pageOver[n]?.$2 ?? 1,
      layout: c.pageLayout[n] ?? c.layout,
      pad: _kit(doc, file),
    );
  }

  /// `kit: pad` or `kit: drums` (the default).
  bool _kit(YamlMap node, String file) {
    final kit = node['kit'];
    if (kit == null) return false;
    return switch (kit.toString().toLowerCase()) {
      'pad' || 'practice pad' => true,
      'drums' || 'drum set' || 'drumset' || 'kit' => false,
      _ => throw LibraryIssue(file, _line(node.nodes['kit']!), 'kit must be "pad" or "drums"'),
    };
  }

  /// `layout: {bars-per-line: 4, staff: two-lines}`; a bar count implies even bars. Options not
  /// given come from [base] (the file's layout, under an exercise's or a page's).
  BarLayout? _layout(YamlNode? node, String file, {BarLayout? base}) {
    if (node == null) return null;
    if (node is! YamlMap) {
      throw LibraryIssue(file, _line(node), 'layout must be a map like "bars-per-line: 4"');
    }
    const keys = {'even-bars', 'bars-per-line', 'proportional', 'staff'};
    for (final k in node.nodes.keys) {
      if (!keys.contains((k as YamlNode).value)) {
        throw LibraryIssue(file, _line(k), 'unknown layout option "${k.value}" (use ${keys.join(', ')})');
      }
    }
    bool? flag(String key) {
      final v = node[key];
      if (v != null && v is! bool) throw LibraryIssue(file, _line(node.nodes[key]!), '$key must be true or false');
      return v as bool?;
    }

    final perLine = node['bars-per-line'];
    if (perLine != null && (perLine is! int || perLine < 1 || perLine > 16)) {
      throw LibraryIssue(file, _line(node.nodes['bars-per-line']!), 'bars-per-line must be a number from 1 to 16');
    }
    final staffNode = node.nodes['staff'];
    final staff = switch (staffNode?.value) {
      null => base?.staff,
      'five-lines' => DrumStaff.fiveLines,
      'two-lines' => DrumStaff.twoLines,
      _ => throw LibraryIssue(file, _line(staffNode!), 'staff must be "five-lines" or "two-lines"'),
    };
    return BarLayout(
      even: flag('even-bars') ?? (perLine != null || (base?.even ?? false)),
      perLine: perLine as int? ?? base?.perLine ?? 0,
      proportional: flag('proportional') ?? base?.proportional ?? false,
      staff: staff,
    );
  }

  /// An item is a tab (text with `|`), a part expression, or a map with `tab` or `part`
  /// and an optional `title`.
  ExerciseItem _item(Collection c, String id, int number, YamlNode node, String file, TimeSignature? time) {
    String? title;
    var source = node;
    if (node is YamlMap) {
      title = _string(node, 'title', file);
      source =
          node.nodes['tab'] ??
          node.nodes['part'] ??
          (throw LibraryIssue(file, _line(node), 'item $number needs a "tab" or a "part"'));
    }
    final (part, line) = _partOrTab(c, '_${c.id}_${id}_$number', source, file, time);
    return ExerciseItem(number: number, title: title, part: part, line: line);
  }

  /// Text with `|` is an inline tab (registered as part [inlineName]); anything else is a
  /// part expression. Returns the expression and its line.
  (String, int) _partOrTab(Collection c, String inlineName, YamlNode node, String file, TimeSignature? time) {
    if (node is! YamlScalar) throw LibraryIssue(file, _line(node), 'expected a tab or a part name');
    final text = node.value.toString();
    if (!text.contains('|')) return (text.trim(), _line(node));
    c.parts[inlineName] = _part(inlineName, node, file, time);
    return (inlineName, _contentLine(node));
  }

  /// Reads homework (a library file with only that) against this library, without adding it.
  ({List<AssignmentItem> items, List<LibraryIssue> issues}) readHomework(String yaml, {String file = ''}) {
    final before = issues.length;
    final lessons = _parseHomework(file, (loadYamlNode(yaml) as YamlMap).nodes['homework']! as YamlList).toList();
    final found = issues.sublist(before);
    issues.length = before;
    return (items: [for (final l in lessons) ...l.items], issues: found);
  }

  Iterable<Assignment> _parseHomework(String file, YamlList list) sync* {
    for (final node in list.nodes) {
      try {
        if (node is! YamlMap) throw LibraryIssue(file, _line(node), 'each assignment must be a map');
        _checkKeys(node, _lessonKeys, file);
        final itemsNode = node.nodes['items'];
        final items = [
          for (final item in itemsNode is YamlList ? itemsNode.nodes : const <YamlNode>[])
            ..._homeworkItems(item, file),
        ];
        yield Assignment(
          id: _string(node, 'id', file),
          file: file,
          title: _string(node, 'title', file) ?? _assignmentTitle(items),
          isTitled: node['title'] != null,
          date: _date(node, 'date', file),
          due: _date(node, 'due', file),
          notes: _string(node, 'notes', file)?.trim(),
          items: items,
          older: node['older'] == true,
        );
      } on LibraryIssue catch (e) {
        issues.add(e);
      }
    }
  }

  /// A label for a lesson without a title: "The New Breed p. 16 · Mini-Monster p. 13, 15".
  static String _assignmentTitle(List<AssignmentItem> items) {
    final pages = <String, Set<int>>{};
    for (final item in items) {
      final e = item.exercise;
      final of = pages.putIfAbsent(
        e == null ? item.exerciseId : (e.page == null ? e.title : e.collection.title),
        () => {},
      );
      if (e?.page case final page?) of.add(page);
    }
    if (pages.isEmpty) return 'Homework';
    return [for (final MapEntry(:key, :value) in pages.entries) value.isEmpty ? key : '$key p. ${value.join(', ')}']
        .join(' · ');
  }

  static const _lessonKeys = {'id', 'older', 'title', 'date', 'due', 'notes', 'items'};
  static const _homeworkKeys = {'exercise', 'item', 'variations', 'start', 'do', 'tempo', 'note', 'swap-hands'};

  /// Reports keys of [map] that mean nothing, which are otherwise easy to miss.
  void _checkKeys(YamlMap map, Set<String> known, String file) {
    for (final key in map.nodes.keys.cast<YamlNode>()) {
      final name = key.value.toString();
      if (known.contains(name)) continue;
      final hint = suggest(name, known);
      issues.add(LibraryIssue(file, _line(key), 'unknown "$name"${hint == null ? '' : ' (did you mean "$hint"?)'}'));
    }
  }

  /// One entry of a lesson: an item for every page it names, and for every version written out
  /// in its `variations`.
  List<AssignmentItem> _homeworkItems(YamlNode node, String file) {
    if (node is! YamlMap) throw LibraryIssue(file, _line(node), 'each item needs an "exercise"');
    _checkKeys(node, _homeworkKeys, file);
    final named =
        _string(node, 'exercise', file) ?? (throw LibraryIssue(file, _line(node), 'item needs an "exercise"'));
    final out = <AssignmentItem>[];
    for (var id in _homeworkIds(named, file, _line(node))) {
      Object? number = node['item'];
      // `book/12.3`: exercise 3 on page 12.
      final dotted = RegExp(r'^(.+)\.(\d+)$').firstMatch(id);
      if (this.exercise(id) == null && dotted != null && this.exercise(dotted[1]!) != null) {
        id = dotted[1]!;
        number = int.parse(dotted[2]!);
      }
      final exercise = this.exercise(id);
      if (exercise == null) issues.add(LibraryIssue(file, _line(node), _noExercise(id)));
      final count = exercise?.items.length;
      final item = number is int && count != null && number >= 1 && number <= count ? number : null;
      if (number != null && item == null && (number is! int || count != null)) {
        issues.add(
          LibraryIssue(
            file,
            _line(node.nodes['item'] ?? node),
            count == 0 ? '"$id" has no numbered items' : '"item" must be a number from 1 to ${count ?? '?'}',
          ),
        );
      }
      final (:names, :versions) = _homeworkVariations(node.nodes['variations'], id, exercise, file);
      final startText = _string(node, 'start', file);
      final start = startText == null ? null : _written(startText, _contentLine(node.nodes['start']!), file);
      final endText = _string(node, 'do', file);
      final end = endText == null ? null : _written(endText, _contentLine(node.nodes['do']!), file);
      final tempo = node['tempo'];
      if (tempo is! num?) throw LibraryIssue(file, _line(node.nodes['tempo']!), '"tempo" must be a number, like 75');
      final swapHands = node['swap-hands'] ?? false;
      if (swapHands is! bool) {
        throw LibraryIssue(file, _line(node.nodes['swap-hands']!), '"swap-hands" must be true or false');
      }
      final note = _string(node, 'note', file)?.trim();
      for (final version in versions.isEmpty ? const [null] : versions) {
        for (final swapped in [false, if (swapHands) true]) {
          out.add(
            AssignmentItem(
              exerciseId: id,
              exercise: exercise,
              item: item,
              entry: _line(node),
              start: start,
              handsSwapped: swapped,
              variations: names,
              changes: [
                ?start,
                if (version != null && version.source.trim().isNotEmpty) version,
                ?end,
                if (swapped) _written('lead left', _line(node), file, name: 'Swap hands'),
              ],
              tempo: tempo?.toDouble(),
              note: note,
            ),
          );
        }
      }
    }
    return out;
  }

  /// The exercises [text] names: one, or several pages of a book (`book/13, 15-17`).
  List<String> _homeworkIds(String text, String file, int line) {
    final isList = text.contains(RegExp('[,-]')) && exercise(text) == null;
    if (!isList || _pageList.firstMatch(text)?[1] == null) return [text];
    try {
      final (owner, numbers) = _pagesIn(text, file: file, line: line);
      return [for (final n in numbers) '${owner.id}/$n'];
    } on LibraryIssue catch (e) {
      issues.add(e);
      return const [];
    }
  }

  /// The `variations` of a homework item: names of variations [exercise] has, which stack, and
  /// changes written out on the spot, each a version of its own.
  ({List<String> names, List<VariationDef> versions}) _homeworkVariations(
    YamlNode? node,
    String id,
    Exercise? exercise,
    String file,
  ) {
    final names = <String>[];
    final versions = <VariationDef>[];
    for (final v in node is YamlList ? node.nodes : [?node]) {
      if (v is YamlMap) {
        final source =
            _string(v, 'do', file) ??
            (throw LibraryIssue(file, _line(v), 'a variation written here needs a "do" with the changes'));
        versions.add(_written(source, _contentLine(v.nodes['do']!), file, name: _string(v, 'name', file)));
        continue;
      }
      if (v.value == null) {
        // An empty "-": the version with nothing added.
        if (node is YamlList) versions.add(_written('', _line(v), file));
        continue;
      }
      final text = v.value.toString();
      if (exercise?.variations.any((o) => o.name.toLowerCase() == text.toLowerCase()) ?? false) {
        names.add(text);
        continue;
      }
      // Several lines can only be changes; their problems are found when they are applied.
      if (!text.trim().contains('\n')) {
        try {
          Variation.parse(text, lingo: lingo);
        } on SourceError catch (e) {
          names.add(text);
          if (exercise != null) {
            issues.add(
              LibraryIssue(
                file,
                _line(v),
                '"$id" has no variation named "${text.trim()}", and it is not a change either: ${e.message}',
              ),
            );
          }
          continue;
        }
      }
      versions.add(_written(text, _contentLine(v), file));
    }
    return (names: names, versions: versions);
  }

  static VariationDef _written(String source, int line, String file, {String? name}) =>
      VariationDef(name: name ?? _firstLine(source), source: source, line: line, file: file);

  final Map<Collection, VariationContext> _contexts = {};

  /// Variation context for exercises of [c]: its own parts by name, every part as
  /// `collection/part`. Only for a library that is fully read.
  VariationContext contextFor(Collection c) => _contexts[c] ??= VariationContext(
    parts: {
      for (final other in collections)
        for (final p in other.parts.values) '${other.id}/${p.name}': p.build,
      for (final p in c.parts.values) p.name: p.build,
    },
    lingo: lingo,
  );

  /// Resolves `a`, `a + b` (together), `a then b` (in a row), `a x2`, `cells-*` (all
  /// matching parts in a row), and `collection/part`.
  static final _pageList = RegExp(
    r'^(?:([\w.-]+)/)?(\d+(?:\.\d+)?(?:\s*-\s*\d+)?(?:\s*,\s*\d+(?:\.\d+)?(?:\s*-\s*\d+)?)*)$',
  );

  /// `syncopation/37-38, 40` or `grooves/12.1-4`: the pages (or a page's numbered exercises) in
  /// a row, each starting with a boxed "p. 37" (or "12.1").
  /// A range takes the pages the source has in it, so it can skip over missing ones.
  Pattern _joinPages(String text, Collection c, {required String file, required int line, String? where}) {
    final (owner, numbers) = _pagesIn(text, from: c, file: file, line: line, where: where);
    Pattern? joined;
    for (final n in numbers) {
      final part = owner.parts[n]!.build();
      final page = n.contains('.')
          ? part.labelled(n)
          : owner.pageItems.containsKey(int.parse(n))
          ? part
          : part.labelled('p. $n');
      joined = joined == null ? page : joined.then(page);
    }
    return joined!;
  }

  /// What a page list names: the file it is in ([from] when it doesn't say), and its pages
  /// ("37") and numbered exercises ("12.1").
  (Collection, List<String>) _pagesIn(
    String text, {
    Collection? from,
    required String file,
    required int line,
    String? where,
  }) {
    final m = _pageList.firstMatch(text)!;
    final owner = m[1] == null ? from : collections.where((o) => o.id == m[1]).firstOrNull;
    if (owner == null) {
      final hint = suggest(m[1]!, [for (final o in collections) o.id]);
      throw LibraryIssue(
        file,
        line,
        'no file named "${m[1]}"${hint == null ? '' : ' (did you mean "$hint"?)'}',
        where: where,
      );
    }
    final numbers = <String>[];
    for (final range in m[2]!.split(',')) {
      final dot = RegExp(r'^\s*(\d+)\.(\d+)(?:\s*-\s*(\d+))?\s*$').firstMatch(range);
      if (dot != null) {
        final page = int.parse(dot[1]!);
        final items = owner.pageItems[page];
        if (items == null) {
          throw LibraryIssue(
            file,
            line,
            owner.pages.containsKey(page)
                ? 'page $page of ${owner.id} has no numbered exercises'
                : '${owner.id} has no page $page',
            where: where,
          );
        }
        final first = int.parse(dot[2]!), last = int.parse(dot[3] ?? dot[2]!);
        if (first < 1 || last > items.length || first > last) {
          throw LibraryIssue(file, line, 'page $page of ${owner.id} has exercises 1 to ${items.length}', where: where);
        }
        for (var k = first; k <= last; k++) {
          numbers.add('$page.$k');
        }
        continue;
      }
      final ends = range.split('-').map((e) => int.parse(e.trim())).toList();
      if (ends.length == 1) {
        if (!owner.pages.containsKey(ends.first)) {
          throw LibraryIssue(file, line, '${owner.id} has no page ${ends.first}', where: where);
        }
        numbers.add('${ends.first}');
      } else {
        final inRange = (owner.pages.keys.where((k) => k >= ends.first && k <= ends.last).toList()..sort());
        if (inRange.isEmpty) {
          throw LibraryIssue(file, line, '${owner.id} has no pages ${ends.first}-${ends.last}', where: where);
        }
        numbers.addAll(inRange.map((n) => '$n'));
      }
    }
    return (owner, numbers);
  }

  Pattern resolvePart(String expr, Collection c, {required String file, required int line, String? where}) {
    final parts = contextFor(c).parts;
    Pattern one(String name) {
      var n = name.trim();
      var times = 1;
      final m = RegExp(r'^(.*?)\s*[x×](\d+)$').firstMatch(n);
      if (m != null) {
        n = m[1]!;
        times = int.tryParse(m[2]!) ?? 0;
        if (times < 1 || times > 100) {
          throw LibraryIssue(file, line, '"$name" can be repeated 1 to 100 times', where: where);
        }
      }
      Pattern p;
      if (n.endsWith('*')) {
        final prefix = n.substring(0, n.length - 1);
        final matches = c.parts.keys.where((k) => k.startsWith(prefix) && !k.startsWith('_')).toList();
        if (matches.isEmpty) throw LibraryIssue(file, line, 'no parts match "$n"', where: where);
        p = parts[matches.first]!();
        for (final k in matches.skip(1)) {
          p = p.then(parts[k]!());
        }
      } else if (parts[n] == null && _pageList.hasMatch(n)) {
        p = _joinPages(n, c, file: file, line: line, where: where);
      } else {
        final build = parts[n];
        if (build == null) {
          final hint = suggest(n, parts.keys);
          throw LibraryIssue(
            file,
            line,
            'no part named "$n"${hint == null ? '' : ' (did you mean "$hint"?)'}',
            where: where,
          );
        }
        p = build();
      }
      return times > 1 ? p.fitted().repeated(times) : p;
    }

    Pattern? result;
    for (final seq in expr.split(RegExp(r'\s+then\s+'))) {
      Pattern? layered;
      for (final name in seq.split('+')) {
        final p = one(name);
        layered = layered == null ? p : layered.layer(p);
      }
      result = result == null ? layered : result.then(layered!);
    }
    return result!;
  }

  /// Builds every exercise and every variation, collecting problems.
  List<LibraryIssue> validate() {
    final out = [...issues];
    for (final check in _checks(out)) {
      check();
    }
    return _distinct(out);
  }

  /// [validate], a little at a time so the app stays responsive. Stops when [keepGoing] is
  /// false, returning null.
  Future<List<LibraryIssue>?> validateGradually(bool Function() keepGoing) async {
    const slice = Duration(milliseconds: 4);
    final out = [...issues];
    final watch = Stopwatch()..start();
    for (final check in _checks(out)) {
      if (watch.elapsed >= slice) {
        await Future<void>.delayed(Duration.zero);
        if (!keepGoing()) return null;
        watch.reset();
      }
      check();
    }
    return _distinct(out);
  }

  /// One check per part, exercise and variation, each adding its problems to [out].
  Iterable<void Function()> _checks(List<LibraryIssue> out) sync* {
    void attempt(Exercise? e, void Function() build) {
      try {
        build();
      } on LibraryIssue catch (issue) {
        out.add(issue);
      } catch (error) {
        if (e == null) rethrow;
        out.add(LibraryIssue(e.file, e.line, 'could not build: $error', where: e.title));
      }
    }

    for (final c in collections) {
      for (final p in c.parts.values) {
        yield () => attempt(null, () => p.build().toScore());
      }
      for (final e in c.exercises) {
        yield () => attempt(e, e.build);
        for (final v in e.variations) {
          yield () => attempt(e, () => e.build(applied: [v]));
        }
      }
    }
    for (final lesson in homework) {
      for (final item in lesson.items) {
        final e = item.exercise;
        if (e == null || item.changes.isEmpty) continue;
        final number = item.item;
        yield () => attempt(
          e,
          () => e.build(applied: [...item.variationDefs, ...item.changes], item: number == null ? null : number - 1),
        );
      }
    }
  }

  static List<LibraryIssue> _distinct(List<LibraryIssue> issues) {
    final seen = <String>{};
    return [
      for (final i in issues)
        if (seen.add(i.toString())) i,
    ];
  }
}

String _firstLine(String text) => text.split('\n').first;

int _line(YamlNode node) => node.span.start.line + 1;

/// First line of a scalar's text (the line after `|` for block scalars).
int _contentLine(YamlNode node) {
  final style = node is YamlScalar ? node.style : null;
  final block = style == ScalarStyle.LITERAL || style == ScalarStyle.FOLDED;
  return _line(node) + (block ? 1 : 0);
}

String? _string(YamlMap map, String key, String file) {
  final v = map.nodes[key];
  if (v == null || v.value == null) return null;
  if (v is! YamlScalar) throw LibraryIssue(file, _line(v), '"$key" must be text');
  return v.value.toString();
}

num? _number(YamlMap map, String key, String file) {
  final value = map[key];
  if (value is num?) return value;
  throw LibraryIssue(file, _line(map.nodes[key]!), '$key must be a number');
}

TimeSignature? _meter(YamlMap map, String file) {
  final node = map.nodes['time'];
  if (node == null) return null;
  try {
    return parseMeter(node.value.toString());
  } on SourceError catch (e) {
    throw LibraryIssue(file, _line(node), e.message);
  }
}

DateTime? _date(YamlMap map, String key, String file) {
  final text = _string(map, key, file);
  if (text == null) return null;
  return DateTime.tryParse(text) ??
      (throw LibraryIssue(file, _line(map.nodes[key]!), '"$text" is not a date like 2026-12-01'));
}
