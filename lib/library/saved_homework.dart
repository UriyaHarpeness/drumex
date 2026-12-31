import 'package:flutter/foundation.dart';

/// A version of an exercise written in a homework lesson; no [changes] for the exercise as it is.
typedef SavedVersion = ({String? name, String changes});

/// One entry of a lesson written in the app: an exercise, or pages of a book, with what to do on it.
@immutable
class SavedEntry {
  /// A full id, or pages of a book like `mini-monster/13, 15-17`.
  final String exercise;

  /// One of its numbered items (1-based).
  final int? item;

  /// Changes that every version starts with.
  final String? start;

  /// The exercise as it is when there are none.
  final List<SavedVersion> versions;
  final double? tempo;
  final bool swapHands;
  final String? note;

  const SavedEntry({
    required this.exercise,
    this.item,
    this.start,
    this.versions = const [],
    this.tempo,
    this.swapHands = false,
    this.note,
  });

  Map<String, Object> toJson() => {
    'exercise': exercise,
    'item': ?item,
    'start': ?start,
    if (versions.isNotEmpty)
      'versions': [
        for (final v in versions) {'name': ?v.name, 'changes': v.changes},
      ],
    'tempo': ?tempo,
    if (swapHands) 'swapHands': true,
    'note': ?note,
  };

  factory SavedEntry.fromJson(Map<String, Object?> json) => SavedEntry(
    exercise: json['exercise']! as String,
    item: json['item'] as int?,
    start: json['start'] as String?,
    versions: [
      for (final v in (json['versions'] as List? ?? const []).cast<Map<String, Object?>>())
        (name: v['name'] as String?, changes: v['changes']! as String),
    ],
    tempo: (json['tempo'] as num?)?.toDouble(),
    swapHands: json['swapHands'] == true,
    note: json['note'] as String?,
  );
}

/// A homework lesson written in the app.
@immutable
class SavedLesson {
  /// Unique among the saved lessons.
  final String id;
  final String? title;
  final DateTime? date;
  final String? notes;
  final List<SavedEntry> entries;

  /// From before the lessons in library files, rather than after them.
  final bool older;

  const SavedLesson({required this.id, this.title, this.date, this.notes, this.entries = const [], this.older = false});

  SavedLesson withId(String id) =>
      SavedLesson(id: id, title: title, date: date, notes: notes, entries: entries, older: older);

  SavedLesson withOlder(bool older) =>
      SavedLesson(id: id, title: title, date: date, notes: notes, entries: entries, older: older);

  Map<String, Object> toJson() => {
    'id': id,
    'title': ?title,
    if (date case final date?) 'date': dayOf(date),
    'notes': ?notes,
    'entries': [for (final e in entries) e.toJson()],
    if (older) 'older': true,
  };

  factory SavedLesson.fromJson(Map<String, Object?> json) => SavedLesson(
    id: json['id']! as String,
    title: json['title'] as String?,
    date: DateTime.tryParse(json['date'] as String? ?? ''),
    notes: json['notes'] as String?,
    entries: [for (final e in json['entries']! as List) SavedEntry.fromJson(e as Map<String, Object?>)],
    older: json['older'] == true,
  );

  /// "2026-12-30", as dates are written in library files.
  static String dayOf(DateTime date) => date.toIso8601String().substring(0, 10);
}
