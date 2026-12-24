import 'package:drumex/ui/variation_editor.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the scroll length stays fixed while scrolling the reference', (tester) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VariationEditor(initial: '', check: (_) => null),
        ),
      ),
    );
    await tester.tap(find.text('All changes'));
    await tester.pumpAndSettle();

    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable).first);
    final extent = scrollable.position.maxScrollExtent;
    expect(extent, greaterThan(0));
    for (var i = 0; i < 20; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(scrollable.position.maxScrollExtent, extent);
    }
    expect(scrollable.position.pixels, extent);
  });
}
