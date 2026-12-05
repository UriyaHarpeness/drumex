import 'dart:io';

import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Loads Bravura and a system sans-serif font (as `TestText`) so renders show real glyphs.
Future<void> loadTestFonts() async {
  final bravura = FontLoader('packages/drum_notation/Bravura')
    ..addFont(Future.value(ByteData.sublistView(File('fonts/Bravura.otf').readAsBytesSync())));
  await bravura.load();
  const candidates = [
    '/System/Library/Fonts/Supplemental/Arial.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
  ];
  for (final path in candidates) {
    final f = File(path);
    if (f.existsSync()) {
      final text = FontLoader('TestText')..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      await text.load();
      break;
    }
  }
}

const testStyle = NotationStyle(
  textStyle: TextStyle(fontFamily: 'TestText', color: Color(0xFF000000)),
  showCounts: true,
  showLegend: true,
);
