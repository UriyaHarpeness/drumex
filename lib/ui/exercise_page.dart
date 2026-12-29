import 'package:drum_notation/drum_notation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../app_settings.dart';
import '../library/library.dart';
import '../library/library_source.dart';
import '../library/pattern.dart';
import '../audio/metronome.dart';
import '../practice_panel.dart';
import '../tap_tempo.dart';
import 'common.dart';
import 'help_page.dart';
import 'image_export.dart';
import 'note_info.dart';
import 'shortcuts.dart';
import 'transport_bar.dart';
import 'variation_editor.dart';
import 'variation_highlight.dart';
import 'zoom.dart';

/// Practice one exercise: notation, variations to stack on top, and the practice tools.
class ExercisePage extends StatefulWidget {
  final Exercise exercise;
  final ClickSound clickSound;

  /// Variations applied when the page opens (a homework item, for instance).
  final List<VariationDef> initialVariations;
  final String? initialCustom;

  /// Practice tempo in bpm; defaults to the exercise's.
  final double? tempo;

  /// Shown above the variations (a teacher's note).
  final String? note;

  /// For a page of numbered exercises, the number to open; the whole page when null.
  final int? initialItem;

  const ExercisePage({
    super.key,
    required this.exercise,
    this.clickSound = const SilentClickSound(),
    this.initialVariations = const [],
    this.initialCustom,
    this.tempo,
    this.note,
    this.initialItem,
  });

  @override
  State<ExercisePage> createState() => _ExercisePageState();
}

class _ExercisePageState extends State<ExercisePage> with SingleTickerProviderStateMixin {
  final _controller = NotationController();
  late final PracticePlayer _player = PracticePlayer(
    vsync: this,
    controller: _controller,
    settings: const PracticeSettings(countInBars: 1, click: true, loop: true),
    clickScheduler: _sounds,
  )..addListener(_onPlayerChanged);
  late final _sounds = PracticeSounds(widget.clickSound);

  late final List<VariationDef> _applied = [...widget.initialVariations];
  late String _custom = widget.initialCustom ?? '';

  /// Index into [Exercise.items], or null for all of them.
  late int? _item = widget.initialItem == null ? null : widget.initialItem! - 1;
  late Score _score;
  LibraryIssue? _error;

  /// The part is for the hands only, so the hands view applies; and the view it was built with.
  bool _handsOnly = false;
  HandsView? _builtHands;
  DrumStaff? _builtStaff;
  bool _showDetails = true;

  late Exercise _exercise = widget.exercise;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = AppScope.of(context);
    _player.syncOffset = Duration(milliseconds: settings.syncOffsetMs);
    _sounds.spokenCountIn = settings.spokenCountIn;
    widget.clickSound.setClick(settings.clickTone, settings.clickVolume);
    _player.settings = _player.settings.copyWith(playNotes: settings.playNotes, clickPattern: settings.clickPattern);
    _followReload();
    if (settings.hands == _builtHands && settings.drumStaffFor(_exercise.layout) == _builtStaff) return;
    final first = _builtHands == null;
    _builtHands = settings.hands;
    _builtStaff = settings.drumStaffFor(_exercise.layout);
    _rebuild();
    final tempo = widget.tempo;
    final base = _score.tempo?.bpm;
    if (first && tempo != null && base != null) {
      _player.settings = _player.settings.copyWith(tempoScale: tempo / base);
    }
  }

  @override
  void dispose() {
    _player.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onPlayerChanged() => setState(() {});

  /// After the library files change, shows the new version of this exercise with the same
  /// variations picked.
  void _followReload() {
    final library = LibraryScope.of(context)?.library;
    if (library == null || identical(library, _exercise.collection.library)) return;
    final fresh = library.exercise(_exercise.fullId);
    if (fresh == null) return;
    final names = [for (final v in _applied) v.name];
    _exercise = fresh;
    _applied
      ..clear()
      ..addAll([for (final n in names) ...fresh.variations.where((v) => v.name == n).take(1)]);
    if (_item != null && _item! >= fresh.items.length) _item = fresh.items.isEmpty ? null : 0;
    if (_builtHands != null) _rebuild();
  }

  void _rebuild() {
    final Score score;
    try {
      final r = _exercise.render(
        applied: _applied,
        custom: _custom,
        item: _item,
        hands: _builtHands ?? HandsView.auto,
        staff: _builtStaff ?? DrumStaff.fiveLines,
      );
      score = r.score;
      _handsOnly = r.handsOnly;
      _error = null;
    } on LibraryIssue catch (e) {
      _error = e;
      if (!_hasScore) _setScore(_fallback());
      return;
    }
    _setScore(score);
  }

  bool _hasScore = false;

  Score _fallback() {
    try {
      return _exercise.build(
        item: _item,
        hands: _builtHands ?? HandsView.auto,
        staff: _builtStaff ?? DrumStaff.fiveLines,
      );
    } on LibraryIssue {
      return Score(measures: const [Measure()]);
    }
  }

  void _setScore(Score score) {
    _picked = null;
    _score = score;
    _hasScore = true;
    _player.score = score;
    _player.settings = _player.settings.copyWith(fromMeasure: () => null, toMeasure: () => null);
  }

  void _toggleVariation(VariationDef v) {
    setState(() {
      if (!_applied.remove(v)) _applied.add(v);
      _rebuild();
    });
  }

  void _selectItem(int? index) {
    if (index == _item) return;
    setState(() {
      _item = index;
      _hasScore = false;
      _rebuild();
    });
  }

  /// The item a bar of the whole-page score belongs to.
  int _itemOfMeasure(int measureIndex) {
    var item = 0;
    for (var i = 0; i <= measureIndex && i < _score.measures.length; i++) {
      if (_score.measures[i].label != null && i > 0) item++;
    }
    return item;
  }

  void _clearVariations() {
    setState(() {
      _applied.clear();
      _custom = '';
      _rebuild();
    });
  }

  Future<void> _editCustom() async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => VariationEditor(
        initial: _custom,
        playing: {for (final (id, _) in instrumentsIn(_score)) id},
        parts: _exercise.collection.partNames,
        check: (text) {
          final (:error, :idle) = _exercise.checkCustom(text, applied: _applied, item: _item);
          return (
            problem: error == null
                ? null
                : (line: error.line ?? 1, message: error.message, column: error.column, length: error.length),
            hints: [
              for (final i in idle) (line: i.line, message: 'changes nothing: ${i.reason}', column: null, length: null),
            ],
          );
        },
      ),
    );
    if (result == null) return;
    setState(() {
      _custom = result;
      _rebuild();
    });
  }

  PracticeTempo get _tempo => PracticeTempo(_score.tempo?.bpm ?? 120);

  Future<void> _togglePlay() async {
    if (!_player.isPlaying) await widget.clickSound.init();
    _player.toggle();
  }

  /// The note tapped last, described in the note info card; null when the card is closed.
  NotationHit? _picked;

  void _onTap(NotationHit hit) {
    final column = hit.column;
    _player.seek(
      column != null ? column.time.toDouble() : _controller.timeline!.measureStarts[hit.measureIndex].toDouble(),
    );
    setState(() => _picked = hit);
  }

  void _closeNoteInfo() => setState(() => _picked = null);

  /// Moves the note info to the previous or next note.
  void _stepNote(int delta) {
    final layout = _controller.layout;
    final picked = _picked;
    if (layout == null || picked == null) return;
    final notes = layout.columns.where((c) => c.hasNotes).toList();
    if (notes.isEmpty) return;
    final at = picked.column?.time ?? _controller.timeline!.measureStarts[picked.measureIndex];
    final int index;
    if (delta > 0) {
      final next = notes.indexWhere((c) => c.time > at);
      index = next < 0 ? notes.length - 1 : next;
    } else {
      final before = notes.lastIndexWhere((c) => c.time < at);
      index = before < 0 ? 0 : before;
    }
    final column = notes[index];
    final measure = _controller.measureOf(column);
    if (measure != null) _onTap(NotationHit(column.measureIndex, column, measure));
  }

  void _loopBar(int measureIndex) {
    final s = _player.settings;
    final looping = s.fromMeasure == measureIndex && s.toMeasure == measureIndex;
    _player.settings = looping
        ? s.copyWith(fromMeasure: () => null, toMeasure: () => null)
        : s.copyWith(fromMeasure: () => measureIndex, toMeasure: () => measureIndex, loop: true);
  }

  Widget? _noteInfo() {
    final hit = _picked;
    if (hit == null) return null;
    final item = _exercise.hasItems && _item == null ? _itemOfMeasure(hit.measureIndex) : null;
    final s = _player.settings;
    final looping = s.fromMeasure == hit.measureIndex && s.toMeasure == hit.measureIndex;
    return NoteInfoCard(
      description: describeHit(hit, _score),
      onPrevious: () => _stepNote(-1),
      onNext: () => _stepNote(1),
      onClose: _closeNoteInfo,
      actions: [
        if (item != null)
          (
            label: 'Practice No. ${_exercise.items[item].number}',
            onPressed: () {
              _closeNoteInfo();
              _selectItem(item);
            },
          ),
        (
          label: looping ? 'Stop looping bar ${hit.measureIndex + 1}' : 'Loop bar ${hit.measureIndex + 1}',
          onPressed: () => _loopBar(hit.measureIndex),
        ),
      ],
    );
  }

  void _openPractice() {
    final settings = AppScope.read(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => PracticeSheet(
        settings: _player.settings,
        measureCount: _score.measures.length,
        tempo: _tempo,
        onChanged: (s) {
          _player.settings = s;
          if (s.playNotes != settings.playNotes) settings.playNotes = s.playNotes;
          if (s.clickPattern != settings.clickPattern) settings.clickPattern = s.clickPattern;
        },
        syncOffsetMs: settings.syncOffsetMs,
        onSyncOffsetChanged: (ms) => settings.syncOffsetMs = ms,
        instruments: instrumentsIn(_score),
        muted: _sounds.muted,
        onMutedChanged: (muted) => _sounds.muted = muted,
        spokenCountIn: settings.spokenCountIn,
        onSpokenCountInChanged: (v) => settings.spokenCountIn = v,
        meters: {for (final ts in _controller.timeline!.timeSignatures) ClickPattern.keyOf(ts): ts}.values.toList(),
        clickTone: settings.clickTone,
        onClickToneChanged: (t) => settings.clickTone = t,
        clickVolume: settings.clickVolume,
        onClickVolumeChanged: (v) => settings.clickVolume = v,
      ),
    );
  }

  Future<void> _exportPng(NotationStyle style) async {
    final png = await NotationExporter.png(_score, style: style, width: 1000, pixelRatio: 2);
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => ImageExportDialog(png: png, fileName: imageFileName(_exercise.title)),
    );
  }

  Future<void> _exportPdf(NotationStyle light) => Printing.layoutPdf(
    name: _score.title ?? 'Drum notation',
    onLayout: (format) => NotationExporter.pdf(
      _score,
      style: light.copyWith(padding: EdgeInsets.zero),
      format: format,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context);
    final brightness = Theme.of(context).brightness;
    final style = settings.notationStyle(brightness, hint: _exercise.layout);
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final notation = ColoredBox(
      color: style.backgroundColor!,
      child: ZoomableNotation(
        settings: settings,
        child: DrumNotationView(
          score: _score,
          style: style,
          mode: settings.layout,
          controller: _controller,
          onTap: _onTap,
          enableZoom: false,
        ),
      ),
    );
    final info = _noteInfo();
    final notationWithInfo = Stack(
      children: [
        Positioned.fill(child: notation),
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, 0.15), end: Offset.zero).animate(animation),
                child: child,
              ),
            ),
            child: info == null ? const SizedBox.shrink() : KeyedSubtree(key: const ValueKey('info'), child: info),
          ),
        ),
      ],
    );
    final panel = _VariationPanel(
      exercise: _exercise,
      note: widget.note,
      applied: _applied,
      custom: _custom,
      error: _error,
      wide: wide,
      onToggle: _toggleVariation,
      onEditCustom: _exercise.supportsVariations ? _editCustom : null,
      onClear: _applied.isEmpty && _custom.isEmpty ? null : _clearVariations,
    );
    final picker = _exercise.hasItems
        ? _ItemPicker(items: _exercise.items, selected: _item, onSelect: _selectItem)
        : null;
    final notationArea = picker == null
        ? notationWithInfo
        : Column(
            children: [
              picker,
              Expanded(child: notationWithInfo),
            ],
          );
    final items = _exercise.hasItems;
    return ShortcutKeys(
      autofocus: true,
      bindings: {
        Shortcut.playPause: (_) => _togglePlay(),
        Shortcut.stop: (_) => _stopOrLeave(),
        Shortcut.previousBar: (_) => _picked != null ? _stepNote(-1) : _stepBar(-1),
        Shortcut.nextBar: (_) => _picked != null ? _stepNote(1) : _stepBar(1),
        Shortcut.firstBar: (_) => _player.seek(0),
        Shortcut.faster: (_) => _nudgeTempo(5),
        Shortcut.slower: (_) => _nudgeTempo(-5),
        Shortcut.fasterFine: (_) => _nudgeTempo(1),
        Shortcut.slowerFine: (_) => _nudgeTempo(-1),
        Shortcut.tapTempo: (_) => _tap(),
        Shortcut.resetTempo: (_) => _player.settings = _player.settings.copyWith(tempoScale: 1),
        Shortcut.loop: (_) => _player.settings = _player.settings.copyWith(loop: !_player.settings.loop),
        Shortcut.click: (_) => _player.settings = _player.settings.copyWith(click: !_player.settings.click),
        Shortcut.drumSounds: (_) => settings.playNotes = !settings.playNotes,
        Shortcut.practiceSettings: (_) => _openPractice(),
        Shortcut.previousItem: items ? (_) => _stepItem(-1) : null,
        Shortcut.nextItem: items ? (_) => _stepItem(1) : null,
        Shortcut.itemNumber: items ? (i) => i < _exercise.items.length ? _selectItem(i) : null : null,
        Shortcut.allItems: items ? (_) => _selectItem(null) : null,
        ...zoomShortcuts(settings),
        Shortcut.counts: (_) => settings.counts = !settings.counts,
        Shortcut.sticking: (_) => settings.sticking = !settings.sticking,
        Shortcut.exportImage: (_) => _export('png', settings, brightness),
        Shortcut.printPdf: (_) => _export('pdf', settings, brightness),
      },
      child: _scaffold(context, wide, notationArea, panel, settings, brightness),
    );
  }

  /// Closes the note info; otherwise stops playback; when already stopped, leaves the page.
  void _stopOrLeave() {
    if (_picked != null) {
      _closeNoteInfo();
    } else if (_player.isPlaying || _controller.position != null) {
      _player.stop();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  /// Moves the cursor a bar back or forward. Going back from the middle of a bar goes to its start.
  void _stepBar(int delta) {
    final timeline = _controller.timeline;
    if (timeline == null || timeline.measureStarts.isEmpty) return;
    final pos = _controller.position;
    var bar = pos == null ? -1 : timeline.measureAt(pos);
    if (delta < 0 && pos != null && pos > timeline.measureStarts[bar].toDouble() + 1e-6) delta = 0;
    bar = (bar + delta).clamp(0, timeline.measureStarts.length - 1);
    _player.seek(timeline.measureStarts[bar].toDouble());
  }

  final _tapTempo = TapTempo();

  void _tap() {
    final tapped = _tapTempo.tap();
    if (tapped == null) return;
    final bpm = tapped.round().clamp(PracticeSheet.minBpm, PracticeSheet.maxBpm);
    _player.settings = _player.settings.copyWith(tempoScale: _tempo.scale(bpm));
  }

  void _nudgeTempo(int bpm) {
    final s = _player.settings;
    final next = (_tempo.bpm(s.tempoScale) + bpm).clamp(PracticeSheet.minBpm, PracticeSheet.maxBpm);
    _player.settings = s.copyWith(tempoScale: _tempo.scale(next));
  }

  /// Steps through All, 1, 2, … like the picker's arrows.
  void _stepItem(int delta) {
    final position = (_item == null ? 0 : _item! + 1) + delta;
    final clamped = position.clamp(0, _exercise.items.length);
    _selectItem(clamped == 0 ? null : clamped - 1);
  }

  void _export(String format, AppSettings settings, Brightness brightness) => format == 'png'
      ? _exportPng(settings.notationStyle(brightness, hint: _exercise.layout, zoomed: false))
      : _exportPdf(settings.notationStyle(Brightness.light, hint: _exercise.layout, zoomed: false));

  Widget _scaffold(
    BuildContext context,
    bool wide,
    Widget notationArea,
    Widget panel,
    AppSettings settings,
    Brightness brightness,
  ) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_exercise.title, overflow: TextOverflow.ellipsis),
            Text(_exercise.collection.title, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        actions: [
          if (!wide)
            IconButton(
              tooltip: _showDetails ? 'Hide details' : 'Show details',
              isSelected: _showDetails,
              icon: const Icon(Icons.info_outline),
              selectedIcon: const Icon(Icons.info),
              onPressed: () => setState(() => _showDetails = !_showDetails),
            ),
          const ThemeButton(),
          DisplayMenuButton(layoutHint: _exercise.layout, handsOnly: _handsOnly),
          PopupMenuButton<String>(
            tooltip: 'Export',
            icon: const Icon(Icons.ios_share),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'png', child: _MenuShortcut('Image (PNG)', Shortcut.exportImage.keys)),
              PopupMenuItem(value: 'pdf', child: _MenuShortcut('Print or save PDF', Shortcut.printPdf.keys)),
            ],
            onSelected: (v) => _export(v, settings, brightness),
          ),
          const HelpButton(),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: notationArea),
                      const VerticalDivider(width: 1),
                      SizedBox(width: 340, child: panel),
                    ],
                  )
                : Column(
                    children: [
                      if (_showDetails) panel,
                      Expanded(child: notationArea),
                    ],
                  ),
          ),
          TransportBar(
            player: _player,
            controller: _controller,
            tempo: _tempo,
            onPlayPause: _togglePlay,
            onOpenPractice: _openPractice,
          ),
        ],
      ),
    );
  }
}

/// A menu item's label with its keyboard shortcut on the right.
class _MenuShortcut extends StatelessWidget {
  final String label;
  final String keys;

  const _MenuShortcut(this.label, this.keys);

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label)),
      const SizedBox(width: 24),
      Text(keys, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

/// Description and variations. Variations stack in the order they're picked; the number on
/// each chip shows its place.
class _VariationPanel extends StatelessWidget {
  final Exercise exercise;
  final String? note;
  final List<VariationDef> applied;
  final String custom;
  final LibraryIssue? error;
  final bool wide;
  final ValueChanged<VariationDef> onToggle;
  final VoidCallback? onEditCustom;
  final VoidCallback? onClear;

  const _VariationPanel({
    required this.exercise,
    required this.note,
    required this.applied,
    required this.custom,
    required this.error,
    required this.wide,
    required this.onToggle,
    required this.onEditCustom,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final header = <Widget>[
      if (note != null)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          color: scheme.tertiaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(note!, style: TextStyle(color: scheme.onTertiaryContainer)),
          ),
        ),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (exercise.level != null) LevelBadge(exercise.level!),
          if (exercise.pad) const PadBadge(),
          if (exercise.tempo != null) Text('${exercise.tempo!.round()} bpm', style: theme.textTheme.labelMedium),
          for (final t in exercise.tags)
            Text('#$t', style: theme.textTheme.labelMedium?.copyWith(color: scheme.primary)),
        ],
      ),
      if (exercise.description != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(exercise.description!, style: theme.textTheme.bodyMedium),
        ),
      if (error != null)
        Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: scheme.errorContainer, borderRadius: BorderRadius.circular(8)),
          child: Text(
            '${error!.where ?? 'Variation'}, line ${error!.line}: ${error!.message}',
            style: TextStyle(color: scheme.onErrorContainer),
          ),
        ),
    ];
    final title = Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Row(
        children: [
          Expanded(child: Text('Variations', style: theme.textTheme.titleSmall)),
          if (onClear != null) TextButton(onPressed: onClear, child: const Text('Clear')),
        ],
      ),
    );
    if (!exercise.supportsVariations) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ...header,
            const SizedBox(height: 8),
            Text('A reference score; it has no variations.', style: theme.textTheme.bodySmall),
          ],
        ),
      );
    }
    final customChip = ActionChip(
      avatar: Icon(custom.isEmpty ? Icons.add : Icons.edit_note, size: 18),
      label: Text(custom.isEmpty ? 'Write your own' : 'Your changes'),
      onPressed: onEditCustom,
    );
    if (wide) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ...header,
          title,
          for (final v in exercise.variations) _tile(context, v),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerLeft, child: customChip),
          if (custom.isNotEmpty) _source(context, custom),
        ],
      );
    }
    return Material(
      color: scheme.surfaceContainerLow,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.4),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...header,
              title,
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final v in exercise.variations)
                    Tooltip(
                      message: v.description == null ? v.source.trim() : '${v.description}\n\n${v.source.trim()}',
                      child: FilterChip(
                        avatar: applied.contains(v) ? _orderBadge(context, applied.indexOf(v) + 1) : null,
                        showCheckmark: false,
                        label: Text(v.name),
                        selected: applied.contains(v),
                        onSelected: (_) => onToggle(v),
                      ),
                    ),
                  customChip,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _orderBadge(BuildContext context, int n) => CircleAvatar(
    radius: 9,
    backgroundColor: Theme.of(context).colorScheme.primary,
    child: Text('$n', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onPrimary)),
  );

  Widget _source(BuildContext context, String text) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 4),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text.rich(
      highlightVariation(text.trim(), Theme.of(context).colorScheme),
      style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.4),
    ),
  );

  Widget _tile(BuildContext context, VariationDef v) {
    final selected = applied.contains(v);
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      color: selected ? Theme.of(context).colorScheme.secondaryContainer : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onToggle(v),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (selected) ...[_orderBadge(context, applied.indexOf(v) + 1), const SizedBox(width: 8)],
                  Expanded(child: Text(v.name, style: Theme.of(context).textTheme.titleSmall)),
                ],
              ),
              if (v.description != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(v.description!)),
              _source(context, v.source),
            ],
          ),
        ),
      ),
    );
  }
}

/// Picks one numbered exercise of a page, or the whole page.
class _ItemPicker extends StatefulWidget {
  final List<ExerciseItem> items;
  final int? selected;
  final ValueChanged<int?> onSelect;

  const _ItemPicker({required this.items, required this.selected, required this.onSelect});

  @override
  State<_ItemPicker> createState() => _ItemPickerState();
}

class _ItemPickerState extends State<_ItemPicker> {
  final _all = GlobalKey();
  late final _keys = [for (final _ in widget.items) GlobalKey()];

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(_ItemPicker old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _reveal();
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final index = widget.selected;
      final chip = (index == null ? _all : _keys[index]).currentContext;
      if (chip != null && chip.mounted) {
        Scrollable.ensureVisible(chip, alignment: 0.5, duration: const Duration(milliseconds: 200));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = widget.items;
    final index = widget.selected;
    final onSelect = widget.onSelect;
    return Material(
      color: scheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Previous ([)',
              icon: const Icon(Icons.chevron_left),
              onPressed: index == null ? null : () => onSelect(index == 0 ? null : index - 1),
            ),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      key: _all,
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: const Text('All'),
                        tooltip: 'The whole page, one after another',
                        showCheckmark: false,
                        selected: index == null,
                        onSelected: (_) => onSelect(null),
                      ),
                    ),
                    for (var i = 0; i < items.length; i++)
                      Padding(
                        key: _keys[i],
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('${items[i].number}'),
                          tooltip: items[i].label,
                          showCheckmark: false,
                          selected: index == i,
                          onSelected: (_) => onSelect(i),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Next (])',
              icon: const Icon(Icons.chevron_right),
              onPressed: index != null && index + 1 >= items.length
                  ? null
                  : () => onSelect(index == null ? 0 : index + 1),
            ),
          ],
        ),
      ),
    );
  }
}

/// The practice sounds for one exercise: instruments can be muted, and the count-in spoken.
class PracticeSounds implements ClickScheduler {
  final ClickSound sound;

  /// Instrument ids not to play.
  Set<String> muted = {};

  /// Say the count-in beats instead of clicking them.
  bool spokenCountIn = false;

  PracticeSounds(this.sound);

  @override
  Duration get latency => sound.latency;

  @override
  void start(Duration now) => sound.start(now);

  @override
  void schedule(PracticeClick click, Duration at) {
    if (!spokenCountIn || !click.countIn) return sound.schedule(click, at);
    if (click.beat case final beat?) sound.scheduleCount(beat, at);
  }

  @override
  void scheduleNote(PracticeNote note, Duration at) {
    if (!muted.contains(note.instrument)) sound.scheduleNote(note, at);
  }

  @override
  void stop() => sound.stop();
}

/// The instruments [score] uses, in kit order, with their names.
List<(String, String)> instrumentsIn(Score score) {
  final used = <String>{};
  void walk(List<VoiceElement> elements) {
    for (final e in elements) {
      switch (e) {
        case NoteEvent():
          used.addAll(e.notes.map((n) => n.instrument));
        case Tuplet():
          walk(e.children);
        case Rest():
          break;
      }
    }
  }

  for (final m in score.measures) {
    walk(m.combined ?? [...m.up, ...m.down]);
  }
  final kit = score.kit;
  return [
    for (final id in kit.instruments.keys)
      if (used.contains(id)) (id, kit.instruments[id]!.name),
    for (final id in used)
      if (!kit.instruments.containsKey(id)) (id, id),
  ];
}
