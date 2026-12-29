import 'package:material_ui/material_ui.dart';

import '../audio/practice_sounds.dart';

/// A volume, mute and solo for each instrument.
class Mixer extends StatelessWidget {
  /// Instrument ids and names.
  final List<(String, String)> instruments;
  final InstrumentMix mix;
  final ValueChanged<InstrumentMix> onChanged;

  /// Called when a volume is let go, or reset.
  final ValueChanged<Map<String, double>>? onLevelsChanged;

  const Mixer({super.key, required this.instruments, required this.mix, required this.onChanged, this.onLevelsChanged});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (id, name) in instruments) _row(context, id, name),
      if (!mix.isDefault)
        TextButton(
          onPressed: () {
            onChanged(const InstrumentMix());
            onLevelsChanged?.call(const {});
          },
          child: const Text('Reset the mix'),
        ),
    ],
  );

  Widget _row(BuildContext context, String id, String name) {
    final theme = Theme.of(context);
    final muted = mix.muted.contains(id);
    final soloed = mix.soloed.contains(id);
    final heard = mix.hears(id);
    final percent = (mix.levelOf(id) * 100).round();
    return Row(
      children: [
        SizedBox(
          width: 96,
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: heard ? null : TextStyle(color: theme.disabledColor),
          ),
        ),
        IconButton(
          tooltip: muted ? 'Unmute $name' : 'Mute $name',
          isSelected: muted,
          icon: const Icon(Icons.volume_up_outlined),
          selectedIcon: Icon(Icons.volume_off, color: theme.colorScheme.error),
          onPressed: () => onChanged(mix.toggleMute(id)),
        ),
        IconButton(
          tooltip: soloed ? 'Stop soloing $name' : 'Solo $name',
          isSelected: soloed,
          icon: const Icon(Icons.headphones_outlined),
          selectedIcon: const Icon(Icons.headphones),
          onPressed: () => onChanged(mix.toggleSolo(id)),
        ),
        Expanded(
          child: Slider(
            value: mix.levelOf(id),
            divisions: 20,
            label: '$percent%',
            semanticFormatterCallback: (v) => '$name ${(v * 100).round()}%',
            onChanged: heard ? (v) => onChanged(mix.withLevel(id, v)) : null,
            onChangeEnd: (v) => onLevelsChanged?.call(mix.withLevel(id, v).levels),
          ),
        ),
      ],
    );
  }
}
