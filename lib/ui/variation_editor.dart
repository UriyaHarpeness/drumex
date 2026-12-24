import 'package:material_ui/material_ui.dart';

import '../library/instruments.dart';
import '../library/variation.dart';
import 'help_page.dart';
import 'variation_highlight.dart';

/// Edits variation text with live checking and a reference of every change. Pops with the
/// text when applied.
class VariationEditor extends StatefulWidget {
  final String initial;

  /// Returns the problem, its line (1-based) and the columns it covers, or null when the
  /// text works.
  final VariationProblem? Function(String text) check;

  const VariationEditor({super.key, required this.initial, required this.check});

  @override
  State<VariationEditor> createState() => _VariationEditorState();
}

class _VariationEditorState extends State<VariationEditor> {
  late final _text = VariationTextController(text: widget.initial, scheme: () => Theme.of(context).colorScheme);
  VariationProblem? _problem;

  @override
  void initState() {
    super.initState();
    _recheck();
    _text.addListener(() => setState(_recheck));
  }

  void _recheck() {
    _problem = _text.text.trim().isEmpty ? null : widget.check(_text.text);
    _text.error = _problem;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _insert(String line) {
    final current = _text.text.trimRight();
    _text.text = current.isEmpty ? line : '$current\n$line';
    _text.selection = TextSelection.collapsed(offset: _text.text.length);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ok = _problem == null;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Your changes', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text('One change per line, applied after the selected variations.', style: theme.textTheme.bodySmall),
                const SizedBox(height: 12),
                TextField(
                  controller: _text,
                  autofocus: true,
                  minLines: 4,
                  maxLines: 10,
                  style: const TextStyle(fontFamily: 'monospace', height: 1.4),
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    hintText: 'time 6/8\nreplace hh with ride\naccent on 1',
                    errorText: _problem == null ? null : 'Line ${_problem!.line}: ${_problem!.message}',
                    errorMaxLines: 4,
                    helperText: ok && _text.text.trim().isNotEmpty ? 'Looks good' : null,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    TextButton(onPressed: () => _text.clear(), child: const Text('Clear')),
                    const Spacer(),
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: ok ? () => Navigator.pop(context, _text.text) : null,
                      child: const Text('Apply'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('All changes'),
                  subtitle: const Text('Tap an example to add it'),
                  children: [
                    for (final h in variationReference)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(h.syntax, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
                        subtitle: Text(h.meaning),
                        trailing: ActionChip(label: Text(h.example), onPressed: () => _insert(h.example)),
                      ),
                  ],
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Positions and instruments'),
                  childrenPadding: const EdgeInsets.only(bottom: 12),
                  children: [
                    Text(positionsHelp, style: theme.textTheme.bodyMedium),
                    const SizedBox(height: 12),
                    Text(
                      'Instruments: ${[for (final names in instrumentAliases.values) names.take(2).join(' / ')].join(', ')}',
                      style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        icon: const Icon(Icons.menu_book_outlined, size: 18),
                        label: const Text('Full reference: instruments, kinds of notes, positions'),
                        onPressed: () => showHelp(Navigator.of(context), HelpTab.changes),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
