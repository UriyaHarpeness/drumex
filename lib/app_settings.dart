import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide preferences: theme, how notation is shown, click timing. Saved between runs.
class AppSettings extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.system;
  bool _counts = true;
  bool _sticking = true;
  bool _legend = false;
  CursorMode _cursor = CursorMode.stepped;
  NotationLayoutMode _layout = NotationLayoutMode.page;
  int _syncOffsetMs = 0;
  SharedPreferences? _prefs;

  ThemeMode get themeMode => _themeMode;
  bool get counts => _counts;
  bool get sticking => _sticking;
  bool get legend => _legend;
  CursorMode get cursor => _cursor;
  NotationLayoutMode get layout => _layout;
  int get syncOffsetMs => _syncOffsetMs;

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

  NotationStyle notationStyle(Brightness brightness) => NotationStyle(
    showCounts: _counts,
    showSticking: _sticking,
    showLegend: _legend,
    cursorMode: _cursor,
  ).withColors(NotationColors.of(brightness));

  Future<void> load() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      T pick<T extends Enum>(List<T> values, String key, T fallback) =>
          values.asNameMap()[p.getString(key)] ?? fallback;
      _themeMode = pick(ThemeMode.values, 'themeMode', _themeMode);
      _cursor = pick(CursorMode.values, 'cursor', _cursor);
      _layout = pick(NotationLayoutMode.values, 'layout', _layout);
      _counts = p.getBool('counts') ?? _counts;
      _sticking = p.getBool('sticking') ?? _sticking;
      _legend = p.getBool('legend') ?? _legend;
      _syncOffsetMs = p.getInt('syncOffsetMs') ?? _syncOffsetMs;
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
    p.setBool('counts', _counts);
    p.setBool('sticking', _sticking);
    p.setBool('legend', _legend);
    p.setInt('syncOffsetMs', _syncOffsetMs);
  }
}

/// Makes [AppSettings] available below it; widgets using [of] rebuild when it changes.
class AppScope extends InheritedNotifier<AppSettings> {
  const AppScope({super.key, required AppSettings settings, required super.child}) : super(notifier: settings);

  static AppSettings of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppSettings read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
