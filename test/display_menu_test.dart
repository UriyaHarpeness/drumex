import 'package:drumex/app_settings.dart';
import 'package:drumex/library/library.dart';
import 'package:drumex/ui/common.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('bars per line labels fit on one line', (tester) async {
    await tester.pumpWidget(
      AppScope(
        settings: AppSettings(),
        child: MaterialApp(
          home: Scaffold(
            appBar: AppBar(actions: const [DisplayMenuButton(layoutHint: BarLayout(even: true))]),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(DisplayMenuButton));
    await tester.pumpAndSettle();

    final one = tester.getSize(find.text('2')).height;
    for (final label in ['Auto', '2', '3', '4', '6', '8']) {
      final text = find.text(label);
      expect(tester.getSize(text).height, one, reason: '"$label" wraps');
      final segment = find.ancestor(of: text, matching: find.byType(InkWell)).first;
      final inside = tester.getRect(segment).inflate(0.5);
      expect(inside.contains(tester.getRect(text).topLeft), isTrue, reason: '"$label" overflows');
      expect(inside.contains(tester.getRect(text).bottomRight), isTrue, reason: '"$label" overflows');
    }
  });

  testWidgets('hands options appear only for hands-only parts', (tester) async {
    Future<void> open({required bool handsOnly}) async {
      await tester.pumpWidget(
        AppScope(
          settings: AppSettings(),
          child: MaterialApp(
            home: Scaffold(
              appBar: AppBar(
                actions: [DisplayMenuButton(key: UniqueKey(), handsOnly: handsOnly)],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(DisplayMenuButton));
      await tester.pumpAndSettle();
    }

    await open(handsOnly: true);
    expect(find.text('A line per hand'), findsOneWidget);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    await open(handsOnly: false);
    expect(find.text('A line per hand'), findsNothing);
  });
}
