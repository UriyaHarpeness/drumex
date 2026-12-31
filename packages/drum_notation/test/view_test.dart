import 'package:drum_notation/drum_notation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_fonts.dart';

final _score = Score(
  measures: [
    for (var i = 0; i < 12; i++) Measure(up: [for (var b = 0; b < 4; b++) NoteEvent.single(Drums.snare, Dur.quarter)]),
  ],
);

void main() {
  setUpAll(loadTestFonts);

  late NotationController controller;
  late List<(int, int)> selections;
  late List<int> taps;

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: DrumNotationView(
        score: _score,
        style: NotationStyle(textStyle: testStyle.textStyle, showCounts: true),
        controller: controller,
        enableZoom: false,
        onTap: (hit) => taps.add(hit.measureIndex),
        onSelectBars: selections.add,
      ),
    ),
  );

  setUp(() {
    controller = NotationController();
    selections = [];
    taps = [];
  });

  Offset bar(int index) {
    final m = controller.layout!.measureBox(index);
    final s = controller.layout!.systems[m.system];
    return Offset((m.x0 + m.x1) / 2, (s.staffTop + s.staffBottom) / 2);
  }

  Future<void> drag(WidgetTester tester, Offset from, Offset to, PointerDeviceKind kind, {Duration? hold}) async {
    final gesture = await tester.startGesture(from, kind: kind);
    if (hold != null) await tester.pump(hold);
    for (var i = 1; i <= 4; i++) {
      await gesture.moveTo(Offset.lerp(from, to, i / 4)!);
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets('dragging with the mouse picks bars, in either direction and across lines', (tester) async {
    await pump(tester);
    expect(controller.layout!.systems.length, greaterThan(1));
    await drag(tester, bar(1), bar(2), PointerDeviceKind.mouse);
    await drag(tester, bar(7), bar(2), PointerDeviceKind.mouse);
    expect(selections, [(1, 2), (2, 7)]);
    expect(taps, isEmpty);
  });

  testWidgets('an unsteady click is still a tap', (tester) async {
    await pump(tester);
    await drag(tester, bar(1), bar(1) + const Offset(5, 0), PointerDeviceKind.mouse);
    await tester.tapAt(bar(2), kind: PointerDeviceKind.mouse);
    expect(selections, isEmpty);
    expect(taps, [1, 2]);
  });

  testWidgets('by touch a drag scrolls, and picks bars after a long press', (tester) async {
    await pump(tester);
    await drag(tester, bar(1), bar(2), PointerDeviceKind.touch);
    expect(selections, isEmpty);
    await drag(tester, bar(1), bar(2), PointerDeviceKind.touch, hold: kLongPressTimeout * 2);
    expect(selections, [(1, 2)]);
  });

  testWidgets('rebuilding with an equal style keeps the layout', (tester) async {
    await pump(tester);
    final layout = controller.layout;
    await pump(tester);
    expect(controller.layout, same(layout));
  });

  testWidgets('a bar wider than the view is drawn smaller when asked to', (tester) async {
    final dense = Score(
      measures: [
        Measure(up: [for (var i = 0; i < 32; i++) NoteEvent.single(Drums.snare, Dur.thirtySecond)]),
      ],
    );
    Future<Size> sizeWith({required bool shrink}) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 340,
              child: DrumNotationView(
                score: dense,
                style: testStyle,
                controller: controller,
                scrollable: false,
                shrinkToFit: shrink,
              ),
            ),
          ),
        ),
      );
      return controller.layout!.size;
    }

    expect((await sizeWith(shrink: false)).width, greaterThan(340));
    expect((await sizeWith(shrink: true)).width, lessThanOrEqualTo(341));
    expect(controller.layout!.staffSpace, lessThan(testStyle.staffSpace));
  });
}
