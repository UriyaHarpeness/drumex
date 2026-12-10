import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'library/library_source.dart';
import 'metronome.dart';
import 'startup.dart';
import 'ui/library_page.dart';

/// Opens an exercise at launch, for authors: `--dart-define=DRUMEX_OPEN=grooves/rock-basic`,
/// optionally with variations: `--dart-define="DRUMEX_VARIATIONS=In 6/8;Half time"`.
const _openAtLaunch = String.fromEnvironment('DRUMEX_OPEN');
const _variationsAtLaunch = String.fromEnvironment('DRUMEX_VARIATIONS');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = AppSettings();
  final source = LibrarySource(rootBundle);
  final sound = SoloudClickSound();
  runApp(
    DrumexApp(
      clickSound: sound,
      settings: settings,
      source: source,
      startup: Startup([
        StartupStep('Reading settings', settings.load),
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

  /// Settings, the library and the sounds, prepared behind a loading screen.
  final Startup? startup;

  const DrumexApp({
    super.key,
    this.clickSound = const SilentClickSound(),
    this.settings,
    required this.source,
    this.startup,
  });

  @override
  State<DrumexApp> createState() => _DrumexAppState();
}

class _DrumexAppState extends State<DrumexApp> {
  late final AppSettings _settings = widget.settings ?? AppSettings();
  late final Future<void> _loading = widget.startup?.done ?? Future.value();

  @override
  void dispose() {
    widget.clickSound.dispose();
    widget.source.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    settings: _settings,
    child: LibraryScope(
      source: widget.source,
      child: ListenableBuilder(
        listenable: _settings,
        builder: (context, _) => MaterialApp(
          title: 'DrumEx',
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
                          openAtLaunch: _openAtLaunch.isEmpty ? null : _openAtLaunch,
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
  );
}
