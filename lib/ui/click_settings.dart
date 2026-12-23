import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/material.dart';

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
            for (final (label, accentFirst) in const [('Accent the first beat', true), ('All beats the same', false)])
              ChoiceChip(
                label: Text(label),
                selected: pattern.custom.isEmpty && pattern.accentFirst == accentFirst,
                onSelected: (_) =>
                    onPatternChanged(ClickPattern(accentFirst: accentFirst, everyCount: pattern.everyCount)),
              ),
            if (meters.any((ts) => ts.groups.length < ts.beats))
              FilterChip(
                label: const Text('Every count'),
                tooltip: 'Click on all 7 eighths of 7/8, not just its beats',
                selected: pattern.everyCount,
                onSelected: (v) => onPatternChanged(ClickPattern(accentFirst: pattern.accentFirst, everyCount: v)),
              ),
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
