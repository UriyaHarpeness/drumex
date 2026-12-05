import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_settings.dart';

/// Cmd (on Apple platforms) or Ctrl with +, − and 0 zoom the notation in, out and back to 100%.
Map<ShortcutActivator, VoidCallback> zoomShortcuts(AppSettings settings) {
  final apple = switch (defaultTargetPlatform) {
    TargetPlatform.macOS || TargetPlatform.iOS => true,
    _ => false,
  };
  SingleActivator key(LogicalKeyboardKey k, {bool shift = false}) =>
      SingleActivator(k, meta: apple, control: !apple, shift: shift);
  return {
    key(LogicalKeyboardKey.equal): settings.zoomIn,
    key(LogicalKeyboardKey.equal, shift: true): settings.zoomIn,
    key(LogicalKeyboardKey.add): settings.zoomIn,
    key(LogicalKeyboardKey.numpadAdd): settings.zoomIn,
    key(LogicalKeyboardKey.minus): settings.zoomOut,
    key(LogicalKeyboardKey.numpadSubtract): settings.zoomOut,
    key(LogicalKeyboardKey.digit0): settings.resetZoom,
    key(LogicalKeyboardKey.numpad0): settings.resetZoom,
  };
}

/// Pinch (trackpad or two fingers) and Cmd/Ctrl + scroll wheel zoom [child]. While pinching the
/// notation is scaled as a picture; letting go lays it out again at the new size.
class ZoomableNotation extends StatefulWidget {
  final AppSettings settings;
  final Widget child;

  const ZoomableNotation({super.key, required this.settings, required this.child});

  @override
  State<ZoomableNotation> createState() => _ZoomableNotationState();
}

class _ZoomableNotationState extends State<ZoomableNotation> {
  double _live = 1;
  Offset _focal = Offset.zero;
  final Map<int, Offset> _touches = {};
  double? _startDistance;

  bool get _pinching => _live != 1 || _startDistance != null;

  void _preview(double scale, Offset focal) {
    final z = widget.settings.zoom;
    final clamped = (z * scale).clamp(AppSettings.minZoom, AppSettings.maxZoom) / z;
    setState(() {
      _live = clamped;
      _focal = focal;
    });
  }

  void _commit() {
    if (_live != 1) widget.settings.zoom = widget.settings.zoom * _live;
    setState(() => _live = 1);
  }

  double _distance() {
    final [a, b, ...] = _touches.values.toList();
    return (a - b).distance;
  }

  Offset _midpoint() {
    final [a, b, ...] = _touches.values.toList();
    return (a + b) / 2;
  }

  void _onSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    final keys = HardwareKeyboard.instance;
    if (!keys.isMetaPressed && !keys.isControlPressed) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (e) {
      final dy = (e as PointerScrollEvent).scrollDelta.dy;
      if (dy < 0) widget.settings.zoomIn();
      if (dy > 0) widget.settings.zoomOut();
    });
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: _onSignal,
    onPointerPanZoomUpdate: (e) {
      // Two-finger scrolling on a trackpad comes through here too, with no scale.
      if ((e.scale - 1).abs() > 0.01 || _live != 1) _preview(e.scale, e.localPosition);
    },
    onPointerPanZoomEnd: (_) => _commit(),
    onPointerDown: (e) {
      if (e.kind != PointerDeviceKind.touch) return;
      _touches[e.pointer] = e.localPosition;
      if (_touches.length == 2) _startDistance = _distance();
    },
    onPointerMove: (e) {
      if (!_touches.containsKey(e.pointer)) return;
      _touches[e.pointer] = e.localPosition;
      final start = _startDistance;
      if (start != null && _touches.length >= 2 && start > 0) _preview(_distance() / start, _midpoint());
    },
    onPointerUp: (e) => _lift(e.pointer),
    onPointerCancel: (e) => _lift(e.pointer),
    child: ClipRect(
      child: Transform.scale(
        scale: _live,
        alignment: Alignment.topLeft,
        origin: _focal,
        child: IgnorePointer(ignoring: _pinching, child: widget.child),
      ),
    ),
  );

  void _lift(int pointer) {
    if (_touches.remove(pointer) == null) return;
    if (_startDistance != null && _touches.length < 2) {
      _startDistance = null;
      _commit();
    }
  }
}
