import 'dart:convert';

import 'package:drumex/ui/image_export.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

void main() {
  test('file names come from the title', () {
    expect(imageFileName('Rock / Basic beat'), 'rock-basic-beat.png');
    expect(imageFileName(null), 'drum-notation.png');
  });

  for (final platform in [TargetPlatform.macOS, TargetPlatform.iOS]) {
    testWidgets('the preview offers saving or sharing on ${platform.name}', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ImageExportDialog(png: _png, fileName: 'beat.png'),
          ),
        ),
      );
      expect(find.text('Share'), findsOneWidget);
      expect(find.text('Save…'), platform == TargetPlatform.macOS ? findsOneWidget : findsNothing);
      expect(find.text('beat.png'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
