import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../describe.dart';
import '../engine/normalize.dart';
import '../layout/layouter.dart';
import '../layout/result.dart';
import '../layout/style.dart';
import '../layout/text.dart';
import '../model/score.dart';
import '../render/painter.dart';
import 'controller.dart';

/// Displays a [Score] with optional playback cursor, tap callbacks and pinch zoom.
class DrumNotationView extends StatefulWidget {
  final Score score;
  final NotationStyle style;
  final NotationLayoutMode mode;
  final NotationController? controller;

  /// Called with the tapped bar and (if close enough) the tapped column and its events.
  final ValueChanged<NotationHit>? onTap;

  final bool enableZoom;
  final double minScale;
  final double maxScale;

  /// Initial zoom; the view keeps its own zoom state after pinching.
  final double initialScale;
  final ValueChanged<double>? onScaleChanged;

  /// Wrap in a scroll view along the layout's main axis. Disable to embed in your own.
  final bool scrollable;

  const DrumNotationView({
    super.key,
    required this.score,
    this.style = const NotationStyle(),
    this.mode = NotationLayoutMode.page,
    this.controller,
    this.onTap,
    this.enableZoom = true,
    this.minScale = 0.5,
    this.maxScale = 3,
    this.initialScale = 1,
    this.onScaleChanged,
    this.scrollable = true,
  });

  @override
  State<DrumNotationView> createState() => _DrumNotationViewState();
}

class _DrumNotationViewState extends State<DrumNotationView> {
  final CommandPainter _painter = CommandPainter();
  final TextMeasurer _text = TextMeasurer();
  final ScrollController _scroll = ScrollController();
  final Map<int, Offset> _pointers = {};
  late double _scale = widget.initialScale;
  double? _pinchStartDistance;
  double _pinchStartScale = 1;
  double _panZoomStartScale = 1;

  NotationLayout? _layout;
  Object? _layoutKey;
  Object? _error;

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_onControllerChanged);
    widget.controller?.attach(widget.score);
  }

  @override
  void didUpdateWidget(DrumNotationView old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?.removeListener(_onControllerChanged);
      widget.controller?.addListener(_onControllerChanged);
    }
    if (old.score != widget.score || old.controller != widget.controller) widget.controller?.attach(widget.score);
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onControllerChanged);
    _scroll.dispose();
    _painter.dispose();
    _text.dispose();
    super.dispose();
  }

  NotationStyle get _effectiveStyle => widget.style.copyWith(staffSpace: widget.style.staffSpace * _scale);

  NotationLayout? _layoutFor(double width) {
    final key = (widget.score, widget.style, widget.mode, _scale, width);
    if (key != _layoutKey) {
      _layoutKey = key;
      try {
        _layout = NotationLayouter(
          widget.score,
          _effectiveStyle,
          textMeasurer: _text,
        ).layout(width: width, mode: widget.mode);
        _error = null;
      } on NotationException catch (e) {
        _layout = null;
        _error = e;
      }
    }
    widget.controller?.layout = _layout;
    return _layout;
  }

  void _onControllerChanged() {
    final c = widget.controller;
    final layout = _layout;
    if (c == null || layout == null || !c.followCursor || !_scroll.hasClients) return;
    final pos = c.position;
    if (pos == null) return;
    final loc = layout.locate(pos);
    if (loc == null) return;
    final viewport = _scroll.position.viewportDimension;
    final offset = _scroll.offset;
    double? target;
    if (widget.mode == NotationLayoutMode.page) {
      final rect = layout.systems[loc.system].rect;
      if (rect.top < offset || rect.bottom > offset + viewport) target = rect.top - 8;
    } else {
      final margin = viewport * 0.15;
      if (loc.x < offset + margin || loc.x > offset + viewport - margin) target = loc.x - viewport * 0.3;
    }
    if (target != null) {
      final clamped = target.clamp(0.0, _scroll.position.maxScrollExtent);
      _scroll.animateTo(clamped, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  void _setScale(double s) {
    final clamped = s.clamp(widget.minScale, widget.maxScale).toDouble();
    if (clamped == _scale) return;
    setState(() => _scale = clamped);
    widget.onScaleChanged?.call(clamped);
  }

  void _onPointerDown(PointerDownEvent e) {
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 2) {
      final p = _pointers.values.toList();
      _pinchStartDistance = (p[0] - p[1]).distance;
      _pinchStartScale = _scale;
      setState(() {});
    }
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.localPosition;
    final start = _pinchStartDistance;
    if (_pointers.length == 2 && start != null && start > 0) {
      final p = _pointers.values.toList();
      _setScale(_pinchStartScale * (p[0] - p[1]).distance / start);
    }
  }

  void _onPointerUp(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.length < 2 && _pinchStartDistance != null) {
      setState(() => _pinchStartDistance = null);
    }
  }

  void _onPointerSignal(PointerSignalEvent e) {
    if (e is PointerScaleEvent) {
      _setScale(_scale * e.scale);
    } else if (e is PointerScrollEvent && HardwareKeyboard.instance.isControlPressed) {
      _setScale(_scale * (e.scrollDelta.dy > 0 ? 0.9 : 1.1));
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth ? constraints.maxWidth : 800.0;
        final layout = _layoutFor(width);
        if (layout == null) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text('$_error', style: const TextStyle(color: Color(0xFFD32F2F))),
          );
        }
        Widget content = SizedBox.fromSize(
          size: layout.size,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: widget.onTap == null
                ? null
                : (d) {
                    final hit = layout.hitTest(d.localPosition);
                    if (hit != null) widget.onTap!(hit);
                  },
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _ScorePainter(
                        layout,
                        _painter,
                        _effectiveStyle,
                        widget.score,
                        widget.onTap,
                        Directionality.maybeOf(context) ?? TextDirection.ltr,
                      ),
                    ),
                  ),
                ),
                if (widget.controller != null)
                  Positioned.fill(
                    child: CustomPaint(painter: _CursorPainter(layout, _painter, _effectiveStyle, widget.controller!)),
                  ),
              ],
            ),
          ),
        );
        if (widget.scrollable) {
          final pinching = _pointers.length >= 2;
          content = SingleChildScrollView(
            controller: _scroll,
            scrollDirection: widget.mode == NotationLayoutMode.page ? Axis.vertical : Axis.horizontal,
            physics: pinching ? const NeverScrollableScrollPhysics() : null,
            child: content,
          );
        }
        if (!widget.enableZoom) return content;
        return Listener(
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerUp,
          onPointerCancel: _onPointerUp,
          onPointerSignal: _onPointerSignal,
          onPointerPanZoomStart: (_) => _panZoomStartScale = _scale,
          onPointerPanZoomUpdate: (e) {
            if (e.scale != 1) _setScale(_panZoomStartScale * e.scale);
          },
          child: content,
        );
      },
    );
  }
}

class _ScorePainter extends CustomPainter {
  final NotationLayout layout;
  final CommandPainter painter;
  final NotationStyle style;

  final Score score;
  final ValueChanged<NotationHit>? onTap;
  final TextDirection textDirection;

  _ScorePainter(this.layout, this.painter, this.style, this.score, this.onTap, this.textDirection);

  @override
  void paint(Canvas canvas, Size size) {
    if (style.backgroundColor != null) {
      canvas.drawRect(Offset.zero & size, Paint()..color = style.backgroundColor!);
    }
    painter.paint(canvas, layout.commands, style.color);
  }

  @override
  bool shouldRepaint(_ScorePainter old) =>
      old.layout != layout || old.style.color != style.color || old.style.backgroundColor != style.backgroundColor;

  /// One screen reader node for the header and one per bar (tapping a bar seeks to it).
  @override
  SemanticsBuilderCallback get semanticsBuilder =>
      (size) => [
        CustomPainterSemantics(
          key: const ValueKey('header'),
          rect: Rect.fromLTWH(0, 0, size.width, layout.headerBottom),
          properties: SemanticsProperties(label: describeScore(score), header: true, textDirection: textDirection),
        ),
        for (final system in layout.systems)
          for (final m in system.measures)
            CustomPainterSemantics(
              key: ValueKey('bar ${m.index}'),
              rect: Rect.fromLTRB(m.x0, system.rect.top, m.x1, system.rect.bottom),
              properties: SemanticsProperties(
                label: describeMeasure(m, score, labels: style.countLabels),
                textDirection: textDirection,
                onTap: onTap == null
                    ? null
                    : () => onTap!(NotationHit(m.index, m.columns.isEmpty ? null : m.columns.first, m)),
              ),
            ),
      ];

  @override
  bool shouldRebuildSemantics(_ScorePainter old) => old.layout != layout || old.score != score;
}

class _CursorPainter extends CustomPainter {
  final NotationLayout layout;
  final CommandPainter painter;
  final NotationStyle style;
  final NotationController controller;

  _CursorPainter(this.layout, this.painter, this.style, this.controller) : super(repaint: controller);

  @override
  void paint(Canvas canvas, Size size) {
    final pos = controller.position;
    if (pos == null) return;
    final sp = layout.staffSpace;
    final headCenter = sp * 0.59;
    final color = style.cursorColor;

    void line(int system, double x) {
      final s = layout.systems[system];
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(x - sp * 0.2, s.staffTop - 2 * sp, x + sp * 0.2, s.staffBottom + 2 * sp),
          Radius.circular(sp * 0.2),
        ),
        Paint()..color = color,
      );
    }

    void box(int system, double left, double right) {
      final s = layout.systems[system];
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(left, s.staffTop - 1.5 * sp, right, s.staffBottom + 1.5 * sp),
          Radius.circular(sp * 0.6),
        ),
        Paint()..color = color.withValues(alpha: color.a * 0.6),
      );
    }

    ColumnBox? active;
    switch (style.cursorMode) {
      case CursorMode.smooth:
        final loc = layout.locate(pos);
        if (loc != null) line(loc.system, loc.x + headCenter);
        active = layout.activeColumn(pos);
      case CursorMode.stepped:
        active = layout.onsetAt(pos);
        if (active != null) line(active.system, _steppedX(active, pos) + headCenter);
      case CursorMode.column:
        active = layout.onsetAt(pos);
        if (active != null) {
          final span = layout.columnSpan(active);
          box(span.system, span.left, span.right);
        }
      case CursorMode.beat:
        final span = layout.beatSpan(pos);
        if (span != null) box(span.system, span.left, span.right);
        active = layout.onsetAt(pos);
      case CursorMode.none:
        active = layout.onsetAt(pos);
    }
    if (style.highlightPlayedNotes && active != null) {
      painter.paint(canvas, layout.commands, style.highlightColor, onlyKeys: {active.id});
    }
  }

  /// x of the stepped cursor: rests on the active onset, and glides toward the next one so it
  /// arrives exactly when that note is played. The glide takes at most half the gap.
  double _steppedX(ColumnBox active, double pos) {
    final next = layout.nextOnset(active);
    if (style.cursorGlide <= Duration.zero || next == null || next.system != active.system) return active.x;
    final timeline = layout.timeline;
    final now = timeline.secondsAt(pos);
    final arrive = timeline.secondsAt(next.time.toDouble());
    final gap = arrive - timeline.secondsAt(active.time.toDouble());
    final glide = math.min(style.cursorGlide.inMicroseconds / 1e6, gap / 2);
    final remaining = arrive - now;
    if (remaining >= glide) return active.x;
    final t = Curves.easeInOut.transform((1 - remaining / glide).clamp(0.0, 1.0));
    return active.x + (next.x - active.x) * t;
  }

  @override
  bool shouldRepaint(_CursorPainter old) => old.layout != layout || old.controller != controller || old.style != style;
}
