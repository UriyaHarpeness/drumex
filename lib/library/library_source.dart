import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'library.dart';
import 'user_library.dart';

/// Keeps a folder readable between runs. On macOS the app is sandboxed, so a picked folder is
/// remembered as a security-scoped bookmark; elsewhere the path itself is enough.
class FolderAccess {
  static const _channel = MethodChannel('drumex/bookmarks');

  const FolderAccess();

  bool get _bookmarks => !kIsWeb && Platform.isMacOS;

  /// Whether this platform can pick a folder at all.
  bool get supported => !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);

  Future<String?> pick() => getDirectoryPath(confirmButtonText: 'Use this folder');

  /// What to save so [open] can reach [path] next time.
  Future<String> remember(String path) async =>
      _bookmarks ? (await _channel.invokeMethod<String>('create', path))! : path;

  /// The folder path for something [remember] returned, now readable; null when it is gone.
  Future<String?> open(String saved) async => _bookmarks ? _channel.invokeMethod<String>('resolve', saved) : saved;
}

/// The library in use: the files that ship with the app, plus the `.yaml` files of a folder the
/// user picked (a folder file replaces a bundled one with the same name). Reloads when the
/// folder's files change.
class LibrarySource extends ChangeNotifier {
  final Future<Map<String, String>> Function()? _loadBundled;

  /// How folders are picked and kept readable.
  final FolderAccess access;
  final bool showcase;

  /// The exercises and variations written in the app; null when nothing can be saved.
  final UserLibrary? user;

  Map<String, String> _bundled = const {};
  Map<String, String> _fromFolder = const {};
  List<LibraryIssue> _folderIssues = const [];
  Library? _library;
  String? _folder;
  String? _folderError;
  StreamSubscription<FileSystemEvent>? _watch;
  Timer? _debounce;
  SharedPreferences? _prefs;

  LibrarySource(
    AssetBundle bundle, {
    FolderAccess access = const FolderAccess(),
    bool showcase = true,
    UserLibrary? user,
  }) : this.withFiles(() => _assetFiles(bundle), access: access, showcase: showcase, user: user);

  /// Bundled files from [load] instead of the app's assets (tests).
  LibrarySource.withFiles(
    Future<Map<String, String>> Function() load, {
    this.access = const FolderAccess(),
    this.showcase = true,
    this.user,
  }) : _loadBundled = load;

  /// A source that never changes (tests).
  LibrarySource.fixed(Library library, {this.showcase = true})
    : _loadBundled = null,
      access = const FolderAccess(),
      user = null {
    _library = library;
  }

  static Future<Map<String, String>> _assetFiles(AssetBundle bundle) async {
    final manifest = await AssetManifest.loadFromAssetBundle(bundle);
    return {
      for (final path in manifest.listAssets())
        if (path.startsWith('assets/library/') && _isYaml(path))
          path.substring('assets/library/'.length): await bundle.loadString(path),
    };
  }

  /// Null until [load] finishes.
  Library? get library => _library;

  /// The library folder in use, if any.
  String? get folder => _folder;

  /// Why the saved folder could not be read, if it couldn't.
  String? get folderError => _folderError;

  bool get canPickFolder => _loadBundled != null && access.supported;

  /// File names from the folder, to tell them apart from the bundled ones.
  final Set<String> folderFiles = {};

  Future<void> load() async {
    final loadBundled = _loadBundled;
    if (loadBundled == null) return;
    _bundled = await loadBundled();
    await user?.load();
    user?.addListener(_parse);
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      final saved = p.getString('libraryFolder');
      if (saved != null) {
        final path = await access.open(saved);
        if (path == null) {
          _folderError = 'The library folder is no longer available. Choose it again.';
        } else {
          _folder = path;
        }
      }
    } catch (e) {
      _folderError = 'Could not open the library folder: $e';
    }
    await _reload();
    _startWatching();
  }

  /// Asks for a folder and uses it. Returns false when the user cancels.
  Future<bool> pickFolder() async {
    final path = await access.pick();
    if (path == null) return false;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setString('libraryFolder', await access.remember(path));
    } catch (e) {
      debugPrint('Library folder not remembered: $e');
    }
    _folder = path;
    _folderError = null;
    await _reload();
    _startWatching();
    return true;
  }

  /// Goes back to the bundled files only.
  Future<void> forgetFolder() async {
    await _prefs?.remove('libraryFolder');
    _folder = null;
    _folderError = null;
    await _watch?.cancel();
    _watch = null;
    await _reload();
  }

  /// Reads everything again (the folder may be on a drive that does not report changes).
  Future<void> reload() => _reload();

  Future<void> _reload() async {
    final files = <String, String>{};
    folderFiles.clear();
    final folder = _folder;
    final issues = <LibraryIssue>[];
    if (folder != null) {
      try {
        final entries = Directory(folder).listSync().whereType<File>().where((f) => _isYaml(f.path)).toList()
          ..sort((a, b) => a.path.compareTo(b.path));
        for (final f in entries) {
          final name = f.uri.pathSegments.last;
          try {
            files[name] = await f.readAsString();
            folderFiles.add(name);
          } on FileSystemException catch (e) {
            issues.add(LibraryIssue(name, 1, 'could not read the file: ${e.message}'));
          }
        }
      } on FileSystemException catch (e) {
        _folderError = 'Could not read the library folder: ${e.message}';
      }
    }
    _fromFolder = files;
    _folderIssues = issues;
    _parse();
  }

  /// Builds the library from the files already read and what was saved in the app.
  void _parse() {
    final mine = user;
    final saved = mine != null && !mine.isEmpty;
    _library =
        Library.parse({..._bundled, ..._fromFolder, if (saved) UserLibrary.fileName: mine.toYaml()}, showcase: showcase)
          ..issues.addAll([
            ..._folderIssues,
            if (saved && _fromFolder.containsKey(UserLibrary.fileName))
              const LibraryIssue(
                UserLibrary.fileName,
                1,
                'the exercises saved in the app use this file name; rename the file in the library folder to see both',
              ),
          ]);
    notifyListeners();
  }

  void _startWatching() {
    _watch?.cancel();
    _watch = null;
    final folder = _folder;
    if (folder == null) return;
    try {
      _watch = Directory(folder).watch().listen((e) {
        if (!_isYaml(e.path)) return;
        _debounce?.cancel();
        _debounce = Timer(const Duration(milliseconds: 300), _reload);
      }, onError: (Object e) => debugPrint('Library folder not watched: $e'));
    } catch (e) {
      debugPrint('Library folder not watched: $e');
    }
  }

  static bool _isYaml(String path) => path.endsWith('.yaml') || path.endsWith('.yml');

  @override
  void dispose() {
    user?.removeListener(_parse);
    _watch?.cancel();
    _debounce?.cancel();
    super.dispose();
  }
}

/// Makes the [LibrarySource] available below it; [of] rebuilds when the library reloads.
class LibraryScope extends InheritedNotifier<LibrarySource> {
  const LibraryScope({super.key, required LibrarySource source, required super.child}) : super(notifier: source);

  static LibrarySource? read(BuildContext context) => context.getInheritedWidgetOfExactType<LibraryScope>()?.notifier;

  static LibrarySource? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LibraryScope>()?.notifier;
}
