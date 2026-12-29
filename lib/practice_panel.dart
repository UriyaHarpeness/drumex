import 'package:drum_notation/drum_notation.dart';
import 'package:material_ui/material_ui.dart';

import 'audio/click_sounds.dart';
import 'audio/practice_sounds.dart';
import 'tap_tempo.dart';
import 'ui/click_settings.dart';
import 'ui/mixer.dart';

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
  static const minBpm = 30;
  static const maxBpm = 260;

  final PracticeSettings settings;
  final int measureCount;
  final PracticeTempo tempo;
  final ValueChanged<PracticeSettings> onChanged;

  /// Click timing correction in milliseconds (positive plays clicks later).
  final int syncOffsetMs;
  final ValueChanged<int>? onSyncOffsetChanged;

  /// The score's instruments (id, name), to mix when the notes are played.
  final List<(String, String)> instruments;
  final InstrumentMix mix;
  final ValueChanged<InstrumentMix>? onMixChanged;

  /// Called when a volume is let go, to save the levels.
  final ValueChanged<Map<String, double>>? onLevelsChanged;

  final bool spokenCountIn;
  final ValueChanged<bool>? onSpokenCountInChanged;

  /// The score's time signatures, for setting the click on each count.
  final List<TimeSignature> meters;
  final ClickTone clickTone;
  final ValueChanged<ClickTone>? onClickToneChanged;
  final double clickVolume;
  final ValueChanged<double>? onClickVolumeChanged;

  const PracticeSheet({
    super.key,
    required this.settings,
    required this.measureCount,
    required this.tempo,
    required this.onChanged,
    this.syncOffsetMs = 0,
    this.onSyncOffsetChanged,
    this.instruments = const [],
    this.mix = const InstrumentMix(),
    this.onMixChanged,
    this.onLevelsChanged,
    this.spokenCountIn = false,
    this.onSpokenCountInChanged,
    this.meters = const [TimeSignature.fourFour],
    this.clickTone = ClickTone.beep,
    this.onClickToneChanged,
    this.clickVolume = 1,
    this.onClickVolumeChanged,
  });

  @override
  State<PracticeSheet> createState() => _PracticeSheetState();
}

class _PracticeSheetState extends State<PracticeSheet> {
  late PracticeSettings _s = widget.settings;
  late int _sync = widget.syncOffsetMs;
  late InstrumentMix _mix = widget.mix;
  late bool _spoken = widget.spokenCountIn;
  late ClickTone _clickTone = widget.clickTone;
  late double _clickVolume = widget.clickVolume;

  static const _gapChoices = [1, 2, 4];
  static const _rampLoops = [1, 2, 4, 8];

  final _tapTempo = TapTempo();

  void _set(PracticeSettings s) {
    setState(() => _s = s);
    widget.onChanged(s);
  }

  String get _everyLoops => _s.rampEvery == 1 ? 'every loop' : 'every ${_s.rampEvery} loops';

  static String _bars(int n) => n == 1 ? '1 bar' : '$n bars';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = widget.tempo;
    final n = widget.measureCount;
    final from = _s.fromMeasure ?? 0;
    final to = _s.toMeasure ?? n - 1;
    final bpm = t.bpm(_s.tempoScale).clamp(PracticeSheet.minBpm, PracticeSheet.maxBpm);
    final ramping = _s.rampStep > 0;
    final stepBpm = ramping ? t.bpm(_s.rampStep).clamp(1, 20) : 4;
    final targetBpm = t.bpm(_s.rampTarget).clamp(bpm, PracticeSheet.maxBpm);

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
                    onPressed: () => _set(
                      _s.copyWith(tempoScale: t.scale((bpm - 5).clamp(PracticeSheet.minBpm, PracticeSheet.maxBpm))),
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: bpm.toDouble(),
                      min: PracticeSheet.minBpm.toDouble(),
                      max: PracticeSheet.maxBpm.toDouble(),
                      divisions: PracticeSheet.maxBpm - PracticeSheet.minBpm,
                      label: '$bpm',
                      onChanged: (v) => _set(_s.copyWith(tempoScale: t.scale(v.round()))),
                    ),
                  ),
                  IconButton(
                    tooltip: '5 bpm faster',
                    icon: const Icon(Icons.add),
                    onPressed: () => _set(
                      _s.copyWith(tempoScale: t.scale((bpm + 5).clamp(PracticeSheet.minBpm, PracticeSheet.maxBpm))),
                    ),
                  ),
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.touch_app_outlined, size: 18),
                    onPressed: () {
                      final tapped = _tapTempo.tap();
                      if (tapped == null) return;
                      _set(
                        _s.copyWith(
                          tempoScale: t.scale(tapped.round().clamp(PracticeSheet.minBpm, PracticeSheet.maxBpm)),
                        ),
                      );
                    },
                    label: const Text('Tap'),
                  ),
                  TextButton(
                    onPressed: _s.tempoScale == 1 ? null : () => _set(_s.copyWith(tempoScale: 1)),
                    child: const Text('Reset'),
                  ),
                ],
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
              title: const Text('Speed up while looping'),
              subtitle: Text(
                ramping
                    ? '+$stepBpm bpm $_everyLoops, up to $targetBpm bpm'
                    : 'Raise the tempo every loop, or every few',
              ),
              value: ramping && _s.loop,
              onChanged: !_s.loop
                  ? null
                  : (v) => _set(
                      v
                          ? _s.copyWith(
                              rampStep: t.scale(4),
                              rampTarget: t.scale((bpm + 20).clamp(bpm, PracticeSheet.maxBpm)),
                            )
                          : _s.copyWith(rampStep: 0),
                    ),
            ),
            if (ramping && _s.loop) ...[
              Row(
                children: [
                  const SizedBox(width: 96, child: Text('Every')),
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: [
                      for (final n in _rampLoops) ButtonSegment(value: n, label: Text(n == 1 ? '1 loop' : '$n')),
                    ],
                    selected: {_rampLoops.contains(_s.rampEvery) ? _s.rampEvery : 1},
                    onSelectionChanged: (v) => _set(_s.copyWith(rampEvery: v.single)),
                  ),
                ],
              ),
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
                      max: PracticeSheet.maxBpm.toDouble(),
                      divisions: PracticeSheet.maxBpm - bpm > 0 ? PracticeSheet.maxBpm - bpm : null,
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
            if (widget.onSpokenCountInChanged != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Say the count'),
                subtitle: const Text('"One, two, three, four" instead of clicks'),
                value: _spoken,
                onChanged: _s.countInBars == 0
                    ? null
                    : (v) {
                        setState(() => _spoken = v);
                        widget.onSpokenCountInChanged!(v);
                      },
              ),
            section(
              'Sounds',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Play the notes'),
                    subtitle: const Text('Drum sounds along with the click'),
                    value: _s.playNotes,
                    onChanged: (v) => _set(_s.copyWith(playNotes: v)),
                  ),
                  if (_s.playNotes && widget.instruments.isNotEmpty && widget.onMixChanged != null)
                    Mixer(
                      instruments: widget.instruments,
                      mix: _mix,
                      onChanged: (mix) {
                        setState(() => _mix = mix);
                        widget.onMixChanged!(mix);
                      },
                      onLevelsChanged: widget.onLevelsChanged,
                    ),
                ],
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Metronome click'),
              value: _s.click,
              onChanged: (v) => _set(_s.copyWith(click: v)),
            ),
            // Shown for the count-in too, which clicks even when the metronome is off.
            if (_s.click || _s.countInBars > 0)
              ClickSettings(
                pattern: _s.clickPattern,
                onPatternChanged: (p) => _set(_s.copyWith(clickPattern: p)),
                meters: widget.meters,
                tone: _clickTone,
                onToneChanged: (t) {
                  setState(() => _clickTone = t);
                  widget.onClickToneChanged?.call(t);
                },
                volume: _clickVolume,
                onVolumeChanged: (v) {
                  setState(() => _clickVolume = v);
                  widget.onClickVolumeChanged?.call(v);
                },
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Gap click'),
              subtitle: Text(
                _s.hasGap
                    ? 'Click for ${_bars(_s.gapClickBars)}, then silent for ${_bars(_s.gapSilentBars)}'
                    : 'The click drops out for some bars; keep the time yourself',
              ),
              value: _s.hasGap,
              onChanged: !_s.click ? null : (v) => _set(_s.copyWith(gapClickBars: v ? 2 : 0, gapSilentBars: v ? 2 : 0)),
            ),
            if (_s.hasGap && _s.click)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final (label, value, change) in [
                      ('Click', _s.gapClickBars, (int n) => _s.copyWith(gapClickBars: n)),
                      ('Silent', _s.gapSilentBars, (int n) => _s.copyWith(gapSilentBars: n)),
                    ])
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(width: 52, child: Text(label)),
                          SegmentedButton<int>(
                            showSelectedIcon: false,
                            segments: [for (final n in _gapChoices) ButtonSegment(value: n, label: Text('$n'))],
                            selected: {_gapChoices.contains(value) ? value : 2},
                            onSelectionChanged: (v) => _set(change(v.single)),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            SegmentedButton<int>(
              showSelectedIcon: false,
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
