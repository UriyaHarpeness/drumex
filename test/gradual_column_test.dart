import 'package:drumex/ui/gradual_column.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a long column is built over some frames, or at once when asked', (tester) async {
    final key = GlobalKey<GradualColumnState>();
    Future<void> show(int count) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SingleChildScrollView(
          child: GradualColumn(key: key, children: [for (var i = 0; i < count; i++) Text('$i')]),
        ),
      ),
    );
    int shown() => find.byType(Text).evaluate().length;

    await show(40);
    final first = shown();
    expect(first, inExclusiveRange(0, 40));
    await tester.pump();
    expect(shown(), inExclusiveRange(first, 40));
    await tester.pumpAndSettle();
    expect(shown(), 40);

    // More children, when all were shown.
    await show(50);
    await tester.pumpAndSettle();
    expect(shown(), 50);

    key.currentState!.restart();
    await tester.pump();
    expect(shown(), first);
    key.currentState!.complete();
    await tester.pump();
    expect(shown(), 50);
  });
}
