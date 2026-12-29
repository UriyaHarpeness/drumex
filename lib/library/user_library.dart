import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// The exercises and variations written in the app. They join the library as one more file
/// ([toYaml]), which can also be exported to use anywhere the library files can.
class UserLibrary extends ChangeNotifier {
  static const collectionId = 'my-exercises';
  static const fileName = '$collectionId.yaml';
  static const _key = 'userLibrary';

  final List<SavedExercise> _exercises = [];

  /// By the full id of the exercise they belong to.
  final Map<String, List<SavedVariation>> _variations = {};
  SharedPreferences? _prefs;

  List<SavedExercise> get exercises => List.unmodifiable(_exercises);

  bool get isEmpty => _exercises.isEmpty && _variations.isEmpty;

  SavedExercise? exercise(String id) => _exercises.where((e) => e.id == id).firstOrNull;

  Future<void> load() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      final text = p.getString(_key);
      if (text == null) return;
      try {
        final json = jsonDecode(text) as Map<String, Object?>;
        _exercises.addAll([
          for (final e in json['exercises']! as List) SavedExercise._decode(e as Map<String, Object?>),
        ]);
        for (final MapEntry(:key, :value) in (json['variations']! as Map<String, Object?>).entries) {
          _variations[key] = [
            for (final v in (value! as List).cast<Map<String, Object?>>())
              (name: v['name']! as String, source: v['source']! as String),
          ];
        }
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

  void _changed() {
    _prefs?.setString(
      _key,
      jsonEncode({
        'exercises': [for (final e in _exercises) e._encode()],
        'variations': {
          for (final MapEntry(:key, :value) in _variations.entries)
            key: [
              for (final v in value) {'name': v.name, 'source': v.source},
            ],
        },
      }),
    );
    notifyListeners();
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
    return out.toString();
  }

  /// JSON strings are YAML strings too.
  static String _quoted(String text) => jsonEncode(text);

  /// `key: |` with the lines of [text] below it. The indentation is spelled out, since the
  /// first line may start with spaces of its own.
  static void _block(StringBuffer out, String indent, String key, String text) {
    final lines = text.replaceAll('\r\n', '\n').replaceAll('\t', '    ').trimRight().split('\n');
    while (lines.length > 1 && lines.first.trim().isEmpty) {
      lines.removeAt(0);
    }
    out.writeln('$indent$key: |2');
    for (final line in lines) {
      out.writeln('$indent  $line'.trimRight());
    }
  }
}
