import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:drum_notation/drum_notation.dart';
import 'package:drumex/app_settings.dart';
import 'package:drumex/audio/click_sounds.dart';
import 'package:drumex/audio/drum_sounds.dart';
import 'package:drumex/audio/metronome.dart';
import 'package:drumex/audio/practice_sounds.dart';
import 'package:drumex/practice_panel.dart';
import 'package:drumex/ui/click_settings.dart';
import 'package:drumex/ui/mixer.dart';
import 'package:drumex/ui/sounds_tab.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Recorder implements ClickSound {
  final List<String> played = [];

  @override
  Future<void> init() async {}

  @override
  void setClick(ClickTone tone, double volume) => played.add('tone ${tone.name} $volume');

  @override
  Duration get latency => Duration.zero;

  @override
  void start(Duration now) {}

  @override
  void schedule(PracticeClick click, Duration at) => played.add('click ${click.level.name}');

  @override
  void scheduleNote(PracticeNote note, Duration at, {double gain = 1}) =>
      played.add('note ${note.instrument}${gain == 1 ? '' : ' $gain'}');

  @override
  void scheduleCount(int beat, Duration at) => played.add('say $beat');

  @override
  void playNote(PracticeNote note) =>
      played.add('play ${drumSoundFor(note.instrument, note.modifiers, buzz: note.buzz).name}');

  @override
  void playClick(PracticeClick click, ClickTone tone) => played.add('play ${tone.name} ${click.level.name}');

  @override
  bool sync(Duration now) => false;

  @override
  void cancelFrom(Duration at) {}

  @override
  void stop() {}

  @override
  void dispose() {}
}

void main() {
  test('every drum sound has its recordings, or is synthesized', () {
    final recorded = {
      for (final sound in DrumSound.values)
        if (!synthesizedDrums.contains(sound))
          for (final touch in Touch.values)
            for (var take = 0; take < drumTakes; take++) drumAsset(sound, touch, take),
    };
    final files = {for (final f in Directory('assets/sounds/drums').listSync()) f.path};
    expect(files, recorded);

    for (final sound in synthesizedDrums) {
      final data = ByteData.sublistView(synthesizeDrum(sound));
      final peak = [for (var i = 44; i + 1 < data.lengthInBytes; i += 2) data.getInt16(i, Endian.little).abs()]
          .reduce(math.max);
      expect(peak, inInclusiveRange(10000, 32000), reason: sound.name);
      expect(synthesizeDrum(sound, take: 1), isNot(synthesizeDrum(sound)), reason: sound.name);
    }
    expect([0.3, 0.75, 1.0].map(Touch.of), Touch.values);
  });

  test('clicks: pitch and gain follow the level, and every tone is audible', () {
    const accent = PracticeClick(0, BeatLevel.accent, beat: 1);
    const normal = PracticeClick(0, BeatLevel.normal, beat: 2);
    const soft = PracticeClick(0, BeatLevel.soft, beat: 3);
    const between = PracticeClick(0, BeatLevel.soft);
    expect([accent, normal, soft, between].map(ClickPitch.of), [
      ClickPitch.accent,
      ClickPitch.beat,
      ClickPitch.beat,
      ClickPitch.subdivision,
    ]);
    expect(clickGain(accent), greaterThan(clickGain(normal)));
    expect(clickGain(normal), greaterThan(clickGain(soft)));
    final files = {for (final f in Directory('assets/sounds/clicks').listSync()) f.path};
    expect(files, {
      for (final tone in ClickTone.values)
        if (tone != ClickTone.beep)
          for (final pitch in ClickPitch.values) clickAsset(tone, pitch),
    });
    expect(beepWav(ClickPitch.accent), isNot(beepWav(ClickPitch.beat)));
  });

  test('ghost notes are far below plain ones, and accents clearly above', () {
    double db(double velocity) => 20 * math.log(drumGain(velocity)) / math.ln10;
    expect(db(1), 0);
    expect(db(0.75), inInclusiveRange(-6, -3));
    expect(db(0.3) - db(0.75), lessThan(-10));
  });

  test('instruments and modifiers pick their sounds', () {
    expect(drumSoundFor(Drums.bass, const {}), DrumSound.kick);
    expect(drumSoundFor(Drums.snare, const {}, buzz: true), DrumSound.snareBuzz);
    expect(drumSoundFor(Drums.snare, const {NoteModifier.rimshot}), DrumSound.rimshot);
    expect(drumSoundFor(Drums.snare, const {NoteModifier.crossStick}), DrumSound.crossStick);
    expect(drumSoundFor(Drums.hihat, const {NoteModifier.open}), DrumSound.hatOpen);
    expect(drumSoundFor(Drums.hihat, const {NoteModifier.halfOpen}), DrumSound.hatHalf);
    expect(drumSoundFor(Drums.ride, const {NoteModifier.bell}), DrumSound.rideBell);
    expect(drumSoundFor(Drums.leftHand, const {}), DrumSound.pad);
    expect(drumSoundFor('somethingNew', const {}), DrumSound.snare);
  });

  test('muted instruments are skipped and the count-in can be spoken', () {
    final recorder = _Recorder();
    final sounds = PracticeSounds(recorder)..mix = const InstrumentMix(muted: {Drums.bass});
    sounds.scheduleNote(const PracticeNote(0, Drums.bass, 1), Duration.zero);
    sounds.scheduleNote(const PracticeNote(0, Drums.snare, 1), Duration.zero);
    sounds.schedule(const PracticeClick(0, BeatLevel.accent, countIn: true, beat: 1), Duration.zero);
    sounds.spokenCountIn = true;
    sounds.schedule(const PracticeClick(0, BeatLevel.accent, countIn: true, beat: 1), Duration.zero);
    sounds.schedule(const PracticeClick(0, BeatLevel.soft, countIn: true), Duration.zero);
    sounds.schedule(const PracticeClick(0, BeatLevel.normal, beat: 2), Duration.zero);
    expect(recorder.played, ['note snare', 'click accent', 'say 1', 'click normal']);
  });

  test('the mix: volumes, mute and solo', () {
    var mix = const InstrumentMix().withLevel(Drums.hihat, 0.4).toggleMute(Drums.bass);
    double gain(String id) => mix.gainOf(id);
    expect([Drums.hihat, Drums.snare, Drums.bass].map(gain), [0.4, 1, 0]);
    // Solo wins over mute, and silences the rest.
    mix = mix.toggleSolo(Drums.bass);
    expect([Drums.hihat, Drums.snare, Drums.bass].map(gain), [0, 0, 1]);
    mix = mix.toggleSolo(Drums.bass).toggleMute(Drums.bass);
    expect(mix.isDefault, isFalse);
    expect(mix.withLevel(Drums.hihat, 1).isDefault, isTrue);

    final recorder = _Recorder();
    PracticeSounds(recorder)
      ..mix = mix
      ..scheduleNote(const PracticeNote(0, Drums.hihat, 1), Duration.zero);
    expect(recorder.played, ['note hihat 0.4']);
  });

  test('the instruments of a score, in kit order', () {
    final score = Score(
      measures: [
        Measure(
          up: [
            NoteEvent([const Note(Drums.hihat), const Note(Drums.snare)], Dur.half),
            NoteEvent.single(Drums.hihat, Dur.half),
          ],
          down: [NoteEvent.single(Drums.bass, Dur.whole)],
        ),
      ],
    );
    expect(instrumentsIn(score).map((i) => i.$1).toSet(), {Drums.hihat, Drums.snare, Drums.bass});
  });

  testWidgets('the practice sheet turns on drum sounds, mutes, the gap click and the spoken count', (tester) async {
    var settings = const PracticeSettings(click: true, countInBars: 1);
    InstrumentMix? mix;
    Map<String, double>? saved;
    bool? spoken;
    await tester.pumpWidget(
      AppScope(
        settings: AppSettings(),
        child: MaterialApp(
          home: Scaffold(
            body: PracticeSheet(
              settings: settings,
              measureCount: 4,
              tempo: const PracticeTempo(100),
              onChanged: (s) => settings = s,
              instruments: const [(Drums.hihat, 'Hi-hat'), (Drums.bass, 'Bass drum')],
              onMixChanged: (m) => mix = m,
              onLevelsChanged: (levels) => saved = levels,
              onSpokenCountInChanged: (v) => spoken = v,
            ),
          ),
        ),
      ),
    );
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Play the notes'));
    expect(settings.playNotes, isTrue);
    await tap(find.byTooltip('Mute Bass drum'));
    expect(mix!.muted, {Drums.bass});
    await tap(find.byTooltip('Solo Hi-hat'));
    expect(mix!.soloed, {Drums.hihat});
    await tap(find.descendant(of: find.byType(Mixer), matching: find.byType(Slider)).first);
    expect(saved, {Drums.hihat: closeTo(0.5, 0.051)});
    await tap(find.text('Reset the mix'));
    expect(mix!.isDefault, isTrue);
    expect(saved, isEmpty);
    await tap(find.text('Say the count'));
    expect(spoken, isTrue);
    await tap(find.text('Gap click'));
    expect((settings.gapClickBars, settings.gapSilentBars), (2, 2));
    expect(find.text('Click for 2 bars, then silent for 2 bars'), findsOneWidget);
  });

  testWidgets('the click can be set beat by beat, and is remembered', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = AppSettings();
    await settings.load();
    var practice = const PracticeSettings(click: true);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PracticeSheet(
            settings: practice,
            measureCount: 1,
            tempo: const PracticeTempo(100),
            meters: const [TimeSignature(7, 8), TimeSignature.fourFour],
            onChanged: (s) => settings.clickPattern = (practice = s).clickPattern,
            onClickToneChanged: (t) => settings.clickTone = t,
            onClickVolumeChanged: (v) => settings.clickVolume = v,
          ),
        ),
      ),
    );
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    /// The labels that are lit, leaving out the metronome sounds.
    List<String> selected() => [
      for (final chip in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)))
        if (chip.selected && !ClickTone.values.any((t) => t.label == (chip.label as Text).data))
          (chip.label as Text).data!,
    ];
    const seven = TimeSignature(7, 8);

    expect(selected(), ['Beats, accent on 1']);
    await tap(find.text('Beats, all the same'));
    expect(practice.clickPattern, ClickPattern.even);
    expect(selected(), ['Beats, all the same']);
    // Between the beats of 7/8, a tap on a silent count turns it on.
    await tap(find.byTooltip('Count 2: off'));
    expect(practice.clickPattern.levelsFor(seven)[1], BeatLevel.accent);
    expect(practice.clickPattern.levelsFor(TimeSignature.fourFour)[1], BeatLevel.normal);
    expect(selected(), ['Custom']);
    // Set back by hand, it is the preset again.
    for (final level in ['accent', 'normal', 'soft']) {
      await tap(find.byTooltip('Count 2: $level').first);
    }
    expect(selected(), ['Beats, all the same']);
    await tap(find.text('Every count, all the same'));
    expect(practice.clickPattern.levelsFor(seven), List.filled(7, BeatLevel.normal));
    expect(selected(), ['Every count, all the same']);
    await tap(find.byTooltip('Count 7: normal'));
    expect(practice.clickPattern.levelsFor(seven).last, BeatLevel.soft);
    expect(selected(), ['Custom']);
    await tap(find.text('Woodblock'));
    final volume = find.descendant(of: find.byType(ClickSettings), matching: find.byType(Slider));
    await tester.ensureVisible(volume);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(volume));
    await tester.pumpAndSettle();

    final reloaded = AppSettings();
    await reloaded.load();
    expect(reloaded.clickPattern, practice.clickPattern);
    expect(reloaded.clickTone, ClickTone.wood);
    expect(reloaded.clickVolume, closeTo(0.5, 0.051));
  });

  testWidgets('a pattern saved for another time signature does not change the labels', (tester) async {
    final saved = const ClickPattern().withLevel(const TimeSignature(7, 8), 1, BeatLevel.soft);
    var pattern = saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ClickSettings(
              pattern: pattern,
              onPatternChanged: (p) => setState(() => pattern = p),
              meters: const [TimeSignature.fourFour],
              tone: ClickTone.beep,
              onToneChanged: (_) {},
              volume: 1,
              onVolumeChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    bool lit(String label) => tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label)).selected;
    expect(lit('Accent on 1'), isTrue);
    expect(find.text('Custom'), findsNothing);
    await tester.tap(find.text('All beats the same'));
    await tester.pumpAndSettle();
    expect((lit('Accent on 1'), lit('All beats the same')), (false, true));
    expect(pattern.custom, saved.custom);
  });

  testWidgets('the sounds tab plays every drum sound', (tester) async {
    tester.view.physicalSize = const Size(1000, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final recorder = _Recorder();
    await tester.pumpWidget(
      SoundScope(
        sound: recorder,
        child: const MaterialApp(home: Scaffold(body: SoundsTab())),
      ),
    );
    for (final button in find.widgetWithText(OutlinedButton, 'Accent').evaluate()) {
      await tester.tap(find.byWidget(button.widget));
    }
    expect(recorder.played.toSet(), {
      for (final sound in DrumSound.values) 'play ${sound.name}',
      for (final tone in ClickTone.values) 'play ${tone.name} accent',
    });
  });
}
