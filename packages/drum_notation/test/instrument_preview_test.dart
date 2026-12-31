import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('every instrument has a preview, with ledger lines only outside the staff', (tester) async {
    Future<int> linesOf(InstrumentDef instrument, int staffLines) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: InstrumentPreview(instrument: instrument, staffLines: staffLines),
          ),
        ),
      );
      final painter = tester.widget<CustomPaint>(find.byType(CustomPaint)).painter!;
      final canvas = TestRecordingCanvas();
      painter.paint(canvas, tester.getSize(find.byType(CustomPaint)));
      expect(find.bySemanticsLabel('${instrument.name}, staff position ${instrument.staffPosition}'), findsOneWidget);
      expect(canvas.invocations.where((i) => i.invocation.memberName == #drawParagraph), hasLength(1));
      return canvas.invocations.where((i) => i.invocation.memberName == #drawLine).length;
    }

    for (final instrument in DrumKit.standard().instruments.values) {
      final outside = instrument.staffPosition.abs() ~/ 2 - 2;
      expect(await linesOf(instrument, 5), 5 + (outside > 0 ? outside : 0), reason: instrument.id);
      expect(await linesOf(instrument, 2), 2, reason: instrument.id);
    }
  });
}
