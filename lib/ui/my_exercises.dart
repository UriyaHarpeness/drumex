import 'dart:convert';

import 'package:file_selector/file_selector.dart' show XTypeGroup;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../audio/metronome.dart';
import '../library/user_library.dart';
import '../practice_log.dart';
import 'backup_dialog.dart';
import 'exercise_editor.dart';
import 'homework_editor.dart';
import 'save_file.dart';

/// The home page's menu for writing exercises and homework, exporting them, and backing everything up.
class MyExercisesButton extends StatelessWidget {
  final UserLibrary user;
  final ClickSound clickSound;

  const MyExercisesButton({super.key, required this.user, required this.clickSound});

  @override
  Widget build(BuildContext context) => PopupMenuButton<VoidCallback>(
    tooltip: 'My exercises',
    icon: const Icon(Icons.edit_note),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: () => Navigator.of(context).push(ExerciseEditor.route(user: user)),
        child: const Text('Write a new exercise…'),
      ),
      PopupMenuItem(
        value: () => LessonEditor.open(context, clickSound: clickSound),
        child: const Text('Add homework…'),
      ),
      PopupMenuItem(
        enabled: !user.isEmpty,
        value: () => showYamlExport(context, user),
        child: const Text('Export my exercises and homework…'),
      ),
      if (PracticeScope.read(context) case final log?) ...[
        const PopupMenuDivider(),
        PopupMenuItem(
          enabled: !user.isEmpty || !log.isEmpty,
          value: () => showBackup(context, user, log),
          child: const Text('Back up everything…'),
        ),
        PopupMenuItem(value: () => restoreBackup(context, user, log), child: const Text('Restore a backup…')),
      ],
    ],
    onSelected: (action) => action(),
  );
}

Future<void> showYamlExport(BuildContext context, UserLibrary user) => showDialog<void>(
  context: context,
  builder: (_) => _YamlExportDialog(yaml: user.toYaml()),
);

/// The saved exercises and variations as a library file, to copy, save or share.
class _YamlExportDialog extends StatelessWidget {
  final String yaml;

  const _YamlExportDialog({required this.yaml});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('My exercises'),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'A library file, with every exercise, variation and lesson saved in the app. Put it in a library folder to '
              'use it in DrumEx on another computer.',
            ),
            const SizedBox(height: 12),
            Flexible(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(yaml, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        TextButton(
          onPressed: () async {
            final messenger = ScaffoldMessenger.maybeOf(context);
            await Clipboard.setData(ClipboardData(text: yaml));
            messenger?.showSnackBar(const SnackBar(content: Text('Copied')));
          },
          child: const Text('Copy'),
        ),
        SaveOrShareButtons(
          file: ExportedFile(
            bytes: utf8.encode(yaml),
            // Not the name the app itself uses, so the file can join it in a library folder.
            name: 'drumex-exercises.yaml',
            extension: 'yaml',
            mimeType: 'application/yaml',
            type: const XTypeGroup(label: 'Library file', extensions: ['yaml', 'yml']),
          ),
        ),
      ],
    );
  }
}

/// Asks before deleting something; true to go ahead.
Future<bool> confirmDelete(BuildContext context, String what, {String? note}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete $what?'),
        content: note == null ? null : Text(note),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    ) ??
    false;

/// Where to save changes: as a variation of the exercise they were made on, or on their own.
enum SaveAs { variation, exercise }

/// Asks for a name for the current changes, and what to save them as.
class SaveChangesDialog extends StatefulWidget {
  /// Whether there is written text; picked variations alone can only become an exercise.
  final bool canBeVariation;
  final String exerciseTitle;

  /// Names of the exercise's variations, which a new one can't repeat.
  final Iterable<String> taken;

  const SaveChangesDialog({super.key, required this.canBeVariation, required this.exerciseTitle, required this.taken});

  @override
  State<SaveChangesDialog> createState() => _SaveChangesDialogState();
}

class _SaveChangesDialogState extends State<SaveChangesDialog> {
  final _name = TextEditingController();
  late SaveAs _as = widget.canBeVariation ? SaveAs.variation : SaveAs.exercise;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _isTaken =>
      _as == SaveAs.variation && widget.taken.any((n) => n.toLowerCase() == _name.text.trim().toLowerCase());

  bool get _ok => _name.text.trim().isNotEmpty && !_isTaken;

  void _save() {
    if (_ok) Navigator.pop(context, (name: _name.text.trim(), saveAs: _as));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Save the changes'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.canBeVariation) ...[
            SegmentedButton<SaveAs>(
              segments: const [
                ButtonSegment(value: SaveAs.variation, label: Text('Variation')),
                ButtonSegment(value: SaveAs.exercise, label: Text('New exercise')),
              ],
              selected: {_as},
              onSelectionChanged: (v) => setState(() => _as = v.single),
            ),
            const SizedBox(height: 12),
          ],
          Text(switch (_as) {
            SaveAs.variation => 'Your changes join the variations of "${widget.exerciseTitle}".',
            SaveAs.exercise => 'The exercise as it is now, with everything picked, joins "My exercises".',
          }),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Name',
              border: const OutlineInputBorder(),
              errorText: _isTaken ? 'There is already a variation with this name' : null,
            ),
            onSubmitted: (_) => _save(),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: _ok ? _save : null, child: const Text('Save')),
    ],
  );
}
