import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'library/library.dart';
import 'metronome.dart';
import 'ui/library_page.dart';

/// Opens an exercise at launch, for authors: `--dart-define=DRUMX_OPEN=grooves/rock-basic`,
/// optionally with variations: `--dart-define="DRUMX_VARIATIONS=In 6/8;Half time"`.
const _openAtLaunch = String.fromEnvironment('DRUMX_OPEN');
const _variationsAtLaunch = String.fromEnvironment('DRUMX_VARIATIONS');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = AppSettings();
  runApp(
    DrumxApp(
      clickSound: SoloudClickSound(),
      settings: settings,
      library: Future.wait([settings.load(), Library.load(rootBundle)]).then((r) => r[1] as Library),
    ),
  );
}

const _appBar = AppBarTheme(actionsPadding: EdgeInsets.only(right: 8));

class DrumxApp extends StatefulWidget {
  final ClickSound clickSound;
  final AppSettings? settings;
  final Future<Library> library;

  const DrumxApp({super.key, this.clickSound = const SilentClickSound(), this.settings, required this.library});

  @override
  State<DrumxApp> createState() => _DrumxAppState();
}

class _DrumxAppState extends State<DrumxApp> {
  late final AppSettings _settings = widget.settings ?? AppSettings();

  @override
  void dispose() {
    widget.clickSound.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    settings: _settings,
    child: ListenableBuilder(
      listenable: _settings,
      builder: (context, _) => MaterialApp(
        title: 'DrumX',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: Colors.indigo, brightness: Brightness.light, appBarTheme: _appBar),
        darkTheme: ThemeData(colorSchemeSeed: Colors.indigo, brightness: Brightness.dark, appBarTheme: _appBar),
        themeMode: _settings.themeMode,
        home: FutureBuilder<Library>(
          future: widget.library,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Scaffold(body: Center(child: Text('Could not load the library: ${snapshot.error}')));
            }
            final library = snapshot.data;
            if (library == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
            return LibraryPage(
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
  );
}
