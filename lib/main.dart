import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'library/library_source.dart';
import 'metronome.dart';
import 'ui/library_page.dart';

/// Opens an exercise at launch, for authors: `--dart-define=DRUMX_OPEN=grooves/rock-basic`,
/// optionally with variations: `--dart-define="DRUMX_VARIATIONS=In 6/8;Half time"`.
const _openAtLaunch = String.fromEnvironment('DRUMX_OPEN');
const _variationsAtLaunch = String.fromEnvironment('DRUMX_VARIATIONS');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = AppSettings();
  final source = LibrarySource(rootBundle);
  runApp(
    DrumxApp(
      clickSound: SoloudClickSound(),
      settings: settings,
      source: source,
      loading: Future.wait([settings.load(), source.load()]),
    ),
  );
}

const _appBar = AppBarTheme(actionsPadding: EdgeInsets.only(right: 8));

class DrumxApp extends StatefulWidget {
  final ClickSound clickSound;
  final AppSettings? settings;
  final LibrarySource source;

  /// Settings and the library, read at launch.
  final Future<void>? loading;

  const DrumxApp({
    super.key,
    this.clickSound = const SilentClickSound(),
    this.settings,
    required this.source,
    this.loading,
  });

  @override
  State<DrumxApp> createState() => _DrumxAppState();
}

class _DrumxAppState extends State<DrumxApp> {
  late final AppSettings _settings = widget.settings ?? AppSettings();
  late final Future<void> _loading = widget.loading ?? Future.value();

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
          title: 'DrumX',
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
              if (snapshot.connectionState != ConnectionState.done || library == null) {
                return const Scaffold(body: Center(child: CircularProgressIndicator()));
              }
              return LibraryPage(
                key: ObjectKey(library),
                library: library,
                clickSound: widget.clickSound,
                openAtLaunch: _openAtLaunch.isEmpty ? null : _openAtLaunch,
                variationsAtLaunch: [
                  for (final v in _variationsAtLaunch.split(';'))
                    if (v.trim().isNotEmpty) v.trim(),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}
