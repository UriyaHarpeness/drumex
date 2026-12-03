import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:pdf/pdf.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4;

import '../layout/commands.dart';
import '../layout/layouter.dart';
import '../layout/result.dart';
import '../layout/style.dart';
import '../model/score.dart';
import '../render/glyph_outlines.g.dart';
import '../render/painter.dart';

/// Renders scores to images and PDFs (outside the widget tree).
abstract final class NotationExporter {
  /// Renders the whole score at [width] logical pixels to an image. The background defaults to
  /// the style's background (white when unset).
  static Future<ui.Image> image(
    Score score, {
    NotationStyle style = const NotationStyle(),
    double width = 900,
    double pixelRatio = 2,
    NotationLayoutMode mode = NotationLayoutMode.page,
    Color? background,
  }) {
    final layout = NotationLayouter(score, style).layout(width: width, mode: mode);
    return _render(
      layout,
      style,
      Rect.fromLTWH(0, 0, layout.size.width, layout.size.height),
      pixelRatio,
      background ?? style.backgroundColor ?? const Color(0xFFFFFFFF),
    );
  }

  static Future<Uint8List> png(
    Score score, {
    NotationStyle style = const NotationStyle(),
    double width = 900,
    double pixelRatio = 2,
    NotationLayoutMode mode = NotationLayoutMode.page,
    Color? background,
  }) async {
    final img = await image(
      score,
      style: style,
      width: width,
      pixelRatio: pixelRatio,
      mode: mode,
      background: background,
    );
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return data!.buffer.asUint8List();
  }

  /// Renders a multi-page vector PDF. Systems are never split across pages.
  ///
  /// Text uses the built-in Helvetica, which only covers Latin-1; pass a TrueType font as
  /// [textFont] for other characters.
  static Future<Uint8List> pdf(
    Score score, {
    NotationStyle style = const NotationStyle(padding: EdgeInsets.zero),
    PdfPageFormat format = PdfPageFormat.a4,
    double margin = 36,
    ByteData? textFont,
  }) {
    final contentWidth = format.width - margin * 2;
    final contentHeight = format.height - margin * 2;
    final layout = NotationLayouter(score, style).layout(width: contentWidth);
    final pages = <Rect>[];
    var top = 0.0;
    var bottom = layout.headerBottom;
    for (final s in layout.systems) {
      if (s.rect.bottom - top > contentHeight && bottom > top) {
        pages.add(Rect.fromLTRB(0, top, layout.size.width, bottom));
        top = s.rect.top - style.staffSpace;
      }
      bottom = s.rect.bottom + style.staffSpace;
    }
    pages.add(Rect.fromLTRB(0, top, layout.size.width, layout.size.height));

    final doc = PdfDocument();
    PdfInfo(doc, title: score.title, author: score.composer, creator: 'drum_notation');
    final fonts = _PdfFonts(doc, textFont);
    for (final region in pages) {
      final page = PdfPage(doc, pageFormat: format);
      final g = page.getGraphics();
      if (style.backgroundColor case final bg?) {
        g
          ..setFillColor(_pdfColor(bg))
          ..drawRect(0, 0, format.width, format.height)
          ..fillPath();
      }
      // Flip to the layout's y-down coordinates with the region's top-left at the margin.
      g.setTransform(
        Matrix4.identity()
          ..translateByDouble(margin - region.left, format.height - margin + region.top, 0, 1)
          ..scaleByDouble(1, -1, 1, 1),
      );
      for (final c in layout.commands) {
        if (region.overlaps(c.bounds.inflate(1))) _drawPdf(g, c, style.color, fonts);
      }
    }
    return doc.save();
  }

  static void _drawPdf(PdfGraphics g, DrawCommand c, Color color, _PdfFonts fonts) {
    final ink = _pdfColor(color);
    switch (c) {
      case GlyphCommand():
        final outline = glyphOutlines[c.glyph.codepoint];
        if (outline == null || outline.isEmpty) return;
        final scale = c.staffSpace * 4 / glyphOutlineUnitsPerEm;
        g
          ..saveContext()
          ..setTransform(
            Matrix4.identity()
              ..translateByDouble(c.x, c.y, 0, 1)
              ..scaleByDouble(scale, -scale, 1, 1),
          )
          ..setFillColor(ink)
          ..drawShape(outline)
          ..fillPath()
          ..restoreContext();
      case LineCommand():
        g
          ..setStrokeColor(ink)
          ..setLineWidth(c.width)
          ..setLineCap(switch (c.cap) {
            StrokeCap.round => PdfLineCap.round,
            StrokeCap.square => PdfLineCap.square,
            StrokeCap.butt => PdfLineCap.butt,
          })
          ..moveTo(c.a.dx, c.a.dy)
          ..lineTo(c.b.dx, c.b.dy)
          ..strokePath();
      case PolygonCommand():
        g.moveTo(c.points.first.dx, c.points.first.dy);
        for (final p in c.points.skip(1)) {
          g.lineTo(p.dx, p.dy);
        }
        g
          ..closePath()
          ..setFillColor(ink)
          ..fillPath();
      case PathCommand():
        g.moveTo(c.start.dx, c.start.dy);
        for (final (c1, c2, end) in c.curves) {
          g.curveTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
        }
        g.closePath();
        if (c.stroke) {
          g
            ..setStrokeColor(ink)
            ..setLineWidth(c.strokeWidth)
            ..strokePath();
        } else {
          g
            ..setFillColor(ink)
            ..fillPath();
        }
      case TextCommand():
        final font = fonts.of(c.style);
        final size = c.style.fontSize ?? 14;
        final text = String.fromCharCodes(c.text.runes.map((r) => font.isRuneSupported(r) ? r : 0x3F));
        final width = font.stringMetrics(text).advanceWidth * size;
        final left = switch (c.align) {
          TextAlign.center => c.x - width / 2,
          TextAlign.right || TextAlign.end => c.x - width,
          _ => c.x,
        };
        final contentHeight = (font.ascent - font.descent) * size;
        final baseline = c.y + (c.size.height - contentHeight) / 2 + font.ascent * size;
        g
          ..saveContext()
          ..setTransform(
            Matrix4.identity()
              ..translateByDouble(left, baseline, 0, 1)
              ..scaleByDouble(1, -1, 1, 1),
          )
          ..setFillColor(_pdfColor(c.style.color ?? color))
          ..drawString(font, size, text, 0, 0)
          ..restoreContext();
    }
  }

  static PdfColor _pdfColor(Color c) => PdfColor(c.r, c.g, c.b, c.a);

  static Future<ui.Image> _render(
    NotationLayout layout,
    NotationStyle style,
    Rect region,
    double pixelRatio,
    Color background,
  ) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(pixelRatio);
    canvas.drawRect(Rect.fromLTWH(0, 0, region.width, region.height), Paint()..color = background);
    canvas.translate(-region.left, -region.top);
    canvas.clipRect(region);
    final painter = CommandPainter();
    painter.paint(canvas, layout.commands, style.color, clip: region);
    final picture = recorder.endRecording();
    final image = await picture.toImage((region.width * pixelRatio).ceil(), (region.height * pixelRatio).ceil());
    picture.dispose();
    painter.dispose();
    return image;
  }
}

class _PdfFonts {
  final PdfDocument doc;
  final ByteData? ttf;
  final Map<(bool, bool), PdfFont> _cache = {};

  _PdfFonts(this.doc, this.ttf);

  PdfFont of(TextStyle style) {
    final bold = (style.fontWeight ?? FontWeight.normal).value >= 600;
    final italic = style.fontStyle == FontStyle.italic;
    if (ttf case final data?) return _cache.putIfAbsent((false, false), () => PdfTtfFont(doc, data));
    return _cache.putIfAbsent(
      (bold, italic),
      () => switch ((bold, italic)) {
        (false, false) => PdfFont.helvetica(doc),
        (true, false) => PdfFont.helveticaBold(doc),
        (false, true) => PdfFont.helveticaOblique(doc),
        (true, true) => PdfFont.helveticaBoldOblique(doc),
      },
    );
  }
}
