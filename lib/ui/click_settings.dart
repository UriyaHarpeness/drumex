import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/material.dart';

import '../audio/click_sounds.dart';

/// The metronome's sound, volume, and level on each beat.
class ClickSettings extends StatelessWidget {
  final ClickPattern pattern;
  final ValueChanged<ClickPattern> onPatternChanged;

  /// The numbers of beats in the score's bars; each gets its own row of beats.
  final List<int> beatCounts;

  final ClickTone tone;
  final ValueChanged<ClickTone> onToneChanged;

  /// From 0 to 1.
  final double volume;
  final ValueChanged<double> onVolumeChanged;

  const ClickSettings({
    super.key,
    required this.pattern,
    required this.onPatternChanged,
    required this.beatCounts,
    required this.tone,
    required this.onToneChanged,
    required this.volume,
    required this.onVolumeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (label, preset) in const [
              ('Accent the first beat', ClickPattern()),
              ('All beats the same', ClickPattern.even),
            ])
              ChoiceChip(label: Text(label), selected: pattern == preset, onSelected: (_) => onPatternChanged(preset)),
          ],
        ),
        for (final beats in beatCounts)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var b = 0; b < beats; b++)
                _BeatButton(
                  beat: b + 1,
                  level: pattern.levelAt(b, beats),
                  onChanged: (level) => onPatternChanged(pattern.withLevel(b, beats, level)),
                ),
            ],
          ),
        Text('Tap a beat to change it: accent, normal, soft, off', style: small),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final t in ClickTone.values)
              ChoiceChip(label: Text(t.label), selected: t == tone, onSelected: (_) => onToneChanged(t)),
          ],
        ),
        Row(
          children: [
            const Text('Volume'),
            Expanded(
              child: Slider(
                value: volume,
                divisions: 20,
                label: '${(volume * 100).round()}%',
                onChanged: onVolumeChanged,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// One beat, as a bar as tall as the beat is loud. Tapping goes to the next level.
class _BeatButton extends StatelessWidget {
  static const _barHeight = 28.0;

  final int beat;
  final BeatLevel level;
  final ValueChanged<BeatLevel> onChanged;

  const _BeatButton({required this.beat, required this.level, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (height, color) = switch (level) {
      BeatLevel.accent => (1.0, scheme.primary),
      BeatLevel.normal => (0.65, scheme.secondary),
      BeatLevel.soft => (0.3, scheme.secondary),
      BeatLevel.off => (0.0, scheme.secondary),
    };
    return Tooltip(
      message: 'Beat $beat: ${level.name}',
      child: Material(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onChanged(BeatLevel.values[(level.index + 1) % BeatLevel.values.length]),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Column(
              children: [
                SizedBox(
                  width: 20,
                  height: _barHeight,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      height: _barHeight * height,
                      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
                    ),
                  ),
                ),
                Text('$beat'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
