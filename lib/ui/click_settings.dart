import 'package:drum_notation/drum_notation.dart';
import 'package:material_ui/material_ui.dart';

import '../audio/click_sounds.dart';

/// The metronome's sound, volume, and level on each count of the bar.
class ClickSettings extends StatelessWidget {
  final ClickPattern pattern;
  final ValueChanged<ClickPattern> onPatternChanged;

  /// The score's time signatures; each gets its own row of counts.
  final List<TimeSignature> meters;

  final ClickTone tone;
  final ValueChanged<ClickTone> onToneChanged;

  /// From 0 to 1.
  final double volume;
  final ValueChanged<double> onVolumeChanged;

  const ClickSettings({
    super.key,
    required this.pattern,
    required this.onPatternChanged,
    required this.meters,
    required this.tone,
    required this.onToneChanged,
    required this.volume,
    required this.onVolumeChanged,
  });

  static const _beatPresets = [('Accent on 1', ClickPattern()), ('All beats the same', ClickPattern.even)];

  /// For time signatures with counts between the beats, like 7/8.
  static const _countPresets = [
    ('Beats, accent on 1', ClickPattern()),
    ('Beats, all the same', ClickPattern.even),
    ('Every count, accent on 1', ClickPattern(everyCount: true)),
    ('Every count, all the same', ClickPattern(accentFirst: false, everyCount: true)),
  ];

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    final hasCountsBetween = meters.any((ts) => ts.groups.length < ts.beats);
    final presets = hasCountsBetween ? _countPresets : _beatPresets;
    // By what the score's bars sound like, however they were set.
    bool isSelected(ClickPattern preset) => meters.every((ts) => pattern.matches(preset, ts));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (label, preset) in presets)
              ChoiceChip(
                label: Text(label),
                selected: isSelected(preset),
                onSelected: (_) => onPatternChanged(
                  pattern.withDefault(
                    accentFirst: preset.accentFirst,
                    // Without counts between the beats there is no choice here, so other scores keep theirs.
                    everyCount: hasCountsBetween ? preset.everyCount : pattern.everyCount,
                    meters: meters,
                  ),
                ),
              ),
            // Set by the buttons below, so tapping it changes nothing.
            if (!presets.any((p) => isSelected(p.$2)))
              ChoiceChip(label: const Text('Custom'), selected: true, onSelected: (_) {}),
          ],
        ),
        for (final ts in meters) ...[
          if (meters.length > 1) Text('$ts', style: small),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (count, level) in pattern.levelsFor(ts).indexed)
                _CountButton(
                  count: count + 1,
                  level: level,
                  onChanged: (level) => onPatternChanged(pattern.withLevel(ts, count, level)),
                ),
            ],
          ),
        ],
        Text('Tap a number to change it: accent, normal, soft, off', style: small),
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

/// One count, as a bar as tall as its click is loud. Tapping goes to the next level.
class _CountButton extends StatelessWidget {
  static const _barHeight = 28.0;

  final int count;
  final BeatLevel level;
  final ValueChanged<BeatLevel> onChanged;

  const _CountButton({required this.count, required this.level, required this.onChanged});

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
      message: 'Count $count: ${level.name}',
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
                Text('$count'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
