import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/material.dart';

import '../app_settings.dart';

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
  const DisplayMenuButton({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return PopupMenuButton<String>(
      tooltip: 'Display',
      icon: const Icon(Icons.tune_outlined),
      itemBuilder: (_) => [
        CheckedPopupMenuItem(value: 'counts', checked: s.counts, child: const Text('Counts')),
        CheckedPopupMenuItem(value: 'sticking', checked: s.sticking, child: const Text('Sticking')),
        CheckedPopupMenuItem(value: 'legend', checked: s.legend, child: const Text('Legend')),
        CheckedPopupMenuItem(
          value: 'layout',
          checked: s.layout == NotationLayoutMode.continuous,
          child: const Text('One long line'),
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
          case ['layout']:
            s.layout = s.layout == NotationLayoutMode.page ? NotationLayoutMode.continuous : NotationLayoutMode.page;
          case ['cursor', final name]:
            s.cursor = CursorMode.values.byName(name);
        }
      },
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
    return Tooltip(
      message: 'Level $level of 5',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(6)),
        child: Text(
          levelNames[level] ?? 'Level $level',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSecondaryContainer),
        ),
      ),
    );
  }
}
