import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'saved_homework.dart';

export 'saved_homework.dart';

/// An exercise written in the app: a [tab], or [changes] to another exercise ([from]).
@immutable
class SavedExercise {
  /// Unique among the saved exercises; stays the same when the title changes.
  final String id;
  final String title;
  final String? description;
  final double? tempo;

  /// Written in [time] (like `6/8`), 4/4 when null.
  final String? tab;
  final String? time;

  /// The full id of the exercise it changes, and which of its numbered items (1-based).
  final String? from;
  final int? item;
  final String? changes;

  const SavedExercise({
    required this.id,
    required this.title,
    this.description,
    this.tempo,
    this.tab,
    this.time,
    this.from,
    this.item,
    this.changes,
  });

  Map<String, Object> _encode() => {
    'id': id,
    'title': title,
    'description': ?description,
    'tempo': ?tempo,
    'tab': ?tab,
    'time': ?time,
    'from': ?from,
    'item': ?item,
    'changes': ?changes,
  };

  static SavedExercise _decode(Map<String, Object?> json) => SavedExercise(
    id: json['id']! as String,
    title: json['title']! as String,
    description: json['description'] as String?,
    tempo: (json['tempo'] as num?)?.toDouble(),
    tab: json['tab'] as String?,
    time: json['time'] as String?,
    from: json['from'] as String?,
    item: json['item'] as int?,
    changes: json['changes'] as String?,
  );
}

/// A variation added to an exercise in the app.
typedef SavedVariation = ({String name, String source});

/// How many things [UserLibrary.addAll] added, and the names of those it [kept] as they were because
/// the other library had them differently.
class MergedLibrary {
  final int exercises;
  final int variations;
  final int lessons;
  final List<String> kept;

  const MergedLibrary({required this.exercises, required this.variations, required this.lessons, required this.kept});

  int get added => exercises + variations + lessons;
}

/// The exercises, variations and homework written in the app. They join the library as one more file
/// ([toYaml]), which can also be exported to use anywhere the library files can.
class UserLibrary extends ChangeNotifier {
  static const collectionId = 'my-exercises';
  static const fileName = '$collectionId.yaml';
  static const _key = 'userLibrary';

  final List<SavedExercise> _exercises = [];

  /// By the full id of the exercise they belong to.
  final Map<String, List<SavedVariation>> _variations = {};

  /// Newest first.
  final List<SavedLesson> _lessons = [];
  SharedPreferences? _prefs;

  UserLibrary();

  /// What [toJson] wrote. Throws when it is anything else.
  factory UserLibrary.fromJson(Map<String, Object?> json) => UserLibrary().._read(json);

  List<SavedExercise> get exercises => List.unmodifiable(_exercises);

  List<SavedLesson> get lessons => List.unmodifiable(_lessons);

  bool get isEmpty => _exercises.isEmpty && _variations.isEmpty && _lessons.isEmpty;

  SavedExercise? exercise(String id) => _exercises.where((e) => e.id == id).firstOrNull;

  SavedLesson? lesson(String? id) => _lessons.where((l) => l.id == id).firstOrNull;

  Future<void> load() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      final text = p.getString(_key);
      if (text == null) return;
      try {
        _read(jsonDecode(text) as Map<String, Object?>);
      } catch (e) {
        // Keep what can't be read, rather than writing over it with the next save.
        debugPrint('Saved exercises not readable, kept in $_key.unreadable: $e');
        await p.setString('$_key.unreadable', text);
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Saved exercises not loaded: $e');
    }
  }

  /// Nothing is added when any of it can't be read.
  void _read(Map<String, Object?> json) {
    final exercises = [for (final e in json['exercises']! as List) SavedExercise._decode(e as Map<String, Object?>)];
    final variations = {
      for (final MapEntry(:key, :value) in (json['variations']! as Map<String, Object?>).entries)
        key: [
          for (final v in (value! as List).cast<Map<String, Object?>>())
            (name: v['name']! as String, source: v['source']! as String),
        ],
    };
    final lessons = [
      for (final l in json['lessons'] as List? ?? const []) SavedLesson.fromJson(l as Map<String, Object?>),
    ];
    _exercises.addAll(exercises);
    _variations.addAll(variations);
    _lessons.addAll(lessons);
  }

  Map<String, Object> toJson() => {
    'exercises': [for (final e in _exercises) e._encode()],
    'variations': {
      for (final MapEntry(:key, :value) in _variations.entries)
        key: [
          for (final v in value) {'name': v.name, 'source': v.source},
        ],
    },
    if (_lessons.isNotEmpty) 'lessons': [for (final l in _lessons) l.toJson()],
  };

  void _changed() {
    _prefs?.setString(_key, jsonEncode(toJson()));
    notifyListeners();
  }

  /// Adds what [other] has and this doesn't. Nothing here is changed: an exercise or variation that is
  /// different in [other] stays as it is here. A lesson that is different is added next to this one's,
  /// since two devices number their lessons alike.
  MergedLibrary addAll(UserLibrary other) {
    var exercises = 0, variations = 0, lessons = 0;
    final kept = <String>[];
    for (final e in other._exercises) {
      final mine = exercise(e.id);
      if (mine == null) {
        _exercises.add(e);
        exercises++;
      } else if (jsonEncode(mine._encode()) != jsonEncode(e._encode())) {
        kept.add(e.title);
      }
    }
    for (final MapEntry(key: id, value: list) in other._variations.entries) {
      for (final v in list) {
        final mine = _variations[id]?.where((m) => m.name.toLowerCase() == v.name.toLowerCase()).firstOrNull;
        if (mine == null) {
          (_variations[id] ??= []).add(v);
          variations++;
        } else if (mine.source != v.source) {
          kept.add('${v.name} ($id)');
        }
      }
    }
    // By what is in them, wherever they are in the list.
    String content(SavedLesson l) => jsonEncode(l.withId('').withOlder(false).toJson());
    final known = {for (final l in _lessons) content(l)};
    for (final l in other._lessons) {
      if (!known.add(content(l))) continue;
      final added = lesson(l.id) == null ? l : l.withId(newLessonId());
      final firstOlder = _lessons.indexWhere((l) => l.older);
      _lessons.insert(l.older || firstOlder < 0 ? _lessons.length : firstOlder, added);
      lessons++;
    }
    final merged = MergedLibrary(exercises: exercises, variations: variations, lessons: lessons, kept: kept);
    if (merged.added > 0) _changed();
    return merged;
  }

  /// An unused id for a new exercise called [title].
  String newId(String title) {
    final slug = title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
    final base = slug.isEmpty ? 'exercise' : slug;
    var id = base;
    for (var n = 2; exercise(id) != null; n++) {
      id = '$base-$n';
    }
    return id;
  }

  /// Adds [e], or replaces the one with its id.
  void saveExercise(SavedExercise e) {
    final at = _exercises.indexWhere((o) => o.id == e.id);
    if (at < 0) {
      _exercises.add(e);
    } else {
      _exercises[at] = e;
    }
    _changed();
  }

  /// Deletes the exercise and the variations added to it.
  void deleteExercise(String id) {
    _exercises.removeWhere((e) => e.id == id);
    _variations.remove('$collectionId/$id');
    _changed();
  }

  /// Adds a variation to [exercise] (a full id), in the place of the one called [replacing].
  void saveVariation(String exercise, SavedVariation variation, {String? replacing}) {
    final list = _variations[exercise] ??= [];
    final at = replacing == null ? -1 : list.indexWhere((v) => v.name == replacing);
    if (at < 0) {
      list.add(variation);
    } else {
      list[at] = variation;
    }
    _changed();
  }

  void deleteVariation(String exercise, String name) {
    final list = _variations[exercise];
    if (list == null) return;
    list.removeWhere((v) => v.name == name);
    if (list.isEmpty) _variations.remove(exercise);
    _changed();
  }

  /// An unused id for a new lesson.
  String newLessonId() {
    final taken = {for (final l in _lessons) l.id};
    var n = taken.length + 1;
    while (taken.contains('lesson-$n')) {
      n++;
    }
    return 'lesson-$n';
  }

  /// Replaces the lesson with the id of [lesson], or adds it: as the newest, or when it is
  /// [SavedLesson.older] as the oldest.
  void saveLesson(SavedLesson lesson) {
    final at = _lessons.indexWhere((l) => l.id == lesson.id);
    if (at >= 0) {
      _lessons[at] = lesson;
    } else {
      _lessons.insert(lesson.older ? _lessons.length : 0, lesson);
    }
    _changed();
  }

  void deleteLesson(String id) {
    _lessons.removeWhere((l) => l.id == id);
    _changed();
  }

  /// Moves a lesson past [other], its neighbor in the list; past those of library files when null.
  void moveLesson(String id, {String? other}) {
    final from = _lessons.indexWhere((l) => l.id == id);
    if (from < 0) return;
    if (other == null) {
      final lesson = _lessons.removeAt(from);
      // Next to the files' lessons: the last of the newer ones, or the first of the older ones.
      final firstOlder = _lessons.indexWhere((l) => l.older);
      _lessons.insert(firstOlder < 0 ? _lessons.length : firstOlder, lesson.withOlder(!lesson.older));
    } else {
      final to = _lessons.indexWhere((l) => l.id == other);
      if (to < 0) return;
      final lesson = _lessons[from];
      // Each takes the other's place, on its side of the files' lessons.
      _lessons[from] = _lessons[to].withOlder(lesson.older);
      _lessons[to] = lesson.withOlder(_lessons[to].older);
    }
    _changed();
  }

  /// Everything as a library file. See `docs/authoring.md` for the format.
  String toYaml() {
    final out = StringBuffer()
      ..writeln('collection: My exercises')
      ..writeln('category: My exercises')
      ..writeln('order: 0');
    if (_exercises.isNotEmpty) {
      out.writeln('\nexercises:');
      for (final e in _exercises) {
        out
          ..writeln('  - id: ${e.id}')
          ..writeln('    title: ${_quoted(e.title)}');
        if (e.description case final text?) _block(out, '    ', 'description', text);
        if (e.tempo case final tempo?) out.writeln('    tempo: ${tempo.round()}');
        if (e.time case final time?) out.writeln('    time: ${_quoted(time)}');
        if (e.from case final from?) out.writeln('    from: ${_quoted(from)}');
        if (e.item case final item?) out.writeln('    item: $item');
        if (e.tab case final tab?) _block(out, '    ', 'tab', tab);
        if (e.changes case final changes? when changes.trim().isNotEmpty) _block(out, '    ', 'do', changes);
      }
    }
    if (_variations.isNotEmpty) {
      out.writeln('\nvariations-for:');
      for (final MapEntry(key: exercise, value: list) in _variations.entries) {
        out.writeln('  ${_quoted(exercise)}:');
        for (final v in list) {
          out.writeln('    - name: ${_quoted(v.name)}');
          _block(out, '      ', 'do', v.source);
        }
      }
    }
    if (_lessons.isNotEmpty) out.write('\n${homeworkYaml(_lessons)}');
    return out.toString();
  }

  /// [lessons] as the `homework:` of a library file.
  static String homeworkYaml(Iterable<SavedLesson> lessons) {
    final out = StringBuffer('homework:\n');
    for (final l in lessons) {
      out.writeln('  - id: ${_quoted(l.id)}');
      if (l.title case final title?) out.writeln('    title: ${_quoted(title)}');
      if (l.date case final date?) out.writeln('    date: ${SavedLesson.dayOf(date)}');
      if (l.older) out.writeln('    older: true');
      if (l.notes case final notes?) _block(out, '    ', 'notes', notes);
      if (l.entries.isEmpty) continue;
      out.writeln('    items:');
      for (final e in l.entries) {
        const indent = '        ';
        out.writeln('      - exercise: ${_quoted(e.exercise)}');
        if (e.item case final item?) out.writeln('${indent}item: $item');
        if (e.swapHands) out.writeln('${indent}swap-hands: true');
        if (e.tempo case final tempo?) out.writeln('${indent}tempo: ${tempo.round()}');
        if (e.note case final note?) _block(out, indent, 'note', note);
        if (e.start case final start?) _block(out, indent, 'start', start);
        if (e.versions.isEmpty) continue;
        out.writeln('${indent}variations:');
        for (final v in e.versions) {
          if (v.changes.trim().isEmpty) {
            out.writeln('$indent  -');
            continue;
          }
          // Always with its own "do", since bare text could also be the name of a variation.
          if (v.name case final name?) {
            out.writeln('$indent  - name: ${_quoted(name)}');
            _block(out, '$indent    ', 'do', v.changes);
          } else {
            _block(out, '$indent    ', 'do', v.changes, first: '$indent  - ');
          }
        }
      }
    }
    return out.toString();
  }

  /// JSON strings are YAML strings too.
  static String _quoted(String text) => jsonEncode(text);

  /// `key: |` with the lines of [text] below it. The indentation is spelled out, since the
  /// first line may start with spaces of its own. [first] goes before the key instead of [indent],
  /// to start a list item.
  static void _block(StringBuffer out, String indent, String key, String text, {String? first}) {
    final lines = text.replaceAll('\r\n', '\n').replaceAll('\t', '    ').trimRight().split('\n');
    while (lines.length > 1 && lines.first.trim().isEmpty) {
      lines.removeAt(0);
    }
    out.writeln('${first ?? indent}$key: |2');
    for (final line in lines) {
      out.writeln('$indent  $line'.trimRight());
    }
  }
}
