import 'dart:io';

import 'package:drumex/library/library_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Access extends FolderAccess {
  String? next;
  final Set<String> gone = {};

  @override
  bool get supported => true;

  @override
  Future<String?> pick() async => next;

  @override
  Future<String> remember(String path) async => 'bookmark:$path';

  @override
  Future<String?> open(String saved) async {
    final path = saved.substring('bookmark:'.length);
    return gone.contains(path) ? null : path;
  }
}

const _bundled = 'collection: Built in\nexercises:\n  - {id: a, title: Built-in A, tab: "sn | x... |"}\n';

void main() {
  late Directory dir;
  late _Access access;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('drumex_library');
    access = _Access();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  LibrarySource source() =>
      LibrarySource.withFiles(() async => {'grooves.yaml': _bundled}, access: access, showcase: false);

  test('folder files join the built-in ones and replace files with the same name', () async {
    File('${dir.path}/mine.yaml')
        .writeAsStringSync('collection: Mine\nexercises:\n  - {id: b, title: B, tab: "bd | x... |"}\n');
    final s = source();
    await s.load();
    expect(s.library!.collections.map((c) => c.id), ['grooves']);
    access.next = dir.path;
    expect(await s.pickFolder(), isTrue);
    expect(s.library!.collections.map((c) => c.id).toSet(), {'grooves', 'mine'});
    expect(s.folderFiles, {'mine.yaml'});

    File('${dir.path}/grooves.yaml').writeAsStringSync(_bundled.replaceAll('Built-in A', 'My A'));
    await s.reload();
    expect(s.library!.exercise('grooves/a')!.title, 'My A');

    await s.forgetFolder();
    expect(s.library!.exercise('grooves/a')!.title, 'Built-in A');
    expect(s.folder, isNull);
  });

  test('the folder is remembered, and reported when it is gone', () async {
    access.next = dir.path;
    await source().pickFolder();
    final again = source();
    await again.load();
    expect(again.folder, dir.path);

    access.gone.add(dir.path);
    final gone = source();
    await gone.load();
    expect(gone.folder, isNull);
    expect(gone.folderError, contains('no longer available'));
    expect(gone.library!.collections.single.id, 'grooves');
  });

  test('editing a file in the folder reloads the library', () async {
    final file = File('${dir.path}/mine.yaml')
      ..writeAsStringSync('collection: Mine\nexercises:\n  - {id: b, title: Old, tab: "bd | x... |"}\n');
    final s = source();
    await s.load();
    access.next = dir.path;
    await s.pickFolder();
    expect(s.library!.exercise('mine/b')!.title, 'Old');
    var reloads = 0;
    s.addListener(() => reloads++);
    file.writeAsStringSync('collection: Mine\nexercises:\n  - {id: b, title: New, tab: "bd | x... |"}\n');
    for (var i = 0; i < 50 && reloads == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(s.library!.exercise('mine/b')!.title, 'New');
    s.dispose();
  });

  test('a broken folder file shows up as a problem', () async {
    File('${dir.path}/bad.yaml').writeAsStringSync('collection: Bad\nexercises: [ {id: x\n');
    final s = source();
    await s.load();
    access.next = dir.path;
    await s.pickFolder();
    expect(s.library!.issues.single.file, 'bad.yaml');
  });
}
