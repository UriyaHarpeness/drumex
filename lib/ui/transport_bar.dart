import 'package:drum_notation/drum_notation.dart';
import 'package:material_ui/material_ui.dart';

import '../practice_panel.dart';

/// Play/stop, a live status line, and quick toggles for the practice tools.
class TransportBar extends StatelessWidget {
  /// The width from which the status fits between the buttons.
  static const _wideEnough = 560.0;

  final PracticePlayer player;
  final NotationController controller;
  final PracticeTempo tempo;
  final VoidCallback onPlayPause;

  /// Goes back from the picked bars to all of them.
  final VoidCallback onPlayAllBars;

  /// Turns the drum sounds on or off.
  final ValueChanged<bool> onPlayNotes;
  final VoidCallback onOpenPractice;

  const TransportBar({
    super.key,
    required this.player,
    required this.controller,
    required this.tempo,
    required this.onPlayPause,
    required this.onPlayAllBars,
    required this.onPlayNotes,
    required this.onOpenPractice,
  });

  String _status() {
    final s = player.settings;
    final state = player.state;
    final plan = player.plan;
    if (state != null && state.phase == PracticePhase.countIn) return 'Count-in  ${state.countInBeat}';
    final pos = controller.position;
    final bar = pos == null || controller.timeline == null ? null : controller.timeline!.measureAt(pos) + 1;
    final bpm = state != null && plan != null && pos != null
        ? plan.bpmAt(pos, state.tempoScale).round()
        : tempo.bpm(s.tempoScale);
    return [
      if (bar != null) 'Bar $bar',
      if (s.hasRange)
        s.fromMeasure == s.toMeasure
            ? 'Bar ${(s.fromMeasure ?? 0) + 1} only'
            : 'Bars ${(s.fromMeasure ?? 0) + 1} to ${s.toMeasure == null ? 'end' : s.toMeasure! + 1}',
      if (s.loop && state != null) 'Loop ${state.loop + 1}',
      '$bpm bpm',
    ].join('  ·  ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Next to all the buttons, a phone has no room for more than a few letters.
              final narrow = constraints.maxWidth < _wideEnough;
              final row = Row(
                children: _buttons(context, narrow ? const Spacer() : Expanded(child: _statusLine(theme))),
              );
              if (!narrow) return row;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: SizedBox(width: double.infinity, child: _statusLine(theme)),
                  ),
                  row,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _statusLine(ThemeData theme) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => Text(
      _status(),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    ),
  );

  /// The playback buttons, [middle], and the toggles.
  List<Widget> _buttons(BuildContext context, Widget middle) {
    final s = player.settings;
    return [
      IconButton(tooltip: 'Stop (Esc)', icon: const Icon(Icons.stop), onPressed: player.stop),
      IconButton.filled(
        tooltip: player.isPlaying ? 'Pause (Space)' : 'Play (Space)',
        icon: Icon(player.isPlaying ? Icons.pause : Icons.play_arrow),
        onPressed: onPlayPause,
      ),
      const SizedBox(width: 12),
      middle,
      if (s.hasRange) IconButton(tooltip: 'Play all the bars', icon: const Icon(Icons.clear), onPressed: onPlayAllBars),
      IconButton(
        tooltip: s.playNotes ? 'Drum sounds on (D)' : 'Drum sounds off (D)',
        isSelected: s.playNotes,
        icon: const Icon(Icons.music_off_outlined),
        selectedIcon: const Icon(Icons.music_note),
        onPressed: () => onPlayNotes(!s.playNotes),
      ),
      IconButton(
        tooltip: s.loop ? 'Loop on (L)' : 'Loop off (L)',
        isSelected: s.loop,
        icon: const Icon(Icons.repeat),
        selectedIcon: const Icon(Icons.repeat_on),
        onPressed: () => player.settings = s.copyWith(loop: !s.loop),
      ),
      IconButton(
        tooltip: s.click ? 'Click on (M)' : 'Click off (M)',
        isSelected: s.click,
        icon: const Icon(Icons.timer_outlined),
        selectedIcon: const Icon(Icons.timer),
        onPressed: () => player.settings = s.copyWith(click: !s.click),
      ),
      IconButton(tooltip: 'Practice settings (P)', icon: const Icon(Icons.speed), onPressed: onOpenPractice),
    ];
  }
}
