import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'library/library.dart';
import 'library/pattern.dart';

/// App-wide preferences: theme, how notation is shown, click timing. Saved between runs.
class AppSettings extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.system;
  bool _counts = true;
  bool _sticking = true;
  bool _legend = false;
  CursorMode _cursor = CursorMode.stepped;
  NotationLayoutMode _layout = NotationLayoutMode.page;
  int _syncOffsetMs = 0;

  // Bar layout; null follows each exercise's suggestion.
  bool? _evenBars;
  int? _barsPerLine;
  bool? _proportional;
  HandsView _hands = HandsView.auto;
  SharedPreferences? _prefs;

  ThemeMode get themeMode => _themeMode;
  bool get counts => _counts;
  bool get sticking => _sticking;
  bool get legend => _legend;
  CursorMode get cursor => _cursor;
  NotationLayoutMode get layout => _layout;
  int get syncOffsetMs => _syncOffsetMs;

  /// Whether any bar layout option overrides the exercises' suggestions.
  bool get overridesBarLayout => _evenBars != null || _barsPerLine != null || _proportional != null;

  /// The bar layout in effect for an exercise suggesting [hint].
  BarLayout barLayout(BarLayout? hint) => BarLayout(
    even: _evenBars ?? hint?.even ?? false,
    perLine: _barsPerLine ?? hint?.perLine ?? 0,
    proportional: _proportional ?? hint?.proportional ?? false,
  );

  HandsView get hands => _hands;
  set hands(HandsView v) => _update(() => _hands = v);

  set evenBars(bool v) => _update(() => _evenBars = v);
  set barsPerLine(int v) => _update(() => _barsPerLine = v);
  set proportional(bool v) => _update(() => _proportional = v);
  void followExerciseLayout() => _update(() => _evenBars = _barsPerLine = _proportional = null);

  set themeMode(ThemeMode v) => _update(() => _themeMode = v);
  set counts(bool v) => _update(() => _counts = v);
  set sticking(bool v) => _update(() => _sticking = v);
  set legend(bool v) => _update(() => _legend = v);
  set cursor(CursorMode v) => _update(() => _cursor = v);
  set layout(NotationLayoutMode v) => _update(() => _layout = v);
  set syncOffsetMs(int v) => _update(() => _syncOffsetMs = v);

  /// Light, then dark, then following the system.
  void cycleTheme() => themeMode = switch (_themeMode) {
    ThemeMode.system => ThemeMode.light,
    ThemeMode.light => ThemeMode.dark,
    ThemeMode.dark => ThemeMode.system,
  };

  NotationStyle notationStyle(Brightness brightness, {BarLayout? hint}) {
    final bars = barLayout(hint);
    return NotationStyle(
      showCounts: _counts,
      showSticking: _sticking,
      showLegend: _legend,
      cursorMode: _cursor,
      evenMeasures: bars.even,
      measuresPerSystem: bars.perLine,
      proportionalSpacing: bars.proportional,
    ).withColors(NotationColors.of(brightness));
  }

  Future<void> load() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      T pick<T extends Enum>(List<T> values, String key, T fallback) =>
          values.asNameMap()[p.getString(key)] ?? fallback;
      _themeMode = pick(ThemeMode.values, 'themeMode', _themeMode);
      _cursor = pick(CursorMode.values, 'cursor', _cursor);
      _layout = pick(NotationLayoutMode.values, 'layout', _layout);
      _hands = pick(HandsView.values, 'hands', _hands);
      _counts = p.getBool('counts') ?? _counts;
      _sticking = p.getBool('sticking') ?? _sticking;
      _legend = p.getBool('legend') ?? _legend;
      _syncOffsetMs = p.getInt('syncOffsetMs') ?? _syncOffsetMs;
      _evenBars = p.getBool('evenBars');
      _barsPerLine = p.getInt('barsPerLine');
      _proportional = p.getBool('proportional');
      notifyListeners();
    } catch (e) {
      debugPrint('Settings not loaded: $e');
    }
  }

  void _update(VoidCallback change) {
    change();
    notifyListeners();
    final p = _prefs;
    if (p == null) return;
    p.setString('themeMode', _themeMode.name);
    p.setString('cursor', _cursor.name);
    p.setString('layout', _layout.name);
    p.setString('hands', _hands.name);
    p.setBool('counts', _counts);
    p.setBool('sticking', _sticking);
    p.setBool('legend', _legend);
    p.setInt('syncOffsetMs', _syncOffsetMs);
    void put<T>(String key, T? v, Future<bool> Function(String, T) set) => v == null ? p.remove(key) : set(key, v);
    put('evenBars', _evenBars, p.setBool);
    put('barsPerLine', _barsPerLine, p.setInt);
    put('proportional', _proportional, p.setBool);
  }
}

/// Makes [AppSettings] available below it; widgets using [of] rebuild when it changes.
class AppScope extends InheritedNotifier<AppSettings> {
  const AppScope({super.key, required AppSettings settings, required super.child}) : super(notifier: settings);

  static AppSettings of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppSettings read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
