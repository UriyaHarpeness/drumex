import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drum_notation/drum_notation.dart' show SwingFeel, TimeSignature;

import 'library.dart';
import 'pattern.dart';
import 'variation.dart';

/// One way to play an exercise: which of its numbered items, with which changes.
class ExerciseVersion {
  final Exercise exercise;

  /// Index into [Exercise.items]; null for all of them, or when there are none.
  final int? item;
  final List<VariationDef> applied;
  final String custom;

  const ExerciseVersion(this.exercise, {this.item, this.applied = const [], this.custom = ''});

  static const _separator = ' · ';

  /// The version called [name], or null when the exercise no longer has a variation in it.
  static ExerciseVersion? named(Exercise exercise, String name) {
    var rest = name;

    /// Takes the longest of [names] that [rest] starts with, and returns its index.
    int? take(List<String> names) {
      int? best;
      for (final (i, n) in names.indexed) {
        // "No. 1" doesn't start "No. 10".
        final starts = n.isNotEmpty && (rest == n || rest.startsWith('$n$_separator'));
        if (starts && (best == null || n.length > names[best].length)) best = i;
      }
      if (best == null) return null;
      final n = names[best];
      rest = rest == n ? '' : rest.substring(n.length + _separator.length);
      return best;
    }

    final item = take([for (final i in exercise.items) i.label]);
    final names = [for (final v in exercise.variations) v.name];
    final applied = <VariationDef>[];
    for (var i = take(names); i != null; i = take(names)) {
      applied.add(exercise.variations[i]);
    }
    final version = ExerciseVersion(exercise, item: item, applied: applied, custom: rest.replaceAll('; ', '\n'));
    return version.music == null ? null : version;
  }

  /// What the practice history calls it: the item, the variations and the changes as written.
  String get name => [
    if (item case final i?) exercise.items[i].label,
    for (final v in applied) v.name,
    if (custom.trim().isNotEmpty) custom.trim().replaceAll(RegExp(r'\s*\n\s*'), '; '),
  ].join(_separator);

  /// Identifies the notes played, whatever words describe them; the tempo is not part of it.
  /// Null when the changes don't work, or for a fixed score.
  String? get music => (_music[exercise] ??= {}).putIfAbsent(name, _identify);

  /// By exercise and name. A reloaded library has new exercises, so this never goes stale.
  static final _music = Expando<Map<String, String?>>();

  String? _identify() {
    if (!exercise.supportsVariations) return null;
    try {
      final text = [
        '${item ?? ''}',
        for (final p in exercise.patterns(applied: applied, custom: custom, item: item)) write(p.fitted()),
      ].join('\n');
      return sha1.convert(utf8.encode(text)).toString();
    } on LibraryIssue {
      return null;
    }
  }

  /// The notes of [p] as text; equal for the same music.
  static String write(Pattern p) => [
    if (p.swing != SwingFeel.none) p.swing.name,
    for (final bar in p.bars) '${bar.time.beats}/${bar.time.beatValue}',
    // Notes at the same time can be written in any order.
    ...[for (final h in p.hits) _writeHit(h)]..sort(),
  ].join(' ');

  static String _writeHit(Hit h) => [
    h.time,
    h.instrument,
    ...[for (final m in h.modifiers) m.name]..sort(),
    ...[for (final a in h.articulations) a.name]..sort(),
    ?h.grace?.name,
    if (h.buzz) 'buzz',
    ?h.sticking,
    if (h.dynamic case final d?) 'dynamic:${d.name}',
    if (h.hairpin case final m?) 'hairpin:${m.name}',
  ].join(',');
}

extension AssignmentVersion on AssignmentItem {
  /// What to play; null when the exercise is missing.
  ExerciseVersion? get version => exercise == null
      ? null
      : ExerciseVersion(exercise!, item: item == null ? null : item! - 1, applied: variationDefs, custom: custom ?? '');

  /// The tempo to practice at, when the homework says: its own, or the one its changes set.
  double? get practiceTempo {
    if (tempo != null || exercise == null) return tempo;
    final lines = [
      for (final v in [...variationDefs, ...changes])
        ...exercise!.collection.library.lingo.writtenOut(v.source).split('\n').where(_tempoLine.hasMatch),
    ];
    if (lines.isEmpty) return null;
    try {
      final silence = Pattern.rest(TimeSignature.fourFour).copyWith(tempo: () => exercise!.tempo);
      return applyVariation(silence, lines.join('\n')).tempo;
    } on Exception {
      // A problem in the homework, reported with the others.
      return null;
    }
  }

  static final _tempoLine = RegExp(r'^\s*(tempo|bpm)\s', caseSensitive: false);
}
