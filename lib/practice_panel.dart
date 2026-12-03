import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/material.dart';

/// Practice settings expressed in bpm of the score's first tempo.
class PracticeTempo {
  /// Written bpm the scales are relative to.
  final double baseBpm;

  const PracticeTempo(this.baseBpm);

  int bpm(double scale) => (baseBpm * scale).round();

  double scale(num bpm) => bpm / baseBpm;
}

/// Bottom sheet with every practice option. Changes apply immediately through [onChanged].
class PracticeSheet extends StatefulWidget {
  final PracticeSettings settings;
  final int measureCount;
  final PracticeTempo tempo;
  final ValueChanged<PracticeSettings> onChanged;

  /// Click timing correction in milliseconds (positive plays clicks later).
  final int syncOffsetMs;
  final ValueChanged<int>? onSyncOffsetChanged;

  const PracticeSheet({
    super.key,
    required this.settings,
    required this.measureCount,
    required this.tempo,
    required this.onChanged,
    this.syncOffsetMs = 0,
    this.onSyncOffsetChanged,
  });

  @override
  State<PracticeSheet> createState() => _PracticeSheetState();
}

class _PracticeSheetState extends State<PracticeSheet> {
  late PracticeSettings _s = widget.settings;
  late int _sync = widget.syncOffsetMs;

  static const _minBpm = 30;
  static const _maxBpm = 260;

  void _set(PracticeSettings s) {
    setState(() => _s = s);
    widget.onChanged(s);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = widget.tempo;
    final n = widget.measureCount;
    final from = _s.fromMeasure ?? 0;
    final to = _s.toMeasure ?? n - 1;
    final bpm = t.bpm(_s.tempoScale).clamp(_minBpm, _maxBpm);
    final ramping = _s.rampStep > 0;
    final stepBpm = ramping ? t.bpm(_s.rampStep).clamp(1, 20) : 4;
    final targetBpm = t.bpm(_s.rampTarget).clamp(bpm, _maxBpm);

    Widget section(String title, Widget child, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
              ?trailing,
            ],
          ),
          child,
        ],
      ),
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Practice', style: theme.textTheme.titleLarge),
            section(
              'Tempo: $bpm bpm (${(_s.tempoScale * 100).round()}% of ${t.baseBpm.round()})',
              Row(
                children: [
                  IconButton(
                    tooltip: '5 bpm slower',
                    icon: const Icon(Icons.remove),
                    onPressed: () => _set(_s.copyWith(tempoScale: t.scale((bpm - 5).clamp(_minBpm, _maxBpm)))),
                  ),
                  Expanded(
                    child: Slider(
                      value: bpm.toDouble(),
                      min: _minBpm.toDouble(),
                      max: _maxBpm.toDouble(),
                      divisions: _maxBpm - _minBpm,
                      label: '$bpm',
                      onChanged: (v) => _set(_s.copyWith(tempoScale: t.scale(v.round()))),
                    ),
                  ),
                  IconButton(
                    tooltip: '5 bpm faster',
                    icon: const Icon(Icons.add),
                    onPressed: () => _set(_s.copyWith(tempoScale: t.scale((bpm + 5).clamp(_minBpm, _maxBpm)))),
                  ),
                ],
              ),
              trailing: TextButton(
                onPressed: _s.tempoScale == 1 ? null : () => _set(_s.copyWith(tempoScale: 1)),
                child: const Text('Reset'),
              ),
            ),
            if (n > 1)
              section(
                from == to ? 'Bar ${from + 1}' : 'Bars ${from + 1} to ${to + 1}',
                RangeSlider(
                  values: RangeValues(from.toDouble(), to.toDouble()),
                  min: 0,
                  max: (n - 1).toDouble(),
                  divisions: n - 1,
                  labels: RangeLabels('${from + 1}', '${to + 1}'),
                  onChanged: (r) {
                    final a = r.start.round();
                    final b = r.end.round();
                    final whole = a == 0 && b == n - 1;
                    _set(_s.copyWith(fromMeasure: () => whole ? null : a, toMeasure: () => whole ? null : b));
                  },
                ),
                trailing: TextButton(
                  onPressed: _s.hasRange
                      ? () => _set(_s.copyWith(fromMeasure: () => null, toMeasure: () => null))
                      : null,
                  child: const Text('Whole score'),
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Loop'),
              subtitle: const Text('Repeat the selected bars until stopped'),
              value: _s.loop,
              onChanged: (v) => _set(_s.copyWith(loop: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Speed up each loop'),
              subtitle: Text(
                ramping ? '+$stepBpm bpm per loop, up to $targetBpm bpm' : 'Raise the tempo after every loop',
              ),
              value: ramping && _s.loop,
              onChanged: !_s.loop
                  ? null
                  : (v) => _set(
                      v
                          ? _s.copyWith(rampStep: t.scale(4), rampTarget: t.scale((bpm + 20).clamp(bpm, _maxBpm)))
                          : _s.copyWith(rampStep: 0),
                    ),
            ),
            if (ramping && _s.loop) ...[
              Row(
                children: [
                  const SizedBox(width: 96, child: Text('Step')),
                  Expanded(
                    child: Slider(
                      value: stepBpm.toDouble(),
                      min: 1,
                      max: 20,
                      divisions: 19,
                      label: '+$stepBpm',
                      onChanged: (v) => _set(_s.copyWith(rampStep: t.scale(v.round()))),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  const SizedBox(width: 96, child: Text('Target')),
                  Expanded(
                    child: Slider(
                      value: targetBpm.toDouble(),
                      min: bpm.toDouble(),
                      max: _maxBpm.toDouble(),
                      divisions: _maxBpm - bpm > 0 ? _maxBpm - bpm : null,
                      label: '$targetBpm',
                      onChanged: (v) => _set(_s.copyWith(rampTarget: t.scale(v.round()))),
                    ),
                  ),
                ],
              ),
            ],
            section(
              'Count-in',
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Off')),
                  ButtonSegment(value: 1, label: Text('1 bar')),
                  ButtonSegment(value: 2, label: Text('2 bars')),
                ],
                selected: {_s.countInBars},
                onSelectionChanged: (v) => _set(_s.copyWith(countInBars: v.single)),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Metronome click'),
              value: _s.click,
              onChanged: (v) => _set(_s.copyWith(click: v)),
            ),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('Beats')),
                ButtonSegment(value: 2, label: Text('8ths')),
                ButtonSegment(value: 3, label: Text('Triplets')),
                ButtonSegment(value: 4, label: Text('16ths')),
              ],
              selected: {_s.clickSubdivision},
              onSelectionChanged: (v) => _set(_s.copyWith(clickSubdivision: v.single)),
            ),
            if (widget.onSyncOffsetChanged != null)
              section(
                'Click timing: ${_sync == 0 ? 'in sync' : '${_sync.abs()} ms ${_sync > 0 ? 'later' : 'earlier'}'}',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Slider(
                      value: _sync.toDouble(),
                      min: -150,
                      max: 150,
                      divisions: 60,
                      label: '${_sync > 0 ? '+' : ''}$_sync ms',
                      onChanged: (v) {
                        setState(() => _sync = v.round());
                        widget.onSyncOffsetChanged!(_sync);
                      },
                    ),
                    Text(
                      'If the click sounds before the cursor reaches a note, move this towards later. '
                      'Bluetooth headphones usually need it.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
                trailing: TextButton(
                  onPressed: _sync == 0
                      ? null
                      : () {
                          setState(() => _sync = 0);
                          widget.onSyncOffsetChanged!(0);
                        },
                  child: const Text('Reset'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
