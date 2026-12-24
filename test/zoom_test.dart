import 'package:drumex/app_settings.dart';
import 'package:drumex/ui/common.dart';
import 'package:drumex/ui/shortcuts.dart';
import 'package:drumex/ui/zoom.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('zoom steps, limits and the notation size', () {
    final s = AppSettings();
    final normal = s.notationStyle(Brightness.light).staffSpace;
    s.zoomIn();
    expect(s.zoom, 1.1);
    s.zoom = 1.3;
    s.zoomIn();
    expect(s.zoom, 1.5);
    expect(s.notationStyle(Brightness.light).staffSpace, closeTo(normal * 1.5, 1e-9));
    expect(s.notationStyle(Brightness.light, zoomed: false).staffSpace, normal);
    s.zoom = 10;
    expect(s.zoom, AppSettings.maxZoom);
    for (var i = 0; i < 20; i++) {
      s.zoomOut();
    }
    expect(s.zoom, AppSettings.minZoom);
    s.resetZoom();
    expect(s.zoom, 1);
  });

  testWidgets('the display menu zooms and stays open', (tester) async {
    final s = AppSettings();
    await tester.pumpWidget(
      AppScope(
        settings: s,
        child: MaterialApp(
          home: Scaffold(appBar: AppBar(actions: const [DisplayMenuButton()])),
        ),
      ),
    );
    await tester.tap(find.byType(DisplayMenuButton));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.zoom_in));
    await tester.pumpAndSettle();
    expect((s.zoom, find.text('110%').evaluate().length), (1.1, 1));
    await tester.tap(find.text('110%'));
    await tester.pumpAndSettle();
    expect(s.zoom, 1);
  });

  Widget zoomable(AppSettings s) => MaterialApp(
    home: ShortcutKeys(
      bindings: zoomShortcuts(s),
      autofocus: true,
      child: ZoomableNotation(
        settings: s,
        child: const SizedBox.expand(child: ColoredBox(color: Colors.white)),
      ),
    ),
  );

  testWidgets('keyboard shortcuts zoom', (tester) async {
    final s = AppSettings();
    await tester.pumpWidget(zoomable(s));
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    }

    await press(LogicalKeyboardKey.equal);
    expect(s.zoom, 1.1);
    await press(LogicalKeyboardKey.minus);
    await press(LogicalKeyboardKey.minus);
    expect(s.zoom, 0.9);
    await press(LogicalKeyboardKey.digit0);
    expect(s.zoom, 1);
  });

  testWidgets('a trackpad pinch previews, then zooms on release', (tester) async {
    final s = AppSettings();
    await tester.pumpWidget(zoomable(s));
    final g = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    await g.panZoomStart(const Offset(200, 200));
    await g.panZoomUpdate(const Offset(200, 200), scale: 1.5);
    await tester.pump();
    expect(s.zoom, 1);
    expect(find.byWidgetPredicate((w) => w is Transform), findsWidgets);
    await g.panZoomEnd();
    await tester.pump();
    expect(s.zoom, closeTo(1.5, 1e-9));
  });
}
