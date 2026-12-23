import 'dart:typed_data';

import 'package:drum_notation/drum_notation.dart';
import 'package:drumex/app_settings.dart';
import 'package:drumex/audio/click_sounds.dart';
import 'package:drumex/audio/drum_sounds.dart';
import 'package:drumex/audio/metronome.dart';
import 'package:drumex/practice_panel.dart';
import 'package:drumex/ui/click_settings.dart';
import 'package:drumex/ui/exercise_page.dart';
import 'package:flutter/material.dart';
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
  void scheduleNote(PracticeNote note, Duration at) => played.add('note ${note.instrument}');

  @override
  void scheduleCount(int beat, Duration at) => played.add('say $beat');

  @override
  void stop() {}

  @override
  void dispose() {}
}

void main() {
  test('every drum sound is audible and fits in 16 bits', () {
    for (final sound in DrumSound.values) {
      final wav = drumSoundWav(sound);
      final data = ByteData.sublistView(wav);
      var peak = 0;
      var clipped = 0;
      for (var i = 44; i + 1 < wav.length; i += 2) {
        final v = data.getInt16(i, Endian.little).abs();
        if (v > peak) peak = v;
        if (v >= 32000) clipped++;
      }
      expect(peak, greaterThan(3000), reason: '${sound.name} is too quiet');
      expect(clipped, lessThan((wav.length - 44) / 2 * 0.001), reason: '${sound.name} clips');
    }
  });

  test('harder strokes are brighter, and takes differ', () {
    // Energy of the sample-to-sample changes over the total: higher for brighter sounds.
    double brightness(DrumSound sound, Touch touch) {
      final data = ByteData.sublistView(drumSoundWav(sound, touch: touch));
      var energy = 0.0, change = 0.0;
      for (var i = 46; i + 1 < data.lengthInBytes; i += 2) {
        final v = data.getInt16(i, Endian.little), before = data.getInt16(i - 2, Endian.little);
        energy += v * v;
        change += (v - before) * (v - before);
      }
      return change / energy;
    }

    for (final sound in [
      DrumSound.kick,
      DrumSound.snare,
      DrumSound.rimshot,
      DrumSound.hatClosed,
      DrumSound.crash,
      DrumSound.tomFloor,
    ]) {
      expect(brightness(sound, Touch.soft), lessThan(brightness(sound, Touch.normal)), reason: sound.name);
      expect(brightness(sound, Touch.normal), lessThan(brightness(sound, Touch.hard)), reason: sound.name);
      expect(drumSoundWav(sound, take: 1), isNot(drumSoundWav(sound)), reason: sound.name);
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
    for (final tone in ClickTone.values) {
      final data = ByteData.sublistView(clickWav(tone, ClickPitch.beat));
      final peak = [for (var i = 44; i + 1 < data.lengthInBytes; i += 2) data.getInt16(i, Endian.little).abs()]
          .reduce((a, b) => a > b ? a : b);
      expect(peak, inInclusiveRange(25000, 32000), reason: tone.name);
    }
  });

  test('hi-hats and cymbals are mostly high frequencies', () {
    // Energy left after a crude low-pass (an 8-sample average, about 5 kHz) is the low part.
    double lowShare(DrumSound sound) {
      final data = ByteData.sublistView(drumSoundWav(sound));
      final x = [for (var i = 44; i + 1 < data.lengthInBytes; i += 2) data.getInt16(i, Endian.little) / 32768];
      var total = 0.0, low = 0.0;
      for (var i = 8; i < x.length; i++) {
        final avg = x.sublist(i - 8, i).reduce((a, b) => a + b) / 8;
        total += x[i] * x[i];
        low += avg * avg;
      }
      return low / total;
    }

    for (final sound in [DrumSound.hatClosed, DrumSound.hatOpen, DrumSound.crash, DrumSound.tambourine]) {
      expect(lowShare(sound), lessThan(0.1), reason: sound.name);
    }
    expect(lowShare(DrumSound.kick), greaterThan(0.5));
  });

  test('instruments and modifiers pick their sounds', () {
    expect(drumSoundFor(Drums.bass, const {}), DrumSound.kick);
    expect(drumSoundFor(Drums.snare, const {NoteModifier.rimshot}), DrumSound.rimshot);
    expect(drumSoundFor(Drums.snare, const {NoteModifier.crossStick}), DrumSound.crossStick);
    expect(drumSoundFor(Drums.hihat, const {NoteModifier.open}), DrumSound.hatOpen);
    expect(drumSoundFor(Drums.ride, const {NoteModifier.bell}), DrumSound.rideBell);
    expect(drumSoundFor(Drums.leftHand, const {}), DrumSound.pad);
    expect(drumSoundFor('somethingNew', const {}), DrumSound.snare);
  });

  test('muted instruments are skipped and the count-in can be spoken', () {
    final recorder = _Recorder();
    final sounds = PracticeSounds(recorder)..muted = {Drums.bass};
    sounds.scheduleNote(const PracticeNote(0, Drums.bass, 1), Duration.zero);
    sounds.scheduleNote(const PracticeNote(0, Drums.snare, 1), Duration.zero);
    sounds.schedule(const PracticeClick(0, BeatLevel.accent, countIn: true, beat: 1), Duration.zero);
    sounds.spokenCountIn = true;
    sounds.schedule(const PracticeClick(0, BeatLevel.accent, countIn: true, beat: 1), Duration.zero);
    sounds.schedule(const PracticeClick(0, BeatLevel.soft, countIn: true), Duration.zero);
    sounds.schedule(const PracticeClick(0, BeatLevel.normal, beat: 2), Duration.zero);
    expect(recorder.played, ['note snare', 'click accent', 'say 1', 'click normal']);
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
    Set<String>? muted;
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
              onMutedChanged: (m) => muted = m,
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
    await tap(find.text('Bass drum'));
    expect(muted, {Drums.bass});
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
            beatCounts: const [3, 4],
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

    await tap(find.text('All beats the same'));
    expect(practice.clickPattern, ClickPattern.even);
    expect(find.byTooltip('Beat 1: normal'), findsNWidgets(2));
    await tap(find.byTooltip('Beat 4: normal'));
    expect(practice.clickPattern.levelAt(3, 4), BeatLevel.soft);
    expect(practice.clickPattern.levelAt(2, 3), BeatLevel.normal);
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
}
