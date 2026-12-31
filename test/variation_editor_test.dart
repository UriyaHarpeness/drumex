import 'package:drumex/ui/variation_editor.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the scroll length stays fixed while scrolling the reference', (tester) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VariationEditor(initial: '', check: (_) => (problem: null, hints: const [])),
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

  testWidgets('suggests what comes next, and warns about lines that change nothing', (tester) async {
    EditedVariation? applied;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => applied = await showModalBottomSheet<EditedVariation>(
                context: context,
                isScrollControlled: true,
                builder: (_) => VariationEditor(
                  initial: '',
                  playing: const {'hihat'},
                  check: (text) => (
                    problem: null,
                    hints: [
                      if (text.contains('ride'))
                        (line: 1, message: 'changes nothing: there is no ride here', column: null, length: null),
                    ],
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'accent'));
    await tester.pumpAndSettle();
    String text() => tester.widget<TextField>(find.byType(TextField)).controller!.text;
    expect(text(), 'accent ');
    expect(find.widgetWithText(ActionChip, 'hh'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'accent rid');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(text(), 'accent ride ');
    expect(find.text('Line 1: changes nothing: there is no ride here'), findsOneWidget);
    // A warning doesn't stop it from being used.
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(applied, (text: 'accent ride ', name: null));
  });

  testWidgets('offers a simpler wording, only when the notes stay the same', (tester) async {
    var same = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VariationEditor(
            initial: 'swing\nadd hh on 1 of every 2/16\nadd hf on 2 of every 2/16',
            check: (_) => (problem: null, hints: const []),
            isSame: (_, _) => same,
          ),
        ),
      ),
    );
    expect(find.text('Lines 2–3 in one, with the same notes:'), findsOneWidget);
    await tester.tap(find.text('Use it'));
    await tester.pumpAndSettle();
    final text = tester.widget<TextField>(find.byType(TextField)).controller!;
    expect(text.text, 'swing\nadd hh, hf in turn on every 1/16');
    expect(find.text('Use it'), findsNothing);
    same = false;
    text.text = 'add hh on 1 of every 2/16\nadd hf on 2 of every 2/16';
    await tester.pumpAndSettle();
    expect(find.text('Use it'), findsNothing);
  });

  testWidgets('the reference fits on a narrow screen and tapping an example inserts it', (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VariationEditor(initial: '', check: (_) => (problem: null, hints: const [])),
        ),
      ),
    );
    await tester.tap(find.text('All changes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ActionChip).first);
    await tester.pumpAndSettle();
    final text = tester.widget<TextField>(find.byType(TextField)).controller!.text;
    expect(text.trim(), isNotEmpty);
  });
}
