import 'package:flutter/widgets.dart';

import '../layout/layouter.dart';
import '../model/fraction.dart';
import '../model/instrument.dart';
import '../render/painter.dart';

/// One instrument's notehead on a short piece of staff: where and how it is written.
class InstrumentPreview extends StatelessWidget {
  final InstrumentDef instrument;

  /// 5, or 2 for the two-line staff (see [Score.staffLines]).
  final int staffLines;

  /// The distance between two lines of a five-line staff, in logical pixels.
  final double staffSpace;

  final Color color;

  const InstrumentPreview({
    super.key,
    required this.instrument,
    this.staffLines = 5,
    this.staffSpace = 6,
    this.color = const Color(0xFF000000),
  });

  /// Staff positions shown, top and bottom: two ledger lines either way.
  static const _top = 9;
  static const _bottom = -7;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${instrument.name}, staff position ${instrument.staffPosition}',
    child: CustomPaint(
      size: Size(staffSpace * 4, (_top - _bottom) * staffSpace / 2),
      painter: _PreviewPainter(instrument, staffLines, staffSpace, color),
    ),
  );
}

class _PreviewPainter extends CustomPainter {
  final InstrumentDef instrument;
  final int staffLines;
  final double sp;
  final Color color;

  _PreviewPainter(this.instrument, this.staffLines, this.sp, this.color);

  double _y(int position) => (InstrumentPreview._top - position) * sp / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..strokeWidth = sp * 0.13;
    final lines = staffLines == 2 ? const [3, -3] : const [4, 2, 0, -2, -4];
    for (final p in lines) {
      canvas.drawLine(Offset(0, _y(p)), Offset(size.width, _y(p)), line);
    }
    final pos = instrument.staffPosition;
    final cx = size.width / 2;
    if (staffLines == 5) {
      final ledger = Paint()
        ..color = color
        ..strokeWidth = sp * 0.16;
      for (var p = 6; p <= pos; p += 2) {
        canvas.drawLine(Offset(cx - sp * 0.9, _y(p)), Offset(cx + sp * 0.9, _y(p)), ledger);
      }
      for (var p = -6; p >= pos; p -= 2) {
        canvas.drawLine(Offset(cx - sp * 0.9, _y(p)), Offset(cx + sp * 0.9, _y(p)), ledger);
      }
    }
    final glyph = NotationLayouter.headGlyph(instrument.notehead, Fraction(1, 4));
    final tp = TextPainter(
      text: TextSpan(
        text: glyph.char,
        style: TextStyle(fontFamily: bravuraFamily, package: bravuraPackage, fontSize: sp * 4, color: color, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final baseline = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    tp.paint(canvas, Offset(cx - (glyph.left + glyph.width / 2) * sp, _y(pos) - baseline));
    tp.dispose();
  }

  @override
  bool shouldRepaint(_PreviewPainter old) =>
      old.instrument != instrument || old.staffLines != staffLines || old.sp != sp || old.color != color;
}
