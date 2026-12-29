import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

bool get _canSaveToFile =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux);

/// Something to save or share as a file.
class ExportedFile {
  final Uint8List bytes;
  final String name;

  /// Without the dot.
  final String extension;
  final String mimeType;
  final XTypeGroup type;

  const ExportedFile({
    required this.bytes,
    required this.name,
    required this.extension,
    required this.mimeType,
    required this.type,
  });

  XFile get _file => XFile.fromData(bytes, mimeType: mimeType, name: name);
}

/// Share, and Save where files can be saved; saving closes the dialog they are in.
class SaveOrShareButtons extends StatelessWidget {
  final ExportedFile file;

  const SaveOrShareButtons({super.key, required this.file});

  Future<void> _save(BuildContext context) async {
    final location = await getSaveLocation(suggestedName: file.name, acceptedTypeGroups: [file.type]);
    if (location == null) return;
    final suffix = '.${file.extension}';
    final path = location.path.toLowerCase().endsWith(suffix) ? location.path : '${location.path}$suffix';
    await file._file.saveTo(path);
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.pop(context);
    messenger?.showSnackBar(SnackBar(content: Text('Saved $path')));
  }

  Future<void> _share(BuildContext button) async {
    final box = button.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [file._file],
        fileNameOverrides: [file.name],
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const icon = Icon(Icons.ios_share, size: 18);
    const label = Text('Share');
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The share sheet points at the button.
        Builder(
          builder: (button) => _canSaveToFile
              ? OutlinedButton.icon(onPressed: () => _share(button), icon: icon, label: label)
              : FilledButton.icon(onPressed: () => _share(button), icon: icon, label: label),
        ),
        if (_canSaveToFile) ...[
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: () => _save(context),
            icon: const Icon(Icons.save_alt, size: 18),
            label: const Text('Save…'),
          ),
        ],
      ],
    );
  }
}
