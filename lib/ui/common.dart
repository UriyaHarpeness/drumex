import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../app_settings.dart';
import '../library/library.dart';
import 'accents.dart';
import '../library/pattern.dart';

const _themeNames = {ThemeMode.system: 'System', ThemeMode.light: 'Light', ThemeMode.dark: 'Dark'};

/// Switches between light, dark and system theme.
class ThemeButton extends StatelessWidget {
  const ThemeButton({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context);
    final mode = settings.themeMode;
    return IconButton(
      tooltip: 'Theme: ${_themeNames[mode]} (tap to change)',
      icon: Icon(switch (mode) {
        ThemeMode.system => Icons.brightness_auto_outlined,
        ThemeMode.light => Icons.light_mode_outlined,
        ThemeMode.dark => Icons.dark_mode_outlined,
      }),
      onPressed: settings.cycleTheme,
    );
  }
}

const cursorLabels = {
  CursorMode.smooth: 'Smooth line',
  CursorMode.stepped: 'Jump to notes',
  CursorMode.column: 'Note box',
  CursorMode.beat: 'Beat box',
  CursorMode.none: 'Highlight only',
};

/// Counts, sticking, legend, layout and cursor options.
class DisplayMenuButton extends StatelessWidget {
  /// The open exercise's suggested bar layout, shown until the bar options are changed.
  final BarLayout? layoutHint;

  /// The open part is for the hands only, so it can be shown as sticking or a line per hand.
  final bool handsOnly;

  const DisplayMenuButton({super.key, this.layoutHint, this.handsOnly = false});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final bars = s.barLayout(layoutHint);
    return PopupMenuButton<String>(
      tooltip: 'Display',
      icon: const Icon(Icons.tune_outlined),
      itemBuilder: (_) => [
        _ZoomEntry(settings: s),
        const PopupMenuDivider(),
        CheckedPopupMenuItem(value: 'counts', checked: s.counts, child: const Text('Counts')),
        CheckedPopupMenuItem(value: 'sticking', checked: s.sticking, child: const Text('Sticking')),
        CheckedPopupMenuItem(value: 'legend', checked: s.legend, child: const Text('Legend')),
        CheckedPopupMenuItem(value: 'straight', checked: s.straightBeams, child: const Text('Straight beams')),
        CheckedPopupMenuItem(
          value: 'layout',
          checked: s.layout == NotationLayoutMode.continuous,
          child: const Text('One long line'),
        ),
        const PopupMenuDivider(),
        if (!handsOnly) ...[
          const PopupMenuItem(enabled: false, height: 32, child: Text('Drum set')),
          for (final (staff, label) in const [
            (DrumStaff.fiveLines, 'Five-line staff'),
            (DrumStaff.twoLines, 'Two lines: hands and feet'),
          ])
            CheckedPopupMenuItem(
              value: 'staff:${staff.name}',
              checked: s.drumStaffFor(layoutHint) == staff,
              child: Text(label),
            ),
          const PopupMenuDivider(),
        ],
        if (handsOnly) ...[
          const PopupMenuItem(enabled: false, height: 32, child: Text('Hands')),
          for (final (view, label) in const [
            (HandsView.auto, 'Two lines when both hands play'),
            (HandsView.sticking, 'One line with sticking'),
            (HandsView.voices, 'A line per hand'),
          ])
            CheckedPopupMenuItem(value: 'hands:${view.name}', checked: s.hands == view, child: Text(label)),
          const PopupMenuDivider(),
        ],
        const PopupMenuItem(enabled: false, height: 32, child: Text('Bars')),
        CheckedPopupMenuItem(value: 'even', checked: bars.even, child: const Text('Even bar widths')),
        if (bars.even) _BarsPerLineEntry(selected: bars.perLine, onSelected: (n) => s.barsPerLine = n),
        CheckedPopupMenuItem(
          value: 'proportional',
          checked: bars.proportional,
          child: const Text('Space notes by time'),
        ),
        if (s.overridesBarLayout)
          PopupMenuItem(
            value: 'follow',
            child: Text(layoutHint == null ? 'Reset layout options' : "Use the exercise's layout"),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem(enabled: false, height: 32, child: Text('Cursor')),
        for (final mode in CursorMode.values)
          CheckedPopupMenuItem(
            value: 'cursor:${mode.name}',
            checked: s.cursor == mode,
            child: Text(cursorLabels[mode]!),
          ),
      ],
      onSelected: (v) {
        switch (v.split(':')) {
          case ['counts']:
            s.counts = !s.counts;
          case ['sticking']:
            s.sticking = !s.sticking;
          case ['legend']:
            s.legend = !s.legend;
          case ['straight']:
            s.straightBeams = !s.straightBeams;
          case ['layout']:
            s.layout = s.layout == NotationLayoutMode.page ? NotationLayoutMode.continuous : NotationLayoutMode.page;
          case ['even']:
            s.evenBars = !bars.even;
          case ['proportional']:
            s.proportional = !bars.proportional;
          case ['staff', final name]:
            s.drumStaff = DrumStaff.values.byName(name);
          case ['hands', final name]:
            s.hands = HandsView.values.byName(name);
          case ['follow']:
            s.followExerciseLayout();
          case ['cursor', final name]:
            s.cursor = CursorMode.values.byName(name);
        }
      },
    );
  }
}

/// "Zoom  −  100%  +" inside the display menu; the buttons keep the menu open, the percentage
/// resets to 100%.
class _ZoomEntry extends PopupMenuEntry<String> {
  final AppSettings settings;

  const _ZoomEntry({required this.settings});

  @override
  double get height => 48;

  @override
  bool represents(String? value) => false;

  @override
  State<_ZoomEntry> createState() => _ZoomEntryState();
}

class _ZoomEntryState extends State<_ZoomEntry> {
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.settings,
    builder: (context, _) {
      final s = widget.settings;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            const SizedBox(width: 8),
            Expanded(child: Text('Zoom', style: Theme.of(context).textTheme.bodyLarge)),
            IconButton(
              tooltip: 'Zoom out ($zoomShortcutModifier −)',
              icon: const Icon(Icons.zoom_out),
              onPressed: s.zoom <= AppSettings.minZoom ? null : s.zoomOut,
            ),
            TextButton(
              onPressed: s.zoom == 1 ? null : s.resetZoom,
              child: SizedBox(width: 44, child: Text('${(s.zoom * 100).round()}%', textAlign: TextAlign.center)),
            ),
            IconButton(
              tooltip: 'Zoom in ($zoomShortcutModifier +)',
              icon: const Icon(Icons.zoom_in),
              onPressed: s.zoom >= AppSettings.maxZoom ? null : s.zoomIn,
            ),
          ],
        ),
      );
    },
  );
}

/// "Cmd" on Apple platforms, "Ctrl" elsewhere.
String get zoomShortcutModifier => switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.iOS => 'Cmd',
  _ => 'Ctrl',
};

const barsPerLineChoices = [0, 2, 3, 4, 6, 8];

/// "Bars per line: Auto 2 3 4 6 8" inside the display menu; picking keeps the menu open.
class _BarsPerLineEntry extends PopupMenuEntry<String> {
  final int selected;
  final ValueChanged<int> onSelected;

  const _BarsPerLineEntry({required this.selected, required this.onSelected});

  @override
  double get height => 56;

  @override
  bool represents(String? value) => false;

  @override
  State<_BarsPerLineEntry> createState() => _BarsPerLineEntryState();
}

class _BarsPerLineEntryState extends State<_BarsPerLineEntry> {
  late int _selected = barsPerLineChoices.contains(widget.selected) ? widget.selected : 0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Bars per line', style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: 4),
        SegmentedButton<int>(
          showSelectedIcon: false,
          style: const ButtonStyle(
            visualDensity: VisualDensity.compact,
            padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 4)),
          ),
          segments: [
            for (final n in barsPerLineChoices)
              ButtonSegment(value: n, label: Text(n == 0 ? 'Auto' : '$n', maxLines: 1, softWrap: false)),
          ],
          selected: {_selected},
          onSelectionChanged: (v) {
            setState(() => _selected = v.single);
            widget.onSelected(v.single);
          },
        ),
      ],
    ),
  );
}

/// A short label in a tinted box.
class _Badge extends StatelessWidget {
  final String label;
  final String tooltip;
  final Color background;
  final Color foreground;

  const _Badge(this.label, {required this.tooltip, required this.background, required this.foreground});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(6)),
      child: Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: foreground)),
    ),
  );
}

/// A small "Pad" label for practice pad exercises.
class PadBadge extends StatelessWidget {
  const PadBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _Badge(
      'Pad',
      tooltip: 'Practice pad',
      background: scheme.tertiaryContainer,
      foreground: scheme.onTertiaryContainer,
    );
  }
}

/// A small "75 bpm" label, in the color of tempos in variation text.
class TempoBadge extends StatelessWidget {
  final double bpm;

  const TempoBadge(this.bpm, {super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = Accents.of(scheme).value;
    return _Badge(
      '${bpm.round()} bpm',
      tooltip: 'Tempo to practice at',
      background: Color.alphaBlend(color.withValues(alpha: 0.12), scheme.surface),
      foreground: color,
    );
  }
}

/// A dot in the color of a book; nothing for a collection that isn't one.
class BookDot extends StatelessWidget {
  final Collection? collection;

  const BookDot(this.collection, {super.key});

  @override
  Widget build(BuildContext context) {
    final index = collection?.library.books.indexOf(collection!) ?? -1;
    if (index < 0) return const SizedBox.shrink();
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: Accents.book(index), shape: BoxShape.circle),
    );
  }
}

const levelNames = {1: 'Beginner', 2: 'Easy', 3: 'Intermediate', 4: 'Advanced', 5: 'Expert'};

/// A small "Level 2 · Easy" style label.
class LevelBadge extends StatelessWidget {
  final int level;

  const LevelBadge(this.level, {super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _Badge(
      levelNames[level] ?? 'Level $level',
      tooltip: 'Level $level of 5',
      background: scheme.secondaryContainer,
      foreground: scheme.onSecondaryContainer,
    );
  }
}

/// "Dec 29", or "Dec 29, 2026".
String shortDate(DateTime d, {bool withYear = false}) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${months[d.month - 1]} ${d.day}${withYear ? ', ${d.year}' : ''}';
}

/// Asks whether to leave a page with something unsaved on it, and leaves.
Future<void> confirmLeaving(BuildContext context) async {
  final leave = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Leave without saving?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep editing')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Leave')),
      ],
    ),
  );
  if (leave == true && context.mounted) Navigator.pop(context);
}
