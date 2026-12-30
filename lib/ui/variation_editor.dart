import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../library/completion.dart';
import '../library/instruments.dart';
import '../library/variation.dart';
import 'help_page.dart';
import 'variation_highlight.dart';

/// What's wrong with variation text ([problem], which stops it from working), and the lines
/// that work but change nothing ([hints]).
typedef VariationCheck = ({VariationProblem? problem, List<VariationProblem> hints});

/// What the editor pops with: the text, and the name when a saved variation was edited.
typedef EditedVariation = ({String text, String? name});

/// Edits variation text with live checking and a reference of every change. Pops with an
/// [EditedVariation] when applied.
class VariationEditor extends StatefulWidget {
  final String initial;

  final VariationCheck Function(String text) check;

  /// The instruments in the exercise, suggested first, and the parts `layer` can add.
  final Set<String> playing;
  final List<String> parts;

  /// The name of the saved variation being edited; null for changes without one.
  final String? name;

  /// Names of other variations, which [name] can't be changed to.
  final Iterable<String> takenNames;

  const VariationEditor({
    super.key,
    required this.initial,
    required this.check,
    this.playing = const {},
    this.parts = const [],
    this.name,
    this.takenNames = const [],
  });

  @override
  State<VariationEditor> createState() => _VariationEditorState();
}

class _VariationEditorState extends State<VariationEditor> {
  late final _text = VariationTextController(text: widget.initial, scheme: () => Theme.of(context).colorScheme);
  late final _name = TextEditingController(text: widget.name);
  VariationCheck _result = (problem: null, hints: const []);
  List<Completion> _completions = const [];
  String? _checked;

  @override
  void initState() {
    super.initState();
    _recheck();
    _text.addListener(() => setState(_recheck));
    _name.addListener(() => setState(() {}));
  }

  void _recheck() {
    _completions = _completionsAtCursor();
    // The listener also hears the cursor move, which needs no new check.
    final text = _text.text;
    if (text == _checked) return;
    _checked = text;
    _result = text.trim().isEmpty ? (problem: null, hints: const []) : widget.check(text);
    _text.problem = _result.problem;
    _text.hints = _result.hints;
  }

  List<Completion> _completionsAtCursor() {
    final selection = _text.selection;
    final text = _text.text;
    if (!selection.isValid) {
      return text.isEmpty ? completionsFor('', playing: widget.playing, parts: widget.parts) : const [];
    }
    if (!selection.isCollapsed) return const [];
    final at = selection.extentOffset;
    // In the middle of a word there's nothing to complete.
    if (at < text.length && !RegExp(r'[\s,]').hasMatch(text[at])) return const [];
    return completionsFor(_lineBefore(at), playing: widget.playing, parts: widget.parts);
  }

  String _lineBefore(int at) => _text.text.substring(_lineStart(at), at);

  int _lineStart(int at) => at == 0 ? 0 : _text.text.lastIndexOf('\n', at - 1) + 1;

  void _complete(Completion completion) {
    final text = _text.text;
    final at = _text.selection.isValid ? _text.selection.extentOffset : text.length;
    final start = _lineStart(at) + completion.start;
    final spaced = at < text.length && text[at] == ' ';
    final word = spaced ? completion.text : '${completion.text} ';
    _text.value = TextEditingValue(
      text: text.replaceRange(start, at, word),
      selection: TextSelection.collapsed(offset: start + word.length + (spaced ? 1 : 0)),
    );
  }

  /// Tab finishes a partly typed word; otherwise it moves the focus as usual.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.tab) return KeyEventResult.ignored;
    if (_completions.isEmpty || HardwareKeyboard.instance.isShiftPressed) return KeyEventResult.ignored;
    final first = _completions.first;
    if (_lineBefore(_text.selection.extentOffset).length == first.start) return KeyEventResult.ignored;
    _complete(first);
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _text.dispose();
    _name.dispose();
    super.dispose();
  }

  String? get _nameError {
    if (widget.name == null) return null;
    final name = _name.text.trim().toLowerCase();
    if (name.isEmpty) return 'Give it a name';
    return widget.takenNames.any((n) => n.toLowerCase() == name) ? 'Another variation has this name' : null;
  }

  bool get _canApply =>
      _result.problem == null && _nameError == null && (widget.name == null || _text.text.trim().isNotEmpty);

  void _apply() =>
      Navigator.pop<EditedVariation>(context, (text: _text.text, name: widget.name == null ? null : _name.text.trim()));

  void _insert(String line) {
    final current = _text.text.trimRight();
    _text.text = current.isEmpty ? line : '$current\n$line';
    _text.selection = TextSelection.collapsed(offset: _text.text.length);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final problem = _result.problem;
    final hints = _result.hints;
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
                Text(widget.name == null ? 'Your changes' : 'Edit variation', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text('One change per line, applied after the selected variations.', style: theme.textTheme.bodySmall),
                const SizedBox(height: 12),
                if (widget.name != null) ...[
                  TextField(
                    controller: _name,
                    decoration: InputDecoration(
                      labelText: 'Name',
                      border: const OutlineInputBorder(),
                      errorText: _nameError,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onKeyEvent: _onKey,
                  child: TextField(
                    controller: _text,
                    autofocus: true,
                    minLines: 4,
                    maxLines: 10,
                    style: const TextStyle(fontFamily: 'monospace', height: 1.4),
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(),
                      hintText: 'time 6/8\nreplace hh with ride\naccent on 1',
                      errorText: problem == null ? null : _describe(problem),
                      errorMaxLines: 4,
                      helperText: _text.text.trim().isEmpty
                          ? null
                          : hints.isEmpty
                          ? 'Looks good'
                          : [for (final h in hints) _describe(h)].join('\n'),
                      helperMaxLines: 6,
                      helperStyle: hints.isEmpty ? null : TextStyle(color: scheme.tertiary),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _CompletionRow(completions: _completions, onPick: _complete),
                const SizedBox(height: 8),
                Row(
                  children: [
                    TextButton(onPressed: () => _text.clear(), child: const Text('Clear')),
                    const Spacer(),
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _canApply ? _apply : null,
                      child: Text(widget.name == null ? 'Apply' : 'Save'),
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
                        title: Text.rich(
                          highlightSyntax(h.syntax, scheme),
                          style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                        ),
                        subtitle: Text.rich(
                          highlightQuotes(h.meaning, scheme, code: const TextStyle(fontFamily: 'monospace')),
                        ),
                        trailing: ActionChip(
                          label: Text.rich(highlightVariation(h.example, scheme)),
                          onPressed: () => _insert(h.example),
                        ),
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

String _describe(VariationProblem p) => 'Line ${p.line}: ${p.message}';

/// What can come next, as chips in one row that scrolls (so typing doesn't move the page).
class _CompletionRow extends StatelessWidget {
  final List<Completion> completions;
  final ValueChanged<Completion> onPick;

  const _CompletionRow({required this.completions, required this.onPick});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 40,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: completions.length,
      separatorBuilder: (_, _) => const SizedBox(width: 6),
      itemBuilder: (_, i) => ActionChip(
        label: Text(completions[i].text, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
        tooltip: completions[i].hint,
        visualDensity: VisualDensity.compact,
        onPressed: () => onPick(completions[i]),
      ),
    ),
  );
}
