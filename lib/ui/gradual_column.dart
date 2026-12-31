import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// A column that builds its first children right away and the rest a few per frame, so that a long one
/// doesn't hold up a frame. Once complete it is an ordinary column, whose height is known: a lazy list
/// would keep guessing it, and its scrollbar would change size while scrolling.
class GradualColumn extends StatefulWidget {
  final List<Widget> children;

  const GradualColumn({super.key, required this.children});

  @override
  State<GradualColumn> createState() => GradualColumnState();
}

class GradualColumnState extends State<GradualColumn> {
  /// Enough to fill most screens.
  static const _atFirst = 10;
  static const _perFrame = 3;

  int _shown = _atFirst;
  bool _waiting = false;

  /// Shows more after this frame, until everything is shown.
  void _continue() {
    if (_waiting || _shown >= widget.children.length) return;
    _waiting = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _waiting = false;
      if (mounted && _shown < widget.children.length) setState(() => _shown += _perFrame);
    });
  }

  /// Starts over, for other children. Those shown before and after are kept.
  void restart() => setState(() => _shown = _atFirst);

  /// Builds what is left at once, for going to a place in it.
  void complete() {
    if (_shown < widget.children.length) setState(() => _shown = widget.children.length);
  }

  @override
  Widget build(BuildContext context) {
    _continue();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widget.children.take(_shown).toList());
  }
}
