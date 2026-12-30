import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/foundation.dart' show immutable;

import 'metronome.dart';

/// How loud each instrument plays. While any is soloed only those are heard, muted or not.
@immutable
class InstrumentMix {
  /// Volume from 0 to 1 by instrument id; 1 when not listed.
  final Map<String, double> levels;
  final Set<String> muted;
  final Set<String> soloed;

  const InstrumentMix({this.levels = const {}, this.muted = const {}, this.soloed = const {}});

  double levelOf(String instrument) => levels[instrument] ?? 1;

  bool hears(String instrument) => soloed.isEmpty ? !muted.contains(instrument) : soloed.contains(instrument);

  /// What to multiply the instrument's volume by: 0 when it isn't heard.
  double gainOf(String instrument) => hears(instrument) ? levelOf(instrument) : 0;

  bool get isDefault => muted.isEmpty && soloed.isEmpty && levels.values.every((v) => v == 1);

  InstrumentMix withLevel(String instrument, double level) => InstrumentMix(
    levels: {
      for (final e in levels.entries)
        if (e.key != instrument) e.key: e.value,
      if (level < 1) instrument: level,
    },
    muted: muted,
    soloed: soloed,
  );

  InstrumentMix toggleMute(String instrument) =>
      InstrumentMix(levels: levels, muted: _toggled(muted, instrument), soloed: soloed);

  InstrumentMix toggleSolo(String instrument) =>
      InstrumentMix(levels: levels, muted: muted, soloed: _toggled(soloed, instrument));

  static Set<String> _toggled(Set<String> set, String id) => set.contains(id) ? set.difference({id}) : {...set, id};
}

/// The practice sounds for one exercise: instruments are mixed, and the count-in can be spoken.
class PracticeSounds implements ClickScheduler {
  final ClickSound sound;

  InstrumentMix mix = const InstrumentMix();

  /// Say the count-in beats instead of clicking them.
  bool spokenCountIn = false;

  PracticeSounds(this.sound);

  @override
  Duration get latency => sound.latency;

  @override
  void start(Duration now) => sound.start(now);

  @override
  void schedule(PracticeClick click, Duration at) {
    if (!spokenCountIn || !click.countIn) return sound.schedule(click, at);
    if (click.beat case final beat?) sound.scheduleCount(beat, at);
  }

  @override
  void scheduleNote(PracticeNote note, Duration at) {
    final gain = mix.gainOf(note.instrument);
    if (gain > 0) sound.scheduleNote(note, at, gain: gain);
  }

  @override
  bool sync(Duration now) => sound.sync(now);

  @override
  void cancelFrom(Duration at) => sound.cancelFrom(at);

  @override
  void stop() => sound.stop();
}

/// The instruments [score] uses, in kit order, with their names.
List<(String, String)> instrumentsIn(Score score) {
  final used = <String>{};
  void walk(List<VoiceElement> elements) {
    for (final e in elements) {
      switch (e) {
        case NoteEvent():
          used.addAll(e.notes.map((n) => n.instrument));
        case Tuplet():
          walk(e.children);
        case Rest():
          break;
      }
    }
  }

  for (final m in score.measures) {
    walk(m.combined ?? [...m.up, ...m.down]);
  }
  final kit = score.kit;
  return [
    for (final id in kit.instruments.keys)
      if (used.contains(id)) (id, kit.instruments[id]!.name),
    for (final id in used)
      if (!kit.instruments.containsKey(id)) (id, id),
  ];
}
