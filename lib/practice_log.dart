import 'dart:convert';

import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'library/library.dart';
import 'library/version.dart';

/// One time through the bars being practiced, from the first to the last.
typedef PracticePass = ({double tempoScale, double seconds, bool whole});

/// Watches a [PracticePlayer] and reports every complete pass. A pass that was joined midway
/// (after a seek, or a change of tempo or bars) doesn't count.
class PassTracker {
  final void Function(PracticePass pass) onPass;
  Object? _run;

  /// Passes of [_run] dealt with so far.
  int _passes = 0;

  PassTracker(this.onPass);

  /// Call on every change of the player.
  void update(PracticePlan? plan, PracticeState? state) {
    if (plan == null || state == null) {
      _run = null;
      return;
    }
    if (!identical(plan.run, _run)) {
      _run = plan.run;
      _passes = 0;
    }
    final done = state.phase == PracticePhase.finished ? 1 : state.loop;
    for (; _passes < done; _passes++) {
      if (_passes == 0 && plan.firstPosition > plan.rangeStart + 1e-9) continue;
      onPass((
        tempoScale: plan.scaleOf(_passes),
        seconds: plan.passStart(_passes + 1) - plan.passStart(_passes),
        whole: plan.rangeStart <= 1e-9 && plan.rangeEnd >= plan.timeline.length - 1e-9,
      ));
    }
  }
}

/// What was practiced on one day at one tempo.
@immutable
class PracticeEntry {
  final DateTime day;
  final int bpm;
  final int passes;
  final double seconds;

  /// The whole piece, rather than some of its bars.
  final bool whole;

  const PracticeEntry({
    required this.day,
    required this.bpm,
    required this.passes,
    required this.seconds,
    required this.whole,
  });

  bool _sameSession(PracticeEntry o) => day == o.day && bpm == o.bpm && whole == o.whole;

  PracticeEntry _plus(PracticeEntry o) =>
      PracticeEntry(day: day, bpm: bpm, passes: passes + o.passes, seconds: seconds + o.seconds, whole: whole);

  List<Object> _encode() => [
    day.toIso8601String().substring(0, 10),
    bpm,
    passes,
    (seconds * 10).round() / 10,
    whole ? 1 : 0,
  ];

  static PracticeEntry? _decode(Object? json) => switch (json) {
    [final String day, final num bpm, final num passes, final num seconds, final num whole] =>
      switch (DateTime.tryParse(day)) {
        final date? => PracticeEntry(
          day: date,
          bpm: bpm.toInt(),
          passes: passes.toInt(),
          seconds: seconds.toDouble(),
          whole: whole == 1,
        ),
        null => null,
      },
    _ => null,
  };
}

/// The practice history: for every exercise, and every version of it (the variations picked),
/// the tempos it was played through at. Saved between runs, one preference per exercise.
///
/// A version is logged under its name, which is how its changes are written. [entriesOf] also finds
/// what was logged under other words for the same notes, so rewriting changes keeps the history.
///
/// The app can't hear the drummer, so this is what was played along to, not how well.
class PracticeLog extends ChangeNotifier {
  static const _prefix = 'practice/';
  static const _musicPrefix = 'practice-music/';

  /// Entries kept per version of an exercise.
  static const _maxEntries = 300;

  final DateTime Function() _now;
  final Map<String, Map<String, List<PracticeEntry>>> _byExercise = {};

  /// By exercise and version, the [ExerciseVersion.music] it had when it was last practiced: for names
  /// that no longer mean anything, like that of a variation that was renamed.
  final Map<String, Map<String, String>> _music = {};
  SharedPreferences? _prefs;

  PracticeLog({this._now = DateTime.now});

  /// What [toJson] wrote. Throws when it is anything else.
  factory PracticeLog.fromJson(Map<String, Object?> json) {
    final log = PracticeLog();
    for (final MapEntry(key: exercise, :value) in json.entries) {
      final saved = value! as Map<String, Object?>;
      log._byExercise[exercise] = _versionsFrom(saved['versions']! as Map<String, Object?>);
      log._music[exercise] = (saved['music'] as Map<String, Object?>? ?? const {}).map(
        (name, music) => MapEntry(name, music! as String),
      );
    }
    return log;
  }

  /// Everything, by exercise.
  Map<String, Object> toJson() => {
    for (final exercise in _byExercise.keys)
      exercise: {'versions': _versionsJson(exercise), 'music': ?_music[exercise]},
  };

  Map<String, Object> _versionsJson(String exercise) => {
    for (final MapEntry(:key, :value) in _byExercise[exercise]!.entries) key: [for (final e in value) e._encode()],
  };

  static Map<String, List<PracticeEntry>> _versionsFrom(Map<String, Object?> json) => {
    for (final MapEntry(:key, :value) in json.entries) key: [for (final e in value! as List) ?PracticeEntry._decode(e)],
  };

  bool get isEmpty => _byExercise.isEmpty;

  Future<void> load() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      for (final key in p.getKeys().where((k) => k.startsWith(_prefix))) {
        final versions = _decode(p.getString(key));
        if (versions.isEmpty) continue;
        final exercise = key.substring(_prefix.length);
        _byExercise[exercise] = versions;
        _music[exercise] = _decodeMusic(p.getString('$_musicPrefix$exercise'));
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Practice history not loaded: $e');
    }
  }

  static Map<String, List<PracticeEntry>> _decode(String? text) {
    try {
      return _versionsFrom(jsonDecode(text ?? '{}') as Map<String, Object?>);
    } catch (e) {
      debugPrint('Unreadable practice history skipped: $e');
      return {};
    }
  }

  static Map<String, String> _decodeMusic(String? text) {
    try {
      return (jsonDecode(text ?? '{}') as Map<String, Object?>).cast<String, String>();
    } catch (e) {
      debugPrint('Unreadable practice history names skipped: $e');
      return {};
    }
  }

  /// Entries for [version] and every other wording of the same notes, oldest first.
  List<PracticeEntry> entriesOf(ExerciseVersion version) {
    final id = version.exercise.fullId;
    final own = entries(id, version.name);
    // Most exercises have no history, and then nothing has to be worked out.
    final others = versions(id).where((name) => name != version.name);
    if (others.isEmpty) return own;
    final music = version.music;
    if (music == null) return own;
    return _join([
      for (final name in others)
        if (_musicOf(version.exercise, name) == music) entries(id, name),
      own,
    ]);
  }

  /// Everything practiced of [exercise], by version: those with the same notes together, under the
  /// name practiced last (or that of [current], when it is one of them).
  Map<String, List<PracticeEntry>> history(Exercise exercise, {ExerciseVersion? current}) {
    final byMusic = <String, List<String>>{};
    for (final name in versions(exercise.fullId)) {
      (byMusic[_musicOf(exercise, name) ?? 'name:$name'] ??= []).add(name);
    }
    final out = <String, List<PracticeEntry>>{};
    for (final MapEntry(key: music, value: names) in byMusic.entries) {
      final entries = {for (final n in names) n: this.entries(exercise.fullId, n)};
      final isCurrent = current != null && (names.contains(current.name) || music == current.music);
      final name = isCurrent
          ? current.name
          : names.reduce((a, b) => entries[b]!.last.day.isBefore(entries[a]!.last.day) ? a : b);
      out[name] = _join(entries.values);
    }
    return out;
  }

  /// What a logged [name] plays now, or did when it was practiced.
  String? _musicOf(Exercise exercise, String name) =>
      ExerciseVersion.named(exercise, name)?.music ?? _music[exercise.fullId]?[name];

  /// [lists] by day, with the same tempo on the same day as one entry.
  static List<PracticeEntry> _join(Iterable<List<PracticeEntry>> lists) {
    final all = lists.where((l) => l.isNotEmpty).toList();
    if (all.length < 2) return all.firstOrNull ?? const [];
    final out = <PracticeEntry>[];
    for (final e in all.expand((l) => l)) {
      final same = out.indexWhere(e._sameSession);
      out.add(same < 0 ? e : out.removeAt(same)._plus(e));
    }
    mergeSort(out, compare: (a, b) => a.day.compareTo(b.day));
    return out;
  }

  /// Entries logged as [version] of [exercise], oldest first.
  List<PracticeEntry> entries(String exercise, String version) => _byExercise[exercise]?[version] ?? const [];

  /// The versions of [exercise] that were practiced.
  Iterable<String> versions(String exercise) => _byExercise[exercise]?.keys ?? const [];

  PracticeEntry? last(ExerciseVersion version) => entriesOf(version).lastOrNull;

  /// The latest entry of any version of [exercise].
  PracticeEntry? latest(String exercise) {
    PracticeEntry? best;
    for (final list in _byExercise[exercise]?.values ?? const <List<PracticeEntry>>[]) {
      final e = list.lastOrNull;
      if (e != null && (best == null || e.day.isAfter(best.day))) best = e;
    }
    return best;
  }

  /// The highest tempo the whole piece was played at.
  PracticeEntry? fastest(ExerciseVersion version) => _fastest(entriesOf(version));

  static PracticeEntry? _fastest(List<PracticeEntry> entries) {
    PracticeEntry? best;
    for (final e in entries) {
      if (e.whole && (best == null || e.bpm > best.bpm)) best = e;
    }
    return best;
  }

  /// Adds one pass, joining it to the same tempo played earlier today.
  void record(ExerciseVersion version, {required int bpm, required double seconds, required bool whole}) {
    final exercise = version.exercise.fullId;
    final name = version.name;
    final now = _now();
    final entry = PracticeEntry(
      day: DateTime(now.year, now.month, now.day),
      bpm: bpm,
      passes: 1,
      seconds: seconds,
      whole: whole,
    );
    final list = [...entries(exercise, name)];
    final same = list.lastIndexWhere(entry._sameSession);
    // The last entry is the tempo played last, so a tempo returned to moves to the end.
    list.add(same < 0 ? entry : list.removeAt(same)._plus(entry));
    _trim(list);
    (_byExercise[exercise] ??= {})[name] = list;
    if (version.music case final music?) (_music[exercise] ??= {})[name] = music;
    _save(exercise);
    notifyListeners();
  }

  /// Drops the oldest entries over [_maxEntries], but not the fastest.
  static void _trim(List<PracticeEntry> list) {
    final over = list.length - _maxEntries;
    if (over <= 0) return;
    final best = _fastest(list);
    final dropped = list.where((e) => !identical(e, best)).take(over).toSet();
    list.removeWhere(dropped.contains);
  }

  /// Adds what [other] has and this doesn't, and returns how many exercises that changed.
  ///
  /// The same tempo on the same day counts once, as the longer of the two: a backup usually comes from
  /// this history itself, and restoring it must not double anything.
  int addAll(PracticeLog other) {
    var changed = 0;
    for (final MapEntry(key: exercise, value: theirs) in other._byExercise.entries) {
      final before = _byExercise.containsKey(exercise) ? jsonEncode(_versionsJson(exercise)) : null;
      final mine = _byExercise[exercise] ??= {};
      for (final MapEntry(key: name, value: list) in theirs.entries) {
        if (list.isNotEmpty) mine[name] = _merge(mine[name] ?? const [], list);
      }
      if (mine.isEmpty) _byExercise.remove(exercise);
      if (mine.isEmpty || jsonEncode(_versionsJson(exercise)) == before) continue;
      _music[exercise] = {...?other._music[exercise], ...?_music[exercise]};
      _save(exercise);
      changed++;
    }
    if (changed > 0) notifyListeners();
    return changed;
  }

  static List<PracticeEntry> _merge(List<PracticeEntry> mine, List<PracticeEntry> theirs) {
    // On a day in both, what was practiced here stays last.
    final out = [
      for (final e in theirs)
        if (!mine.any(e._sameSession)) e,
      for (final e in mine)
        switch (theirs.where(e._sameSession).firstOrNull) {
          final other? when other.passes > e.passes => other,
          _ => e,
        },
    ];
    mergeSort(out, compare: (a, b) => a.day.compareTo(b.day));
    _trim(out);
    return out;
  }

  /// Forgets everything about [exercise].
  void clear(String exercise) {
    if (_byExercise.remove(exercise) == null) return;
    _music.remove(exercise);
    _save(exercise);
    notifyListeners();
  }

  void _save(String exercise) {
    if (!_byExercise.containsKey(exercise)) {
      _prefs?.remove('$_prefix$exercise');
      _prefs?.remove('$_musicPrefix$exercise');
      return;
    }
    if (_music[exercise] case final music? when music.isNotEmpty) {
      _prefs?.setString('$_musicPrefix$exercise', jsonEncode(music));
    }
    _prefs?.setString('$_prefix$exercise', jsonEncode(_versionsJson(exercise)));
  }
}

/// Makes the [PracticeLog] available below it; widgets using [of] rebuild when it changes.
class PracticeScope extends InheritedNotifier<PracticeLog> {
  const PracticeScope({super.key, required PracticeLog log, required super.child}) : super(notifier: log);

  static PracticeLog? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<PracticeScope>()?.notifier;

  static PracticeLog? read(BuildContext context) => context.getInheritedWidgetOfExactType<PracticeScope>()?.notifier;
}
