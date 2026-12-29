import 'package:file_selector/file_selector.dart' show XTypeGroup;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'save_file.dart';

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

  @override
  Widget build(BuildContext context) => Dialog(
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
              SaveOrShareButtons(
                file: ExportedFile(
                  bytes: png,
                  name: fileName,
                  extension: 'png',
                  mimeType: 'image/png',
                  type: const XTypeGroup(
                    label: 'PNG image',
                    extensions: ['png'],
                    uniformTypeIdentifiers: ['public.png'],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
