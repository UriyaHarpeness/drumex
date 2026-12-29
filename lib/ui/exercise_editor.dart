import 'package:drum_notation/drum_notation.dart';
import 'package:material_ui/material_ui.dart';

import '../app_settings.dart';
import '../library/library.dart';
import '../library/tab.dart';
import '../library/user_library.dart';
import '../practice_panel.dart';
import 'variation_highlight.dart';

const _meters = ['4/4', '3/4', '2/4', '5/4', '6/8', '7/8', '9/8', '12/8'];

/// A bar to start from in [meter]: 8ths on the hi-hat, with the bass and snare drum taking
/// turns on the beats.
String starterTab(TimeSignature meter) {
  String row(String name, String Function(int beat, int eighths) beat) {
    final beats = [
      for (final (i, length) in meter.beatLengths.indexed)
        beat(i, (length.numerator * 8 / length.denominator).round().clamp(1, 8)),
    ];
    return '$name | ${beats.join(' ')} |';
  }

  String on(bool hit, int eighths) => '${hit ? 'x' : '.'}${'.' * (eighths - 1)}';
  return [
    row('hh', (_, n) => 'x' * n),
    row('sn', (i, n) => on(i.isOdd, n)),
    row('bd', (i, n) => on(i.isEven, n)),
  ].join('\n');
}

/// Writes or edits an exercise: a tab with a live preview, or changes to another exercise.
/// Pops with the saved exercise.
class ExerciseEditor extends StatefulWidget {
  final UserLibrary user;

  /// The exercise to edit; null to write a new one.
  final SavedExercise? initial;

  /// For an exercise made from another, the one it changes.
  final Exercise? base;

  const ExerciseEditor({super.key, required this.user, this.initial, this.base});

  static Route<SavedExercise> route({required UserLibrary user, SavedExercise? initial, Exercise? base}) =>
      MaterialPageRoute(
        builder: (_) => ExerciseEditor(user: user, initial: initial, base: base),
      );

  @override
  State<ExerciseEditor> createState() => _ExerciseEditorState();
}

class _ExerciseEditorState extends State<ExerciseEditor> {
  bool get _isDerived => widget.initial?.from != null;

  late final _title = TextEditingController(text: widget.initial?.title);
  late final _description = TextEditingController(text: widget.initial?.description);
  late final _tempo = TextEditingController(
    text: _isDerived ? widget.initial!.tempo?.round().toString() : '${widget.initial?.tempo?.round() ?? 90}',
  );
  late String _meter = widget.initial?.time ?? '4/4';
  late final TextEditingController _source = _isDerived
      ? VariationTextController(text: widget.initial!.changes, scheme: () => Theme.of(context).colorScheme)
      : TextEditingController(text: widget.initial?.tab ?? starterTab(parseMeter(_meter)));

  Score? _score;
  String? _error;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _build();
    _source.addListener(_onSource);
    for (final c in [_title, _description, _tempo]) {
      c.addListener(() => setState(() => _changed = true));
    }
  }

  @override
  void dispose() {
    for (final c in [_title, _description, _tempo, _source]) {
      c.dispose();
    }
    super.dispose();
  }

  late String _built = _source.text;

  void _onSource() {
    // Also hears the cursor move.
    if (_source.text == _built) return;
    _built = _source.text;
    setState(() {
      _changed = true;
      _build();
    });
  }

  /// Builds the preview; on a problem, keeps the last one that worked.
  void _build() {
    try {
      final base = widget.base;
      if (!_isDerived) {
        _score = parseTab(_source.text, time: parseMeter(_meter)).toScore();
      } else if (base != null) {
        final item = widget.initial!.item;
        _score = base.build(custom: _source.text, item: item == null ? null : item - 1);
      }
      _error = null;
    } on SourceError catch (e) {
      _error = 'Line ${e.line}: ${e.message}';
    } on LibraryIssue catch (e) {
      _error = 'Line ${e.line}: ${e.message}';
    }
  }

  void _setMeter(String meter) => setState(() {
    final untouched = _source.text == starterTab(parseMeter(_meter));
    _meter = meter;
    _changed = true;
    if (untouched) {
      _built = _source.text = starterTab(parseMeter(meter));
    }
    _build();
  });

  int? get _bpm => int.tryParse(_tempo.text.trim());

  String? get _tempoError {
    if (_tempo.text.trim().isEmpty && _isDerived) return null;
    final bpm = _bpm;
    return bpm == null || bpm < PracticeSheet.minBpm || bpm > PracticeSheet.maxBpm
        ? '${PracticeSheet.minBpm} to ${PracticeSheet.maxBpm}'
        : null;
  }

  bool get _canSave => _title.text.trim().isNotEmpty && _error == null && _tempoError == null;

  void _save() {
    final title = _title.text.trim();
    final description = _description.text.trim();
    final initial = widget.initial;
    final saved = SavedExercise(
      id: initial?.id ?? widget.user.newId(title),
      title: title,
      description: description.isEmpty ? null : description,
      tempo: _bpm?.toDouble(),
      tab: _isDerived ? null : _source.text,
      time: _isDerived || _meter == '4/4' ? null : _meter,
      from: initial?.from,
      item: initial?.item,
      changes: _isDerived ? _source.text : null,
    );
    widget.user.saveExercise(saved);
    Navigator.pop(context, saved);
  }

  Future<void> _confirmLeaving() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave without saving?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep editing')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Leave')),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context);
    final style = settings.notationStyle(Theme.of(context).brightness);
    final score = _score;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final preview = ColoredBox(
      color: style.backgroundColor!,
      child: score == null
          ? const SizedBox.expand()
          : Opacity(
              // Behind what is being typed until that works again.
              opacity: _error == null ? 1 : 0.4,
              child: DrumNotationView(score: score, style: style, mode: settings.layout, enableZoom: false),
            ),
    );
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeaving();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.initial == null ? 'New exercise' : 'Edit exercise'),
          actions: [FilledButton(onPressed: _canSave ? _save : null, child: const Text('Save'))],
        ),
        body: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: 460, child: _form(context)),
                  const VerticalDivider(width: 1),
                  Expanded(child: preview),
                ],
              )
            : Column(
                children: [
                  Expanded(flex: 2, child: preview),
                  const Divider(height: 1),
                  Expanded(flex: 3, child: _form(context)),
                ],
              ),
      ),
    );
  }

  Widget _form(BuildContext context) {
    final theme = Theme.of(context);
    const border = OutlineInputBorder();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _title,
          autofocus: widget.initial == null,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Title', border: border),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 120,
              child: TextField(
                controller: _tempo,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Tempo',
                  suffixText: 'bpm',
                  border: border,
                  errorText: _tempoError,
                  hintText: widget.base?.tempo?.round().toString(),
                ),
              ),
            ),
            if (!_isDerived) ...[
              const SizedBox(width: 12),
              DropdownMenu<String>(
                label: const Text('Time'),
                width: 120,
                initialSelection: _meter,
                requestFocusOnTap: false,
                dropdownMenuEntries: [
                  for (final m in {..._meters, _meter}) DropdownMenuEntry(value: m, label: m),
                ],
                onSelected: (m) => m == null ? null : _setMeter(m),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _source,
          minLines: 6,
          maxLines: 16,
          autocorrect: false,
          enableSuggestions: false,
          style: const TextStyle(fontFamily: 'monospace', height: 1.4),
          decoration: InputDecoration(
            labelText: _isDerived ? 'Changes to "${widget.base?.title ?? widget.initial!.from}"' : 'Tab',
            alignLabelWithHint: true,
            border: border,
            errorText: _error,
            errorMaxLines: 4,
          ),
        ),
        if (!_isDerived)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'One row per instrument: hh, sn, bd, rd, cr, t1, t2, ft, hf… Bars end with |, and spaces separate '
              'beats: xx is 8ths, xxx a triplet, xxxx 16ths.\n'
              'x note, X accent, g ghost, o open hi-hat, f flam, d drag, z buzz, r rimshot, c cross-stick, . silence. '
              'A row called st holds the sticking (R, L or B). An empty line starts a new line of bars.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _description,
          minLines: 1,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Description (optional)', border: border),
        ),
      ],
    );
  }
}
