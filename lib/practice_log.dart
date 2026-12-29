import 'dart:convert';

import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One time through the bars being practiced, from the first to the last.
typedef PracticePass = ({double tempoScale, double seconds, bool whole});

/// Watches a [PracticePlayer] and reports every complete pass. A pass that was joined midway
/// (after a seek, or a change of settings) doesn't count.
class PassTracker {
  final void Function(PracticePass pass) onPass;
  PracticePlan? _plan;

  /// Passes of [_plan] dealt with so far.
  int _passes = 0;

  PassTracker(this.onPass);

  /// Call on every change of the player.
  void update(PracticePlan? plan, PracticeState? state) {
    if (plan == null || state == null) {
      _plan = null;
      return;
    }
    if (!identical(plan, _plan)) {
      _plan = plan;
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
/// The app can't hear the drummer, so this is what was played along to, not how well.
class PracticeLog extends ChangeNotifier {
  static const _prefix = 'practice/';

  /// Entries kept per version of an exercise.
  static const _maxEntries = 300;

  final DateTime Function() _now;
  final Map<String, Map<String, List<PracticeEntry>>> _byExercise = {};
  SharedPreferences? _prefs;

  PracticeLog({this._now = DateTime.now});

  Future<void> load() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      for (final key in p.getKeys().where((k) => k.startsWith(_prefix))) {
        final versions = _decode(p.getString(key));
        if (versions.isNotEmpty) _byExercise[key.substring(_prefix.length)] = versions;
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Practice history not loaded: $e');
    }
  }

  static Map<String, List<PracticeEntry>> _decode(String? text) {
    try {
      return {
        for (final MapEntry(:key, :value) in (jsonDecode(text ?? '{}') as Map<String, Object?>).entries)
          key: [for (final e in value as List) ?PracticeEntry._decode(e)],
      };
    } catch (e) {
      debugPrint('Unreadable practice history skipped: $e');
      return {};
    }
  }

  /// Entries for [version] of [exercise], oldest first.
  List<PracticeEntry> entries(String exercise, String version) => _byExercise[exercise]?[version] ?? const [];

  /// The versions of [exercise] that were practiced.
  Iterable<String> versions(String exercise) => _byExercise[exercise]?.keys ?? const [];

  PracticeEntry? last(String exercise, String version) => entries(exercise, version).lastOrNull;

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
  PracticeEntry? fastest(String exercise, String version) => _fastest(entries(exercise, version));

  static PracticeEntry? _fastest(List<PracticeEntry> entries) {
    PracticeEntry? best;
    for (final e in entries) {
      if (e.whole && (best == null || e.bpm > best.bpm)) best = e;
    }
    return best;
  }

  /// Adds one pass, joining it to the same tempo played earlier today.
  void record(String exercise, String version, {required int bpm, required double seconds, required bool whole}) {
    final now = _now();
    final entry = PracticeEntry(
      day: DateTime(now.year, now.month, now.day),
      bpm: bpm,
      passes: 1,
      seconds: seconds,
      whole: whole,
    );
    final list = [...entries(exercise, version)];
    final same = list.lastIndexWhere(entry._sameSession);
    // The last entry is the tempo played last, so a tempo returned to moves to the end.
    list.add(same < 0 ? entry : list.removeAt(same)._plus(entry));
    if (list.length > _maxEntries) {
      final best = _fastest(list);
      list.remove(list.firstWhere((e) => !identical(e, best)));
    }
    (_byExercise[exercise] ??= {})[version] = list;
    _save(exercise);
    notifyListeners();
  }

  /// Forgets everything about [exercise].
  void clear(String exercise) {
    if (_byExercise.remove(exercise) == null) return;
    _save(exercise);
    notifyListeners();
  }

  void _save(String exercise) {
    final versions = _byExercise[exercise];
    if (versions == null) {
      _prefs?.remove('$_prefix$exercise');
      return;
    }
    _prefs?.setString(
      '$_prefix$exercise',
      jsonEncode({
        for (final MapEntry(:key, :value) in versions.entries) key: [for (final e in value) e._encode()],
      }),
    );
  }
}

/// Makes the [PracticeLog] available below it; widgets using [of] rebuild when it changes.
class PracticeScope extends InheritedNotifier<PracticeLog> {
  const PracticeScope({super.key, required PracticeLog log, required super.child}) : super(notifier: log);

  static PracticeLog? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<PracticeScope>()?.notifier;

  static PracticeLog? read(BuildContext context) => context.getInheritedWidgetOfExactType<PracticeScope>()?.notifier;
}
