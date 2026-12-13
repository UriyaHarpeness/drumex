import 'dart:io';

import 'package:drum_notation/drum_notation.dart' show InstrumentPreview;
import 'package:drumex/library/library.dart';
import 'package:drumex/library/library_source.dart';
import 'package:drumex/main.dart';
import 'package:drumex/ui/exercise_page.dart';
import 'package:drumex/ui/help_page.dart';
import 'package:drumex/ui/shortcuts.dart';
import 'package:drumex/ui/transport_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final _lib = Library.parse({
  for (final f in Directory('assets/library').listSync().whereType<File>())
    if (f.path.endsWith('.yaml')) f.uri.pathSegments.last: f.readAsStringSync(),
});

/// The list of the help tab on screen.
final _helpList = find.descendant(of: find.byType(HelpColumn).hitTestable(), matching: find.byType(Scrollable)).first;

Future<void> _pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1000, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(DrumexApp(source: LibrarySource.fixed(_lib)));
  await tester.pumpAndSettle();
}

Future<void> _openPage(WidgetTester tester) async {
  await tester.scrollUntilVisible(find.text('Groove pages'), 200, scrollable: find.byType(Scrollable).first);
  await tester.tap(find.text('Groove pages'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Bass drum on 8ths'));
  await tester.pumpAndSettle();
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key, {bool shift = false}) async {
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.pumpAndSettle();
}

Finder _status(String text) => find.descendant(of: find.byType(TransportBar), matching: find.textContaining(text));

String? _selectedItem(WidgetTester tester) {
  for (final chip in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip))) {
    if (chip.selected) return (chip.label as Text).data;
  }
  return null;
}

void main() {
  testWidgets('the picker arrows step between All and the numbered exercises', (tester) async {
    await _pumpApp(tester);
    await _openPage(tester);
    IconButton arrow(String tooltip) =>
        tester.widget<IconButton>(find.ancestor(of: find.byTooltip(tooltip), matching: find.byType(IconButton)));

    expect(_selectedItem(tester), 'All');
    expect(arrow('Previous ([)').onPressed, isNull);
    await tester.tap(find.byTooltip('Next (])'));
    await tester.pumpAndSettle();
    expect(_selectedItem(tester), '1');
    await tester.tap(find.byTooltip('Previous ([)'));
    await tester.pumpAndSettle();
    expect(_selectedItem(tester), 'All');
  });

  testWidgets('exercise page shortcuts', (tester) async {
    await _pumpApp(tester);
    await _openPage(tester);

    await _key(tester, LogicalKeyboardKey.bracketRight);
    expect(_selectedItem(tester), '1');
    await _key(tester, LogicalKeyboardKey.digit3);
    expect(_selectedItem(tester), '3');
    await _key(tester, LogicalKeyboardKey.bracketLeft);
    expect(_selectedItem(tester), '2');
    await _key(tester, LogicalKeyboardKey.digit0);
    expect(_selectedItem(tester), 'All');

    expect(_status('80 bpm'), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.arrowUp);
    expect(_status('85 bpm'), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.arrowDown, shift: true);
    expect(_status('84 bpm'), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.keyR);
    expect(_status('80 bpm'), findsOneWidget);

    expect(find.byTooltip('Loop on (L)'), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.keyL);
    expect(find.byTooltip('Loop off (L)'), findsOneWidget);

    await _key(tester, LogicalKeyboardKey.arrowRight);
    await _key(tester, LogicalKeyboardKey.arrowRight);
    expect(_status('Bar 2'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byIcon(Icons.pause), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byType(ExercisePage), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.escape);
    expect(find.byType(ExercisePage), findsNothing);
  });

  testWidgets('? opens the shortcuts and F1 the guide, from anywhere', (tester) async {
    await _pumpApp(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.pumpAndSettle();
    expect(find.byType(HelpPage), findsOneWidget);
    for (final group in Shortcut.groups) {
      await tester.scrollUntilVisible(find.text(group.title), 100, scrollable: _helpList);
    }
    await _key(tester, LogicalKeyboardKey.f1);
    expect(find.text('Find something to practice'), findsOneWidget);
    await tester.tap(find.text('Writing changes'));
    await tester.pumpAndSettle();
    expect(find.text('Hi-Hat'), findsOneWidget);
    expect(find.byType(InstrumentPreview), findsWidgets);
    await tester.scrollUntilVisible(find.text('Kinds of notes'), 300, scrollable: _helpList);
    expect(find.text('plain sn'), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.escape);
    expect(find.byType(HelpPage), findsNothing);

    await _openPage(tester);
    await _key(tester, LogicalKeyboardKey.f1);
    expect(find.text('Find something to practice'), findsOneWidget);
  });

  testWidgets('/ opens the search, and typing there is not taken by shortcuts', (tester) async {
    await _pumpApp(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.testTextInput.hasAnyClients, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
    await tester.pumpAndSettle();
    expect(find.byType(HelpPage), findsNothing);
    await _key(tester, LogicalKeyboardKey.escape);
    expect(find.byType(TextField), findsNothing);
  });
}
