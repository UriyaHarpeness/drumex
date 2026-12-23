import 'package:flutter/foundation.dart';

/// How a metronome beat sounds.
enum BeatLevel { accent, normal, soft, off }

/// The metronome's level on each beat of a bar.
///
/// Bars follow the default (the first beat accented, or all beats the same) unless there is a
/// [custom] pattern for their number of beats.
@immutable
class ClickPattern {
  /// Whether the default accents the first beat.
  final bool accentFirst;

  /// Levels by number of beats in the bar; each list has that many levels.
  final Map<int, List<BeatLevel>> custom;

  const ClickPattern({this.accentFirst = true, this.custom = const {}});

  /// Every beat the same.
  static const even = ClickPattern(accentFirst: false);

  /// The level of [beat] (0-based) in a bar of [beats] beats.
  BeatLevel levelAt(int beat, int beats) => custom[beats]?[beat] ?? _defaultAt(beat);

  BeatLevel _defaultAt(int beat) => accentFirst && beat == 0 ? BeatLevel.accent : BeatLevel.normal;

  /// This pattern with [beat] of bars of [beats] beats at [level].
  ClickPattern withLevel(int beat, int beats, BeatLevel level) {
    final levels = [for (var b = 0; b < beats; b++) b == beat ? level : levelAt(b, beats)];
    final isDefault = Iterable<int>.generate(beats).every((b) => levels[b] == _defaultAt(b));
    return ClickPattern(
      accentFirst: accentFirst,
      custom: {
        for (final e in custom.entries)
          if (e.key != beats) e.key: e.value,
        if (!isDefault) beats: levels,
      },
    );
  }

  static const _letters = {BeatLevel.accent: 'A', BeatLevel.normal: 'n', BeatLevel.soft: 's', BeatLevel.off: '-'};

  /// A short text form for saving, like "even Anns An-": the default, then each custom bar.
  String encode() => [
    accentFirst ? 'first' : 'even',
    for (final levels in custom.values) levels.map((l) => _letters[l]).join(),
  ].join(' ');

  /// Reads [encode]'s text; bars it can't read are left out.
  factory ClickPattern.decode(String text) {
    final words = text.split(' ');
    final byLetter = {for (final e in _letters.entries) e.value: e.key};
    final custom = <int, List<BeatLevel>>{};
    for (final word in words.skip(1)) {
      final levels = [for (final c in word.split('')) ?byLetter[c]];
      if (levels.isNotEmpty && levels.length == word.length) custom[levels.length] = levels;
    }
    return ClickPattern(accentFirst: words.first != 'even', custom: custom);
  }

  @override
  bool operator ==(Object other) =>
      other is ClickPattern &&
      other.accentFirst == accentFirst &&
      other.custom.length == custom.length &&
      custom.entries.every((e) => listEquals(e.value, other.custom[e.key]));

  @override
  int get hashCode => Object.hash(
    accentFirst,
    Object.hashAllUnordered([for (final e in custom.entries) Object.hash(e.key, Object.hashAll(e.value))]),
  );

  @override
  String toString() => 'ClickPattern(${encode()})';
}
