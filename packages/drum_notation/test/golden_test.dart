@Tags(['golden'])
library;

import 'dart:convert';

import 'package:drum_notation/drum_notation.dart';
import 'package:drum_notation/samples.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_fonts.dart';

/// Pixel comparisons against test/goldens. After an intended rendering change, regenerate with
/// `flutter test --update-goldens test/golden_test.dart` and review the new images.
void main() {
  setUpAll(loadTestFonts);

  Future<void> pumpScore(
    WidgetTester tester,
    Score score,
    NotationStyle style, {
    NotationController? controller,
    double width = 900,
    double height = 700,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          child: ColoredBox(
            color: style.backgroundColor ?? const Color(0xFFFFFFFF),
            child: DrumNotationView(score: score, style: style, controller: controller, enableZoom: false),
          ),
        ),
      ),
    );
  }

  for (final entry in sampleScores.entries) {
    final name = entry.key.toLowerCase().replaceAll(' ', '_');
    testWidgets('golden: $name', (tester) async {
      await pumpScore(tester, entry.value(), testStyle);
      await expectLater(find.byType(RepaintBoundary).first, matchesGoldenFile('goldens/$name.png'));
    });
  }

  testWidgets('golden: dark theme', (tester) async {
    await pumpScore(tester, techniques(), testStyle.withColors(NotationColors.dark));
    await expectLater(find.byType(RepaintBoundary).first, matchesGoldenFile('goldens/techniques_dark.png'));
  });

  for (final mode in CursorMode.values) {
    testWidgets('golden: cursor ${mode.name}', (tester) async {
      final controller = NotationController();
      await pumpScore(
        tester,
        funkGroove(),
        testStyle.copyWith(showLegend: false, cursorMode: mode),
        controller: controller,
        height: 360,
      );
      controller.position = 0.25 + 1 / 32;
      await tester.pump();
      await expectLater(find.byType(RepaintBoundary).first, matchesGoldenFile('goldens/cursor_${mode.name}.png'));
    });
  }

  test('PDF export is vector', () async {
    final bytes = await NotationExporter.pdf(techniques(), style: testStyle.copyWith(padding: EdgeInsets.zero));
    final text = latin1.decode(bytes);
    expect(text, startsWith('%PDF'));
    expect(text, isNot(contains('/Subtype /Image')));
    expect(text, contains('/Helvetica'));
  });
}
