import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../backup.dart';
import '../library/user_library.dart';
import '../practice_log.dart';
import 'save_file.dart';

const _backupType = XTypeGroup(
  label: 'DrumEx backup',
  extensions: ['json'],
  mimeTypes: ['application/json'],
  uniformTypeIdentifiers: ['public.json'],
);

/// Offers everything kept only in the app as one file.
Future<void> showBackup(BuildContext context, UserLibrary user, PracticeLog log) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Back up'),
    content: const SizedBox(
      width: 420,
      child: Text(
        'One file with the exercises, variations and homework written in the app, and all the practice history. '
        'Keep it somewhere safe, or restore it in DrumEx on another device.\n\n'
        'Settings and the files of a library folder are not in it.',
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      SaveOrShareButtons(
        file: ExportedFile(
          bytes: utf8.encode(Backup.write(user, log)),
          name: Backup.fileName(DateTime.now()),
          extension: 'json',
          mimeType: 'application/json',
          type: _backupType,
        ),
      ),
    ],
  ),
);

/// Asks for a backup, adds what is in it, and tells what that was.
Future<void> restoreBackup(BuildContext context, UserLibrary user, PracticeLog log) async {
  // The page is replaced when the library changes, so its context would not do.
  final navigator = Navigator.of(context);
  String title, message;
  try {
    final file = await openFile(acceptedTypeGroups: const [_backupType]);
    if (file == null) return;
    final restored = Backup.restore(utf8.decode(await file.readAsBytes()), user, log);
    title = restored.nothing ? 'Nothing to restore' : 'Restored';
    message = _describe(restored);
  } on FormatException catch (e) {
    title = 'Not restored';
    message = e.message;
  } catch (e) {
    title = 'Not restored';
    message = 'Could not read the file: $e';
  }
  if (!navigator.mounted) return;
  await showDialog<void>(
    context: navigator.context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SizedBox(width: 420, child: SingleChildScrollView(child: Text(message))),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
    ),
  );
}

String _describe(Restored restored) {
  String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
  final library = restored.library;
  final added = [
    if (library.exercises > 0) count(library.exercises, 'exercise', 'exercises'),
    if (library.variations > 0) count(library.variations, 'variation', 'variations'),
    if (library.lessons > 0) count(library.lessons, 'homework lesson', 'homework lessons'),
    if (restored.practiced > 0) 'practice history of ${count(restored.practiced, 'exercise', 'exercises')}',
  ];
  return [
    if (added.isEmpty) 'There is nothing new in this backup.' else 'Added:\n${added.map((a) => '• $a').join('\n')}',
    if (library.kept.isNotEmpty)
      'Different in the backup, and left as they are here:\n${library.kept.map((k) => '• $k').join('\n')}',
  ].join('\n\n');
}
