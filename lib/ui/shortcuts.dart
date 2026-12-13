import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'common.dart';

/// A keyboard shortcut: the keys that trigger it, and how the help lists it.
class AppShortcut {
  /// How the keys are shown, as space-separated key names; "or" and "/" separate alternatives.
  final String keys;
  final String action;
  final List<ShortcutActivator> activators;

  /// Also works while typing in a text field (only shortcuts that can't type a character).
  final bool whileTyping;

  const AppShortcut(this.keys, this.action, this.activators, {this.whileTyping = false});
}

class ShortcutGroup {
  final String title;
  final List<AppShortcut> shortcuts;

  const ShortcutGroup(this.title, this.shortcuts);
}

bool get _apple => switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.iOS => true,
  _ => false,
};

/// [key] with Cmd on Apple platforms, Ctrl elsewhere.
SingleActivator _mod(LogicalKeyboardKey key, {bool shift = false}) =>
    SingleActivator(key, meta: _apple, control: !_apple, shift: shift);

SingleActivator _key(LogicalKeyboardKey key, {bool shift = false, bool repeats = false}) =>
    SingleActivator(key, shift: shift, includeRepeats: repeats);

/// Every shortcut in the app. The help page lists them from here, so the two can't disagree.
abstract final class Shortcut {
  static String get _m => zoomShortcutModifier;

  static AppShortcut get shortcutsHelp => const AppShortcut('?', 'Keyboard shortcuts', [CharacterActivator('?')]);
  static AppShortcut get guide =>
      const AppShortcut('F1', 'Help and guide', [SingleActivator(LogicalKeyboardKey.f1)], whileTyping: true);

  static AppShortcut get back =>
      const AppShortcut('Esc', 'Go back (from the help or a collection)', [SingleActivator(LogicalKeyboardKey.escape)]);

  static AppShortcut get search =>
      AppShortcut('$_m F or /', 'Search the library', [_mod(LogicalKeyboardKey.keyF), const CharacterActivator('/')]);
  static AppShortcut get closeSearch =>
      const AppShortcut('Esc', 'Close the search', [SingleActivator(LogicalKeyboardKey.escape)], whileTyping: true);
  static AppShortcut get chooseFolder =>
      AppShortcut('$_m O', 'Choose a library folder', [_mod(LogicalKeyboardKey.keyO)], whileTyping: true);
  static AppShortcut get reloadLibrary =>
      AppShortcut('$_m R', 'Read the library folder again', [_mod(LogicalKeyboardKey.keyR)], whileTyping: true);

  static AppShortcut get playPause => AppShortcut('Space', 'Play or pause', [_key(LogicalKeyboardKey.space)]);
  static AppShortcut get stop =>
      AppShortcut('Esc', 'Close the note info, stop, or go back', [_key(LogicalKeyboardKey.escape)]);
  static AppShortcut get previousBar => AppShortcut('←', 'Previous bar, or previous note while the note info is open', [
    _key(LogicalKeyboardKey.arrowLeft, repeats: true),
  ]);
  static AppShortcut get nextBar => AppShortcut('→', 'Next bar, or next note while the note info is open', [
    _key(LogicalKeyboardKey.arrowRight, repeats: true),
  ]);
  static AppShortcut get firstBar => AppShortcut('Home', 'Back to the first bar', [_key(LogicalKeyboardKey.home)]);
  static AppShortcut get faster =>
      AppShortcut('↑', 'Tempo up 5 bpm', [_key(LogicalKeyboardKey.arrowUp, repeats: true)]);
  static AppShortcut get slower =>
      AppShortcut('↓', 'Tempo down 5 bpm', [_key(LogicalKeyboardKey.arrowDown, repeats: true)]);
  static AppShortcut get fasterFine =>
      AppShortcut('Shift ↑', 'Tempo up 1 bpm', [_key(LogicalKeyboardKey.arrowUp, shift: true, repeats: true)]);
  static AppShortcut get slowerFine =>
      AppShortcut('Shift ↓', 'Tempo down 1 bpm', [_key(LogicalKeyboardKey.arrowDown, shift: true, repeats: true)]);
  static AppShortcut get tapTempo =>
      AppShortcut('T', 'Tap tempo: tap along a few times', [_key(LogicalKeyboardKey.keyT)]);
  static AppShortcut get resetTempo => AppShortcut('R', 'Back to the written tempo', [_key(LogicalKeyboardKey.keyR)]);
  static AppShortcut get loop => AppShortcut('L', 'Loop on or off', [_key(LogicalKeyboardKey.keyL)]);
  static AppShortcut get click => AppShortcut('M', 'Metronome click on or off', [_key(LogicalKeyboardKey.keyM)]);
  static AppShortcut get drumSounds => AppShortcut('D', 'Drum sounds on or off', [_key(LogicalKeyboardKey.keyD)]);
  static AppShortcut get practiceSettings => AppShortcut('P', 'Practice settings', [_key(LogicalKeyboardKey.keyP)]);

  static AppShortcut get previousItem =>
      AppShortcut('[', 'Previous exercise (back to All from the first)', [_key(LogicalKeyboardKey.bracketLeft)]);
  static AppShortcut get nextItem => AppShortcut(']', 'Next exercise', [_key(LogicalKeyboardKey.bracketRight)]);
  static AppShortcut get itemNumber => AppShortcut('1 … 9', 'Exercise by number', [
    for (final k in [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit9,
    ])
      _key(k),
  ]);
  static AppShortcut get allItems => AppShortcut('0', 'The whole page', [_key(LogicalKeyboardKey.digit0)]);

  static AppShortcut get zoomIn => AppShortcut('$_m +', 'Zoom in', [
    _mod(LogicalKeyboardKey.equal),
    _mod(LogicalKeyboardKey.equal, shift: true),
    _mod(LogicalKeyboardKey.add),
    _mod(LogicalKeyboardKey.numpadAdd),
  ]);
  static AppShortcut get zoomOut =>
      AppShortcut('$_m −', 'Zoom out', [_mod(LogicalKeyboardKey.minus), _mod(LogicalKeyboardKey.numpadSubtract)]);
  static AppShortcut get resetZoom =>
      AppShortcut('$_m 0', 'Actual size', [_mod(LogicalKeyboardKey.digit0), _mod(LogicalKeyboardKey.numpad0)]);
  static AppShortcut get counts => AppShortcut('C', 'Counts on or off', [_key(LogicalKeyboardKey.keyC)]);
  static AppShortcut get sticking => AppShortcut('S', 'Sticking on or off', [_key(LogicalKeyboardKey.keyS)]);
  static AppShortcut get theme =>
      AppShortcut('Shift T', 'Light, dark or system theme', [_key(LogicalKeyboardKey.keyT, shift: true)]);

  static AppShortcut get exportImage => AppShortcut('$_m E', 'Export an image', [_mod(LogicalKeyboardKey.keyE)]);
  static AppShortcut get printPdf => AppShortcut('$_m P', 'Print or save a PDF', [_mod(LogicalKeyboardKey.keyP)]);

  static List<ShortcutGroup> get groups => [
    ShortcutGroup('Anywhere', [shortcutsHelp, guide, theme, back]),
    ShortcutGroup('Library', [search, closeSearch, chooseFolder, reloadLibrary]),
    ShortcutGroup('Playing', [
      playPause,
      stop,
      previousBar,
      nextBar,
      firstBar,
      faster,
      slower,
      fasterFine,
      slowerFine,
      tapTempo,
      resetTempo,
      loop,
      click,
      drumSounds,
      practiceSettings,
    ]),
    ShortcutGroup('Pages with several exercises', [previousItem, nextItem, itemNumber, allItems]),
    ShortcutGroup('Display', [zoomIn, zoomOut, resetZoom, counts, sticking]),
    ShortcutGroup('Export', [exportImage, printPdf]),
  ];
}

/// Esc leaves the page.
class GoBackOnEscape extends StatelessWidget {
  final Widget child;

  const GoBackOnEscape({super.key, required this.child});

  @override
  Widget build(BuildContext context) =>
      ShortcutKeys(autofocus: true, bindings: {Shortcut.back: (_) => Navigator.of(context).maybePop()}, child: child);
}

/// Runs [bindings] for key presses inside [child]. The callback gets the index of the activator
/// that matched (which digit, for instance); a null callback leaves the keys alone. Shortcuts
/// that type a character are ignored while a text field has focus.
///
/// With [autofocus] (a page's own shortcuts) it also takes the focus back whenever the focus
/// falls to a scope above it while its page is on top, as it does when a focused text field
/// goes away; key presses would otherwise never reach it.
class ShortcutKeys extends StatefulWidget {
  final Map<AppShortcut, void Function(int index)?> bindings;
  final bool autofocus;
  final Widget child;

  const ShortcutKeys({super.key, required this.bindings, this.autofocus = false, required this.child});

  @override
  State<ShortcutKeys> createState() => _ShortcutKeysState();
}

class _ShortcutKeysState extends State<ShortcutKeys> {
  final _node = FocusNode(debugLabel: 'ShortcutKeys', skipTraversal: true);
  ModalRoute<Object?>? _route;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusChanged);
    _node.dispose();
    super.dispose();
  }

  void _focusChanged() {
    if (!widget.autofocus || !mounted || !(_route?.isCurrent ?? true)) return;
    final primary = FocusManager.instance.primaryFocus;
    if (primary is FocusScopeNode && _node.ancestors.contains(primary)) _node.requestFocus();
  }

  static bool get _typing {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null) return false;
    return context.widget is EditableText || context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final typing = _typing;
    for (final MapEntry(key: shortcut, value: run) in widget.bindings.entries) {
      if (run == null || (typing && !shortcut.whileTyping)) continue;
      for (var i = 0; i < shortcut.activators.length; i++) {
        if (shortcut.activators[i].accepts(event, HardwareKeyboard.instance)) {
          run(i);
          return KeyEventResult.handled;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) =>
      Focus(focusNode: _node, autofocus: widget.autofocus, onKeyEvent: _onKey, child: widget.child);
}
