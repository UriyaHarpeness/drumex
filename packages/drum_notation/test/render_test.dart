import 'dart:io';

import 'package:drum_notation/drum_notation.dart';
import 'package:drum_notation/samples.dart';

import 'dart:ui';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_fonts.dart';

/// Renders every sample to build/renders/*.png for visual inspection, and checks the
/// layout invariants that don't need eyes.
void main() {
  setUpAll(loadTestFonts);

  testWidgets('render samples', (tester) async {
    final dir = Directory('build/renders')..createSync(recursive: true);
    await tester.runAsync(() async {
      for (final entry in sampleScores.entries) {
        final score = entry.value();
        final name = entry.key.toLowerCase().replaceAll(' ', '_');
        final png = await NotationExporter.png(score, style: testStyle, width: 900, pixelRatio: 2);
        File('${dir.path}/$name.png').writeAsBytesSync(png);
      }
      final narrow = await NotationExporter.png(polyrhythms(), style: testStyle, width: 420, pixelRatio: 2);
      File('${dir.path}/polyrhythms_narrow.png').writeAsBytesSync(narrow);
      final dark = await NotationExporter.png(
        techniques(),
        style: testStyle.withColors(NotationColors.dark),
        width: 900,
        pixelRatio: 2,
      );
      File('${dir.path}/techniques_dark.png').writeAsBytesSync(dark);
      final pdf = await NotationExporter.pdf(techniques(), style: testStyle.copyWith(padding: EdgeInsets.zero));
      File('${dir.path}/techniques.pdf').writeAsBytesSync(pdf);
    });
  });

  test('layout invariants', () {
    for (final entry in sampleScores.entries) {
      final layout = NotationLayouter(entry.value(), testStyle).layout(width: 600);
      expect(layout.systems, isNotEmpty, reason: entry.key);
      for (final s in layout.systems) {
        expect(s.rect.right, lessThanOrEqualTo(600.0 + 1e-6), reason: entry.key);
        for (final m in s.measures) {
          for (var i = 0; i + 1 < m.columns.length; i++) {
            expect(m.columns[i + 1].x, greaterThan(m.columns[i].x), reason: entry.key);
          }
        }
      }
      // Systems don't overlap.
      for (var i = 0; i + 1 < layout.systems.length; i++) {
        expect(layout.systems[i + 1].rect.top, greaterThanOrEqualTo(layout.systems[i].rect.bottom));
      }
      // The cursor can be located anywhere in the score.
      for (var p = 0.0; p < layout.timeline.length; p += 0.03) {
        expect(layout.locate(p), isNotNull, reason: '${entry.key} @ $p');
      }
      // It is on each note when it's played, never moves back, and doesn't jump at barlines.
      for (final c in layout.columns) {
        final at = layout.locate(c.time.toDouble())!;
        if (at.system == c.system) expect(at.x, closeTo(c.x, 1e-6), reason: '${entry.key} @ ${c.time}');
      }
      ({int system, double x})? previous;
      for (var p = 0.0; p < layout.timeline.length; p += 1 / 256) {
        final at = layout.locate(p)!;
        if (previous != null && previous.system == at.system) {
          expect(at.x, greaterThanOrEqualTo(previous.x - 1e-6), reason: '${entry.key} @ $p');
          expect(at.x - previous.x, lessThan(layout.staffSpace), reason: '${entry.key} jumps @ $p');
        }
        previous = at;
      }
    }
  });

  testWidgets('cursor mode snapshots', (tester) async {
    tester.view.physicalSize = const Size(820, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final mode in CursorMode.values) {
      final controller = NotationController();
      final key = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(
            key: key,
            child: ColoredBox(
              color: const Color(0xFFFFFFFF),
              child: DrumNotationView(
                score: funkGroove(),
                style: testStyle.copyWith(showLegend: false, cursorMode: mode),
                controller: controller,
              ),
            ),
          ),
        ),
      );
      controller.position = 0.25 + 1 / 32;
      await tester.pump();
      await tester.runAsync(() async {
        final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ImageByteFormat.png);
        File('build/renders/cursor_${mode.name}.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
    }
  });

  test('onsets, spans and stepped cursor queries', () {
    final layout = NotationLayouter(rockBeat(), testStyle).layout(width: 800);
    final first = layout.columns.first;
    final second = layout.columns[1];
    expect(layout.onsetAt(0)?.id, first.id);
    expect(layout.onsetAt(1 / 16)?.id, first.id, reason: 'holds until the next onset');
    expect(layout.onsetAt(1 / 8)?.id, second.id);
    expect(layout.previousOnset(second)?.id, first.id);
    expect(layout.previousOnset(first), isNull);
    final span = layout.columnSpan(second);
    expect(span.left, lessThanOrEqualTo(second.x));
    expect(span.right, greaterThan(second.x));
    final beat = layout.beatSpan(1 / 8)!;
    expect(beat.left, lessThanOrEqualTo(first.x));
    expect(beat.right, greaterThan(second.x));
    expect(layout.beatSpan(1 / 4)!.left, greaterThan(second.x));
  });

  test('friendly hit descriptions', () {
    final score = rockBeat();
    final layout = NotationLayouter(score, testStyle).layout(width: 800);
    final m = layout.measureBox(0);
    final snareCol = m.columns.firstWhere((c) => c.localTime == Fraction(1, 4));
    final d = describeHit(NotationHit(0, snareCol, m), score);
    expect(d.title, 'Bar 1 · Beat 2');
    expect(d.voices.map((v) => v.label), ['Hands']);
    expect(d.voices.single.notes.join(), contains('Snare'));
    expect(d.voices.single.details, contains('eighth note'));
    final offbeat = describeHit(NotationHit(0, m.columns[1], m), score);
    expect(offbeat.title, 'Bar 1 · Beat 1 · "&"');

    final tech = techniques();
    final tl = NotationLayouter(tech, testStyle).layout(width: 800);
    final tm = tl.measureBox(0);
    final flam = describeHit(NotationHit(0, tm.columns.first, tm), tech).voices.single;
    expect(flam.details, containsAll(['quarter note', 'flam, grace l', 'right hand', '"flam"']));
    final ghost = describeHit(NotationHit(0, tm.columns.last, tm), tech).voices.single;
    expect(ghost.notes.single, endsWith('(ghost)'));
    expect(noteValueName(Fraction(3, 16), 1), 'dotted 3/16 note');
    expect(noteValueName(Fraction(1, 8), 1), 'dotted eighth note');
  });

  testWidgets('view hit testing and cursor', (tester) async {
    final controller = NotationController();
    NotationHit? hit;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DrumNotationView(score: rockBeat(), style: testStyle, controller: controller, onTap: (h) => hit = h),
      ),
    );
    final view = tester.getTopLeft(find.byType(DrumNotationView));
    final layout = NotationLayouter(rockBeat(), testStyle).layout(width: 800);
    final col = layout.columns[3];
    final system = layout.systems.first;
    await tester.tapAt(view + Offset(col.x + 5, system.staffTop + 10));
    expect(hit?.measureIndex, 0);
    expect(hit?.column?.localTime, col.localTime);
    controller.setSeconds(0.1);
    await tester.pump();
    expect(controller.position, greaterThan(0));
  });
}
