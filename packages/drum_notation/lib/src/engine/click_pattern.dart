import 'package:flutter/foundation.dart';

import '../model/time_signature.dart';

/// How a metronome click sounds.
enum BeatLevel { accent, normal, soft, off }

/// The metronome's level on each count of a bar: the 7 eighths of 7/8, the 4 quarters of 4/4.
///
/// By default only the beats click (counts 1, 3 and 5 of 7/8), or [everyCount]. A time signature
/// with a [custom] pattern follows that instead.
@immutable
class ClickPattern {
  /// Whether the default accents the first count.
  final bool accentFirst;

  /// Whether the default clicks on every count, not just the beats.
  final bool everyCount;

  /// Levels by time signature, as [keyOf] writes it; each list has a level for every count.
  final Map<String, List<BeatLevel>> custom;

  const ClickPattern({this.accentFirst = true, this.everyCount = false, this.custom = const {}});

  /// Every beat the same.
  static const even = ClickPattern(accentFirst: false);

  /// Identifies [ts] by how it is felt, like "2+2+3/8", so 7/8 grouped differently is separate.
  static String keyOf(TimeSignature ts) => '${ts.groups.join('+')}/${ts.beatValue}';

  /// The level of every count in a bar of [ts].
  List<BeatLevel> levelsFor(TimeSignature ts) => custom[keyOf(ts)] ?? _defaultFor(ts);

  List<BeatLevel> _defaultFor(TimeSignature ts) => [
    for (final (g, length) in ts.groups.indexed)
      for (var i = 0; i < length; i++)
        if (g == 0 && i == 0 && accentFirst)
          BeatLevel.accent
        else if (i == 0 || everyCount)
          BeatLevel.normal
        else
          BeatLevel.off,
  ];

  /// This pattern with [count] (0-based) of bars in [ts] at [level].
  ClickPattern withLevel(TimeSignature ts, int count, BeatLevel level) {
    final levels = [...levelsFor(ts)]..[count] = level;
    final key = keyOf(ts);
    return ClickPattern(
      accentFirst: accentFirst,
      everyCount: everyCount,
      custom: {
        for (final e in custom.entries)
          if (e.key != key) e.key: e.value,
        if (!listEquals(levels, _defaultFor(ts))) key: levels,
      },
    );
  }

  /// Whether bars in [ts] sound the same as with [other].
  bool matches(ClickPattern other, TimeSignature ts) => listEquals(levelsFor(ts), other.levelsFor(ts));

  /// This pattern with a new default that [meters] follow; the custom patterns of other time
  /// signatures stay.
  ClickPattern withDefault({
    required bool accentFirst,
    required bool everyCount,
    required Iterable<TimeSignature> meters,
  }) {
    final reset = {for (final ts in meters) keyOf(ts)};
    return ClickPattern(
      accentFirst: accentFirst,
      everyCount: everyCount,
      custom: {
        for (final e in custom.entries)
          if (!reset.contains(e.key)) e.key: e.value,
      },
    );
  }

  static const _letters = {BeatLevel.accent: 'A', BeatLevel.normal: 'n', BeatLevel.soft: 's', BeatLevel.off: '-'};

  /// A short text form for saving, like "even every 2+2+3/8=A-n-nss": the default, then each
  /// custom time signature.
  String encode() => [
    accentFirst ? 'first' : 'even',
    if (everyCount) 'every',
    for (final e in custom.entries) '${e.key}=${e.value.map((l) => _letters[l]).join()}',
  ].join(' ');

  /// Reads [encode]'s text; patterns it can't read are left out.
  factory ClickPattern.decode(String text) {
    final words = text.split(' ');
    final byLetter = {for (final e in _letters.entries) e.value: e.key};
    final custom = <String, List<BeatLevel>>{};
    for (final word in words) {
      final match = RegExp(r'^([\d+]+)/\d+=([Ans-]+)$').firstMatch(word);
      if (match == null) continue;
      final counts = match[1]!.split('+').fold(0, (sum, g) => sum + (int.tryParse(g) ?? 0));
      final levels = [for (final c in match[2]!.split('')) byLetter[c]!];
      if (levels.length == counts) custom[word.substring(0, word.indexOf('='))] = levels;
    }
    return ClickPattern(accentFirst: !words.contains('even'), everyCount: words.contains('every'), custom: custom);
  }

  @override
  bool operator ==(Object other) =>
      other is ClickPattern &&
      other.accentFirst == accentFirst &&
      other.everyCount == everyCount &&
      other.custom.length == custom.length &&
      custom.entries.every((e) => listEquals(e.value, other.custom[e.key]));

  @override
  int get hashCode => Object.hash(
    accentFirst,
    everyCount,
    Object.hashAllUnordered([for (final e in custom.entries) Object.hash(e.key, Object.hashAll(e.value))]),
  );

  @override
  String toString() => 'ClickPattern(${encode()})';
}
