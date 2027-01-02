import 'package:material_ui/material_ui.dart';

import '../library/library_source.dart';
import '../library/variation.dart';
import 'figures.dart';
import 'variation_highlight.dart';

/// The names of the library in use, for coloring changes.
Lingo? lingoOf(BuildContext context) => LibraryScope.of(context)?.library?.lingo;

/// Shows what the names used in [changes] stand for; nothing when there are none.
class LingoButton extends StatelessWidget {
  final Iterable<String> changes;

  const LingoButton(this.changes, {super.key});

  @override
  Widget build(BuildContext context) {
    final lingo = lingoOf(context);
    if (lingo == null || lingo.isEmpty) return const SizedBox.shrink();
    final uses = {for (final text in changes) ...lingo.usesIn(text)};
    if (uses.isEmpty) return const SizedBox.shrink();
    return IconButton(
      tooltip: 'What the names stand for',
      visualDensity: VisualDensity.compact,
      icon: const Icon(Icons.info_outline, size: 18),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('What the names stand for'),
          content: SizedBox(width: 440, child: SingleChildScrollView(child: _Uses(uses, lingo))),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
        ),
      ),
    );
  }
}

class _Uses extends StatelessWidget {
  final Iterable<({String use, Term term, String? instrument})> uses;
  final Lingo lingo;

  const _Uses(this.uses, this.lingo);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const mono = TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.5);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (:use, :term, :instrument) in uses) ...[
          Text.rich(highlightVariation(use, scheme, lingo: lingo), style: mono),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text.rich(highlightVariation(term.on(instrument), scheme), style: mono),
          ),
          NameFigure(term, instrument),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}
