import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

bool get _canSaveToFile =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux);

/// "drum-notation.png" from a title like "Rock / Basic beat".
String imageFileName(String? title) {
  final slug = (title ?? '').toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
  return '${slug.isEmpty ? 'drum-notation' : slug}.png';
}

/// A preview of an exported image with buttons to save or share it.
class ImageExportDialog extends StatelessWidget {
  final Uint8List png;
  final String fileName;

  const ImageExportDialog({super.key, required this.png, required this.fileName});

  XFile get _file => XFile.fromData(png, mimeType: 'image/png', name: fileName);

  Future<void> _save(BuildContext context) async {
    final location = await getSaveLocation(
      suggestedName: fileName,
      acceptedTypeGroups: const [
        XTypeGroup(label: 'PNG image', extensions: ['png'], uniformTypeIdentifiers: ['public.png']),
      ],
    );
    if (location == null) return;
    var path = location.path;
    if (!path.toLowerCase().endsWith('.png')) path = '$path.png';
    await _file.saveTo(path);
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.pop(context);
    messenger?.showSnackBar(SnackBar(content: Text('Saved $path')));
  }

  Future<void> _share(BuildContext button) async {
    final box = button.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [_file],
        fileNameOverrides: [fileName],
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(child: InteractiveViewer(child: Image.memory(png))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(fileName, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                ),
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
                const SizedBox(width: 8),
                Builder(
                  builder: (button) => _canSaveToFile
                      ? OutlinedButton.icon(
                          onPressed: () => _share(button),
                          icon: const Icon(Icons.ios_share, size: 18),
                          label: const Text('Share'),
                        )
                      : FilledButton.icon(
                          onPressed: () => _share(button),
                          icon: const Icon(Icons.ios_share, size: 18),
                          label: const Text('Share'),
                        ),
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
            ),
          ),
        ],
      ),
    );
  }
}
