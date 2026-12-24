import 'package:drum_notation/drum_notation.dart';
import 'package:material_ui/material_ui.dart';

import '../audio/click_sounds.dart';
import '../audio/metronome.dart';
import 'help_page.dart';

/// Gives the pages below it the app's sound.
class SoundScope extends InheritedWidget {
  final ClickSound sound;

  const SoundScope({super.key, required this.sound, required super.child});

  static ClickSound of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SoundScope>()?.sound ?? const SilentClickSound();

  @override
  bool updateShouldNotify(SoundScope old) => sound != old.sound;
}

typedef _Playable = ({String name, String instrument, Set<NoteModifier> modifiers, bool buzz, String? made});

_Playable _p(
  String name,
  String instrument, {
  Set<NoteModifier> modifiers = const {},
  bool buzz = false,
  String? made,
}) => (name: name, instrument: instrument, modifiers: modifiers, buzz: buzz, made: made);

/// Every instrument and way of playing it that has its own sound. `made` tells how, for those that
/// aren't a plain recording.
final _groups = <(String, List<_Playable>)>[
  (
    'Drums',
    [
      _p('Bass drum', Drums.bass),
      _p('Snare', Drums.snare),
      _p('Snare, buzz', Drums.snare, buzz: true),
      _p('Snare, rimshot', Drums.snare, modifiers: {NoteModifier.rimshot}),
      _p('Snare, cross stick', Drums.snare, modifiers: {NoteModifier.crossStick}),
      _p('High tom', Drums.highTom, made: 'a small tom, tuned up'),
      _p('Mid tom', Drums.midTom, made: 'the same tom, tuned down'),
      _p('Low tom', Drums.lowTom),
      _p('Floor tom', Drums.floorTom),
      _p('Floor tom 2', Drums.floorTom2),
    ],
  ),
  (
    'Hi-hat',
    [
      _p('Closed', Drums.hihat),
      _p('Half open', Drums.hihat, modifiers: {NoteModifier.halfOpen}),
      _p('Open', Drums.hihat, modifiers: {NoteModifier.open}),
      _p('Foot', Drums.hihatFoot),
      _p('Foot splash', Drums.hihatFootSplash),
    ],
  ),
  (
    'Cymbals',
    [
      _p('Ride', Drums.ride),
      _p('Ride bell', Drums.rideBell),
      _p('Crash', Drums.crash),
      _p('Splash', Drums.splash, made: 'the crash, sped up'),
      _p('China, stack', Drums.china),
    ],
  ),
  (
    'Percussion',
    [
      _p('Cowbell', Drums.cowbell),
      _p('Woodblock', Drums.woodblock),
      _p('Tambourine', Drums.tambourine, made: 'synthesized'),
      _p('Clap', Drums.clap, made: 'synthesized'),
      _p('Practice pad', Drums.rightHand, made: 'synthesized; for exercises written as right and left hand'),
    ],
  ),
];

/// The velocities notes are played at, by name.
const _strokes = [('Ghost', 0.3), ('Plain', 0.75), ('Accent', 1.0)];

const _clicks = [
  ('Accent', PracticeClick(0, BeatLevel.accent, beat: 1)),
  ('Normal', PracticeClick(0, BeatLevel.normal, beat: 2)),
  ('Soft', PracticeClick(0, BeatLevel.soft, beat: 3)),
  ('Between', PracticeClick(0, BeatLevel.soft)),
];

/// Plays every instrument and metronome sound, exactly as loud as in an exercise.
class SoundsTab extends StatefulWidget {
  const SoundsTab({super.key});

  @override
  State<SoundsTab> createState() => _SoundsTabState();
}

class _SoundsTabState extends State<SoundsTab> {
  late ClickSound _sound;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sound = SoundScope.of(context)..init();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return HelpColumn(
      children: [
        const Text(
          'Tap to hear each sound as it plays in an exercise. Tap again for another take of the same stroke. '
          'The drums are public domain recordings: Virtuosity Drums, and Big Rusty Drums for the bass drum, floor toms and china.',
        ),
        for (final (title, sounds) in _groups) ...[
          Padding(
            padding: const EdgeInsets.only(top: 20, bottom: 4),
            child: Text(title, style: theme.titleMedium),
          ),
          for (final s in sounds)
            _SoundRow(
              name: s.name,
              note: s.made,
              buttons: [
                for (final (label, velocity) in _strokes)
                  (
                    label,
                    () =>
                        _sound.playNote(PracticeNote(0, s.instrument, velocity, modifiers: s.modifiers, buzz: s.buzz)),
                  ),
              ],
            ),
        ],
        Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 4),
          child: Text('Metronome', style: theme.titleMedium),
        ),
        for (final tone in ClickTone.values)
          _SoundRow(
            name: tone.label,
            buttons: [for (final (label, click) in _clicks) (label, () => _sound.playClick(click, tone))],
          ),
      ],
    );
  }
}

class _SoundRow extends StatelessWidget {
  final String name;
  final String? note;
  final List<(String, VoidCallback)> buttons;

  const _SoundRow({required this.name, this.note, required this.buttons});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 220,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name),
              if (note case final note?) Text(note, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        for (final (label, play) in buttons)
          OutlinedButton(
            onPressed: play,
            child: Text(label, semanticsLabel: '$name, $label'),
          ),
      ],
    ),
  );
}
