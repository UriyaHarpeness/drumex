import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'library/library.dart';
import 'library/library_source.dart';
import 'library/user_library.dart';
import 'audio/metronome.dart';
import 'practice_log.dart';
import 'startup.dart';
import 'ui/help_page.dart';
import 'ui/shortcuts.dart';
import 'ui/library_page.dart';
import 'ui/sounds_tab.dart';

/// Opens an exercise at launch, for authors: `--dart-define=DRUMEX_OPEN=grooves/rock-basic`,
/// optionally with variations: `--dart-define="DRUMEX_VARIATIONS=In 6/8;Half time"`.
const _openAtLaunch = String.fromEnvironment('DRUMEX_OPEN');
const _variationsAtLaunch = String.fromEnvironment('DRUMEX_VARIATIONS');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = AppSettings();
  final source = LibrarySource(rootBundle, user: UserLibrary());
  final sound = SoloudClickSound();
  final log = PracticeLog();
  runApp(
    DrumexApp(
      clickSound: sound,
      settings: settings,
      source: source,
      log: log,
      startup: Startup([
        StartupStep('Reading settings', () => Future.wait([settings.load(), log.load()])),
        StartupStep('Loading the library', source.load),
        // Playback waits for the sounds itself, so a slow audio device only delays the first play.
        StartupStep('Preparing sounds', () => sound.init().timeout(const Duration(seconds: 5), onTimeout: () {})),
      ]),
    ),
  );
}

const _appBar = AppBarTheme(actionsPadding: EdgeInsets.only(right: 8));

class DrumexApp extends StatefulWidget {
  final ClickSound clickSound;
  final AppSettings? settings;
  final LibrarySource source;
  final PracticeLog? log;

  /// Settings, the library and the sounds, prepared behind a loading screen.
  final Startup? startup;

  const DrumexApp({
    super.key,
    this.clickSound = const SilentClickSound(),
    this.settings,
    required this.source,
    this.log,
    this.startup,
  });

  @override
  State<DrumexApp> createState() => _DrumexAppState();
}

class _DrumexAppState extends State<DrumexApp> {
  late final AppSettings _settings = widget.settings ?? AppSettings();
  late final PracticeLog _log = widget.log ?? PracticeLog();
  late final Future<void> _loading = widget.startup?.done ?? Future.value();
  final _navigator = GlobalKey<NavigatorState>();

  /// The library first shown; [_openAtLaunch] applies only to it, not after every reload.
  Library? _launched;

  void _help(HelpTab tab) {
    final navigator = _navigator.currentState;
    if (navigator != null) showHelp(navigator, tab);
  }

  /// The macOS menu bar, with the app's help in the Help menu.
  Widget _withMenus(Widget child) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.macOS) return child;
    PlatformMenuItemGroup provided(List<PlatformProvidedMenuItemType> types) => PlatformMenuItemGroup(
      members: [
        for (final type in types)
          if (PlatformProvidedMenuItem.hasMenu(type)) PlatformProvidedMenuItem(type: type),
      ],
    );
    return PlatformMenuBar(
      menus: [
        PlatformMenu(
          label: 'DrumEx',
          menus: [
            PlatformMenuItemGroup(
              members: [PlatformMenuItem(label: 'About DrumEx', onSelected: () => _help(HelpTab.about))],
            ),
            provided([PlatformProvidedMenuItemType.servicesSubmenu]),
            provided([
              PlatformProvidedMenuItemType.hide,
              PlatformProvidedMenuItemType.hideOtherApplications,
              PlatformProvidedMenuItemType.showAllApplications,
            ]),
            provided([PlatformProvidedMenuItemType.quit]),
          ],
        ),
        PlatformMenu(
          label: 'Window',
          menus: [
            provided([
              PlatformProvidedMenuItemType.minimizeWindow,
              PlatformProvidedMenuItemType.zoomWindow,
              PlatformProvidedMenuItemType.toggleFullScreen,
            ]),
          ],
        ),
        PlatformMenu(
          label: 'Help',
          menus: [
            PlatformMenuItem(label: 'DrumEx Help', onSelected: () => _help(HelpTab.guide)),
            PlatformMenuItem(label: 'Writing Changes', onSelected: () => _help(HelpTab.changes)),
            PlatformMenuItem(label: 'Sounds', onSelected: () => _help(HelpTab.sounds)),
            PlatformMenuItem(label: 'Keyboard Shortcuts', onSelected: () => _help(HelpTab.shortcuts)),
          ],
        ),
      ],
      child: child,
    );
  }

  @override
  void dispose() {
    widget.clickSound.dispose();
    widget.source.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    settings: _settings,
    child: SoundScope(
      sound: widget.clickSound,
      child: LibraryScope(
        source: widget.source,
        child: PracticeScope(
          log: _log,
          child: ListenableBuilder(
            listenable: _settings,
            builder: (context, _) => MaterialApp(
              title: 'DrumEx',
              navigatorKey: _navigator,
              builder: (context, child) => _withMenus(
                ShortcutKeys(
                  bindings: {
                    Shortcut.shortcutsHelp: (_) => _help(HelpTab.shortcuts),
                    Shortcut.guide: (_) => _help(HelpTab.guide),
                    Shortcut.theme: (_) => _settings.cycleTheme(),
                  },
                  child: child!,
                ),
              ),
              debugShowCheckedModeBanner: false,
              theme: ThemeData(colorSchemeSeed: Colors.indigo, brightness: Brightness.light, appBarTheme: _appBar),
              darkTheme: ThemeData(colorSchemeSeed: Colors.indigo, brightness: Brightness.dark, appBarTheme: _appBar),
              themeMode: _settings.themeMode,
              home: FutureBuilder<void>(
                future: _loading,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Scaffold(body: Center(child: Text('Could not load the library: ${snapshot.error}')));
                  }
                  final library = LibraryScope.of(context)?.library;
                  _launched ??= library;
                  final ready = snapshot.connectionState == ConnectionState.done && library != null;
                  return AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: KeyedSubtree(
                      key: ValueKey(ready),
                      child: !ready
                          ? StartupScreen(startup: widget.startup)
                          : LibraryPage(
                              key: ObjectKey(library),
                              library: library,
                              clickSound: widget.clickSound,
                              openAtLaunch: _openAtLaunch.isEmpty || library != _launched ? null : _openAtLaunch,
                              variationsAtLaunch: [
                                for (final v in _variationsAtLaunch.split(';'))
                                  if (v.trim().isNotEmpty) v.trim(),
                              ],
                            ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
