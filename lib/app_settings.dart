import 'dart:convert';

import 'package:drum_notation/drum_notation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audio/click_sounds.dart';
import 'library/library.dart';
import 'library/pattern.dart';

/// App-wide preferences: theme, how notation is shown, click timing. Saved between runs.
class AppSettings extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.system;
  bool _counts = true;
  bool _sticking = true;
  bool _legend = false;
  bool _straightBeams = false;
  bool _playNotes = false;
  bool _spokenCountIn = false;
  ClickPattern _clickPattern = const ClickPattern();
  ClickTone _clickTone = ClickTone.beep;
  double _clickVolume = 1;
  Map<String, double> _instrumentLevels = const {};
  CursorMode _cursor = CursorMode.stepped;
  NotationLayoutMode _layout = NotationLayoutMode.page;
  int _syncOffsetMs = 0;

  // Bar layout; null follows each exercise's suggestion.
  bool? _evenBars;
  int? _barsPerLine;
  bool? _proportional;
  HandsView _hands = HandsView.auto;
  DrumStaff? _drumStaff;
  double _zoom = 1;
  SharedPreferences? _prefs;

  /// Zoom steps for the notation, from half size to two and a half times.
  static const zoomSteps = [0.5, 0.67, 0.75, 0.8, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0, 2.5];
  static const minZoom = 0.5;
  static const maxZoom = 2.5;

  ThemeMode get themeMode => _themeMode;
  bool get counts => _counts;
  bool get sticking => _sticking;
  bool get legend => _legend;

  /// Keep every beam horizontal instead of following the notes' slope.
  bool get straightBeams => _straightBeams;

  /// Play drum sounds for the notes during practice, not just the click.
  bool get playNotes => _playNotes;
  set playNotes(bool v) => _update(() => _playNotes = v);

  /// Say "one, two, three, four" for the count-in instead of clicking.
  bool get spokenCountIn => _spokenCountIn;
  set spokenCountIn(bool v) => _update(() => _spokenCountIn = v);

  /// Which beats the metronome accents, softens or skips.
  ClickPattern get clickPattern => _clickPattern;
  set clickPattern(ClickPattern v) => _update(() => _clickPattern = v);

  ClickTone get clickTone => _clickTone;
  set clickTone(ClickTone v) => _update(() => _clickTone = v);

  /// Metronome volume, from 0 to 1.
  double get clickVolume => _clickVolume;
  set clickVolume(double v) => _update(() => _clickVolume = v.clamp(0, 1));

  /// Volume of the drum sounds by instrument id, from 0 to 1; those at full volume are left out.
  Map<String, double> get instrumentLevels => _instrumentLevels;
  set instrumentLevels(Map<String, double> v) => _update(() => _instrumentLevels = Map.unmodifiable(v));

  CursorMode get cursor => _cursor;
  NotationLayoutMode get layout => _layout;
  int get syncOffsetMs => _syncOffsetMs;

  /// Whether any bar layout option overrides the exercises' suggestions.
  bool get overridesBarLayout =>
      _evenBars != null || _barsPerLine != null || _proportional != null || _drumStaff != null;

  /// The bar layout in effect for an exercise suggesting [hint].
  BarLayout barLayout(BarLayout? hint) => BarLayout(
    even: _evenBars ?? hint?.even ?? false,
    perLine: _barsPerLine ?? hint?.perLine ?? 0,
    proportional: _proportional ?? hint?.proportional ?? false,
  );

  /// Notation size: 1 is the normal size.
  double get zoom => _zoom;
  set zoom(double v) => _update(() => _zoom = v.clamp(minZoom, maxZoom));

  /// The next zoom step up or down from the current zoom.
  void zoomIn() => zoom = zoomSteps.firstWhere((z) => z > _zoom + 0.001, orElse: () => maxZoom);
  void zoomOut() => zoom = zoomSteps.lastWhere((z) => z < _zoom - 0.001, orElse: () => minZoom);
  void resetZoom() => zoom = 1;

  HandsView get hands => _hands;
  set hands(HandsView v) => _update(() => _hands = v);

  /// Drum set parts on five lines, or on two (hands and feet): as picked, else as the exercise
  /// suggests ([hint]).
  DrumStaff drumStaffFor(BarLayout? hint) => _drumStaff ?? hint?.staff ?? DrumStaff.fiveLines;
  set drumStaff(DrumStaff v) => _update(() => _drumStaff = v);

  set evenBars(bool v) => _update(() => _evenBars = v);
  set barsPerLine(int v) => _update(() => _barsPerLine = v);
  set proportional(bool v) => _update(() => _proportional = v);
  void followExerciseLayout() => _update(() {
    _evenBars = _barsPerLine = _proportional = null;
    _drumStaff = null;
  });

  set themeMode(ThemeMode v) => _update(() => _themeMode = v);
  set counts(bool v) => _update(() => _counts = v);
  set sticking(bool v) => _update(() => _sticking = v);
  set legend(bool v) => _update(() => _legend = v);
  set straightBeams(bool v) => _update(() => _straightBeams = v);
  set cursor(CursorMode v) => _update(() => _cursor = v);
  set layout(NotationLayoutMode v) => _update(() => _layout = v);
  set syncOffsetMs(int v) => _update(() => _syncOffsetMs = v);

  /// Light, then dark, then following the system.
  void cycleTheme() => themeMode = switch (_themeMode) {
    ThemeMode.system => ThemeMode.light,
    ThemeMode.light => ThemeMode.dark,
    ThemeMode.dark => ThemeMode.system,
  };

  /// The style to draw with; [zoomed] false keeps the normal size (for export).
  NotationStyle notationStyle(Brightness brightness, {BarLayout? hint, bool zoomed = true}) {
    final bars = barLayout(hint);
    return NotationStyle(
      staffSpace: const NotationStyle().staffSpace * (zoomed ? _zoom : 1),
      showCounts: _counts,
      showSticking: _sticking,
      showLegend: _legend,
      slopedBeams: !_straightBeams,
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
      _drumStaff = DrumStaff.values.asNameMap()[p.getString('drumStaff')];
      _counts = p.getBool('counts') ?? _counts;
      _sticking = p.getBool('sticking') ?? _sticking;
      _legend = p.getBool('legend') ?? _legend;
      _straightBeams = p.getBool('straightBeams') ?? _straightBeams;
      _playNotes = p.getBool('playNotes') ?? _playNotes;
      _spokenCountIn = p.getBool('spokenCountIn') ?? _spokenCountIn;
      if (p.getString('clickPattern') case final text?) _clickPattern = ClickPattern.decode(text);
      _clickTone = pick(ClickTone.values, 'clickTone', _clickTone);
      _clickVolume = (p.getDouble('clickVolume') ?? _clickVolume).clamp(0, 1);
      if (p.getString('instrumentLevels') case final text?) {
        _instrumentLevels = {
          for (final MapEntry(:key, :value) in (jsonDecode(text) as Map<String, Object?>).entries)
            if (value is num) key: value.toDouble().clamp(0, 1),
        };
      }
      _syncOffsetMs = p.getInt('syncOffsetMs') ?? _syncOffsetMs;
      _zoom = (p.getDouble('zoom') ?? _zoom).clamp(minZoom, maxZoom);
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
    p.setBool('straightBeams', _straightBeams);
    p.setBool('playNotes', _playNotes);
    p.setBool('spokenCountIn', _spokenCountIn);
    p.setString('clickPattern', _clickPattern.encode());
    p.setString('clickTone', _clickTone.name);
    p.setDouble('clickVolume', _clickVolume);
    p.setString('instrumentLevels', jsonEncode(_instrumentLevels));
    p.setInt('syncOffsetMs', _syncOffsetMs);
    p.setDouble('zoom', _zoom);
    void put<T>(String key, T? v, Future<bool> Function(String, T) set) => v == null ? p.remove(key) : set(key, v);
    put('evenBars', _evenBars, p.setBool);
    put('barsPerLine', _barsPerLine, p.setInt);
    put('proportional', _proportional, p.setBool);
    put('drumStaff', _drumStaff?.name, p.setString);
  }
}

/// Makes [AppSettings] available below it; widgets using [of] rebuild when it changes.
class AppScope extends InheritedNotifier<AppSettings> {
  const AppScope({super.key, required AppSettings settings, required super.child}) : super(notifier: settings);

  static AppSettings of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppSettings read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
