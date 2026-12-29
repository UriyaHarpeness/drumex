import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../practice_log.dart';
import 'common.dart';

String _day(DateTime day) {
  final now = DateTime.now();
  final ago = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
  return switch (ago) {
    0 => 'today',
    1 => 'yesterday',
    _ => shortDate(day, withYear: day.year != now.year),
  };
}

String _duration(double seconds) {
  final minutes = (seconds / 60).round();
  if (minutes < 1) return '${seconds.round()} s';
  return minutes < 60 ? '$minutes min' : '${minutes ~/ 60} h ${minutes % 60} min';
}

/// The last and fastest tempo of one version of an exercise, with a way back to the last one.
/// Takes no room before anything was practiced.
class PracticeSummary extends StatelessWidget {
  final String exerciseId;
  final String exerciseTitle;

  /// Which version, as named in the log; empty for the plain exercise.
  final String version;
  final ValueChanged<int> onUseTempo;

  const PracticeSummary({
    super.key,
    required this.exerciseId,
    required this.exerciseTitle,
    required this.version,
    required this.onUseTempo,
  });

  @override
  Widget build(BuildContext context) {
    final log = PracticeScope.of(context);
    if (log == null || log.versions(exerciseId).isEmpty) return const SizedBox.shrink();
    final last = log.last(exerciseId, version);
    final fastest = log.fastest(exerciseId, version);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (last == null)
            Text('Not practiced with these variations yet', style: Theme.of(context).textTheme.bodySmall)
          else ...[
            ActionChip(
              avatar: const Icon(Icons.replay, size: 18),
              label: Text('Last: ${last.bpm} bpm, ${_day(last.day)}'),
              tooltip: 'Practice at ${last.bpm} bpm again',
              onPressed: () => onUseTempo(last.bpm),
            ),
            if (fastest != null && fastest.bpm > last.bpm)
              ActionChip(
                avatar: const Icon(Icons.speed, size: 18),
                label: Text('Fastest: ${fastest.bpm} bpm'),
                tooltip: 'The fastest the whole piece was played. Practice at ${fastest.bpm} bpm',
                onPressed: () => onUseTempo(fastest.bpm),
              ),
          ],
          TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              showDragHandle: true,
              builder: (_) =>
                  PracticeHistorySheet(log: log, exerciseId: exerciseId, title: exerciseTitle, version: version),
            ),
            child: const Text('History'),
          ),
        ],
      ),
    );
  }
}

/// Tempo over time and the practice of each day, for any version of one exercise.
class PracticeHistorySheet extends StatefulWidget {
  final PracticeLog log;
  final String exerciseId;
  final String title;
  final String version;

  const PracticeHistorySheet({
    super.key,
    required this.log,
    required this.exerciseId,
    required this.title,
    required this.version,
  });

  @override
  State<PracticeHistorySheet> createState() => _PracticeHistorySheetState();
}

class _PracticeHistorySheetState extends State<PracticeHistorySheet> {
  late final List<String> _versions = widget.log.versions(widget.exerciseId).toList()..sort();
  late String _version = _versions.contains(widget.version) ? widget.version : _versions.first;

  Future<void> _clear() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear the history?'),
        content: Text('This forgets all practice of "${widget.title}", with any variations.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Clear')),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    widget.log.clear(widget.exerciseId);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = widget.log.entries(widget.exerciseId, _version);
    final days = <DateTime, List<PracticeEntry>>{};
    for (final e in entries) {
      (days[e.day] ??= []).add(e);
    }
    final points = [
      for (final MapEntry(:key, :value) in days.entries) (day: key, bpm: value.map((e) => e.bpm).reduce(math.max)),
    ];
    final total = entries.fold(0.0, (sum, e) => sum + e.seconds);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            Row(
              children: [
                Expanded(child: Text('Practice history', style: theme.textTheme.titleLarge)),
                TextButton(onPressed: _clear, child: const Text('Clear')),
              ],
            ),
            Text(
              '${widget.title} · ${_duration(total)} on ${days.length} ${days.length == 1 ? 'day' : 'days'}',
              style: theme.textTheme.bodySmall,
            ),
            if (_versions.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final v in _versions)
                      ChoiceChip(
                        label: Text(v.isEmpty ? 'As written' : v),
                        selected: v == _version,
                        onSelected: (_) => setState(() => _version = v),
                      ),
                  ],
                ),
              ),
            if (points.length > 1) ...[const SizedBox(height: 16), TempoChart(points: points)],
            const SizedBox(height: 8),
            for (final MapEntry(key: day, value: played) in days.entries.toList().reversed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('${_day(day)[0].toUpperCase()}${_day(day).substring(1)}'),
                subtitle: Text(
                  [
                    for (final e in played.toList()..sort((a, b) => b.bpm.compareTo(a.bpm)))
                      '${e.bpm} bpm × ${e.passes}${e.whole ? '' : ' (some bars)'}',
                  ].join(', '),
                ),
                trailing: Text(_duration(played.fold(0.0, (sum, e) => sum + e.seconds))),
              ),
            const SizedBox(height: 8),
            Text(
              'Counts every time you play along from the first bar to the last. It cannot hear how it went.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// The highest tempo of each day, as a line.
class TempoChart extends StatelessWidget {
  final List<({DateTime day, int bpm})> points;

  const TempoChart({super.key, required this.points});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label:
          'From ${points.first.bpm} bpm on ${shortDate(points.first.day)} '
          'to ${points.last.bpm} bpm on ${shortDate(points.last.day)}',
      child: SizedBox(
        height: 140,
        child: CustomPaint(
          painter: _TempoPainter(
            points,
            theme.colorScheme.primary,
            theme.colorScheme.outlineVariant,
            theme.textTheme.labelSmall!.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}

class _TempoPainter extends CustomPainter {
  final List<({DateTime day, int bpm})> points;
  final Color line;
  final Color grid;
  final TextStyle label;

  _TempoPainter(this.points, this.line, this.grid, this.label);

  @override
  void paint(Canvas canvas, Size size) {
    final low = points.map((p) => p.bpm).reduce(math.min);
    final high = points.map((p) => p.bpm).reduce(math.max);
    // Room around the line, in steps of 10 bpm.
    final from = (low - 1) ~/ 10 * 10;
    final to = (high ~/ 10 + 1) * 10;
    final area = Rect.fromLTRB(32, 8, size.width - 8, size.height - 20);
    double y(num bpm) => area.bottom - (bpm - from) / (to - from) * area.height;
    final first = points.first.day;
    final span = math.max(1, points.last.day.difference(first).inHours);
    double x(DateTime day) => area.left + day.difference(first).inHours / span * area.width;

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    final step = math.max(10, ((to - from) / 40).ceil() * 10);
    for (var bpm = from; bpm <= to; bpm += step) {
      canvas.drawLine(Offset(area.left, y(bpm)), Offset(area.right, y(bpm)), gridPaint);
      _text(canvas, '$bpm', (size) => Offset(area.left - 6 - size.width, y(bpm) - size.height / 2));
    }
    _text(canvas, shortDate(first), (_) => Offset(area.left, area.bottom + 4));
    _text(canvas, shortDate(points.last.day), (size) => Offset(area.right - size.width, area.bottom + 4));

    final offsets = [for (final p in points) Offset(x(p.day), y(p.bpm))];
    canvas.drawPath(
      Path()..addPolygon(offsets, false),
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    for (final o in offsets) {
      canvas.drawCircle(o, 3.5, Paint()..color = line);
    }
  }

  void _text(Canvas canvas, String text, Offset Function(Size size) at) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: label),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, at(painter.size));
    painter.dispose();
  }

  @override
  bool shouldRepaint(_TempoPainter old) =>
      old.points != points || old.line != line || old.grid != grid || old.label != label;
}
