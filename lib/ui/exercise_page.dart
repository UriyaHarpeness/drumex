import 'package:drum_notation/drum_notation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../app_settings.dart';
import '../library/library.dart';
import '../library/library_source.dart';
import '../library/pattern.dart';
import '../library/user_library.dart';
import '../library/version.dart';
import '../audio/metronome.dart';
import '../audio/practice_sounds.dart';
import '../practice_log.dart';
import '../practice_panel.dart';
import '../tap_tempo.dart';
import 'common.dart';
import 'exercise_editor.dart';
import 'help_page.dart';
import 'homework_page.dart';
import 'image_export.dart';
import 'item_picker.dart';
import 'my_exercises.dart';
import 'note_info.dart';
import 'practice_history.dart';
import 'shortcuts.dart';
import 'transport_bar.dart';
import 'variation_editor.dart';
import 'variation_panel.dart';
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

  /// Only for trying things out: no practice history, and nothing to save.
  final bool isScratch;

  const ExercisePage({
    super.key,
    required this.exercise,
    this.clickSound = const SilentClickSound(),
    this.initialVariations = const [],
    this.initialCustom,
    this.tempo,
    this.note,
    this.initialItem,
    this.isScratch = false,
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
  late final _tracker = PassTracker(_logPass);
  PracticeLog? _log;

  /// Whether the drums sound while trying something out: hearing it is the point, whatever the
  /// setting. Null on other pages, which follow the setting.
  late bool? _scratchNotes = widget.isScratch ? true : null;

  void _setPlayNotes(bool on) {
    if (_scratchNotes == null) {
      AppScope.read(context).playNotes = on;
    } else {
      _scratchNotes = on;
      _player.settings = _player.settings.copyWith(playNotes: on);
    }
  }

  late final List<VariationDef> _applied = [...widget.initialVariations];
  late String _custom = widget.initialCustom ?? '';

  /// Whether [_custom] applies: it can be turned off without losing the text.
  bool _customOn = true;

  /// The written changes that apply now.
  String get _activeCustom => _customOn ? _custom : '';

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
    _sounds.mix = InstrumentMix(
      levels: settings.instrumentLevels,
      muted: _sounds.mix.muted,
      soloed: _sounds.mix.soloed,
    );
    _log = widget.isScratch ? null : PracticeScope.read(context);
    widget.clickSound.setClick(settings.clickTone, settings.clickVolume);
    _player.settings = _player.settings.copyWith(
      playNotes: _scratchNotes ?? settings.playNotes,
      clickPattern: settings.clickPattern,
    );
    _player.refreshSounds();
    _pauseWhenCovered();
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

  /// Another page on top leaves nothing to stop the music with. Sheets and dialogs don't cover this one.
  void _pauseWhenCovered() {
    if (TickerMode.valuesOf(context).enabled || !_player.isPlaying) return;
    // Pausing rebuilds what shows the player, which can't be done during a build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _player.pause();
    });
  }

  /// What shows the player's state listens to it directly, so the page isn't rebuilt on every
  /// beat of the count-in and every loop.
  void _onPlayerChanged() => _tracker.update(_player.plan, _player.state);

  void _logPass(PracticePass pass) =>
      _log?.record(_version, bpm: _tempo.bpm(pass.tempoScale), seconds: pass.seconds, whole: pass.whole);

  /// What is being practiced, for the practice history.
  ExerciseVersion get _version =>
      ExerciseVersion(_exercise, item: _item, applied: [..._applied], custom: _activeCustom);

  /// After the library files change, shows the new version of this exercise with the same
  /// variations picked.
  void _followReload() => _follow(LibraryScope.of(context)?.library, [for (final v in _applied) v.name]);

  /// Switches to [library]'s version of the exercise, with the variations called [names].
  void _follow(Library? library, List<String> names) {
    if (library == null || identical(library, _exercise.collection.library)) return;
    final fresh = library.exercise(_exercise.fullId);
    if (fresh == null) return;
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
        custom: _activeCustom,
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
      _customOn = true;
      _rebuild();
    });
  }

  /// Opens the editor on [text], checked on top of the variations in [applied].
  Future<EditedVariation?> _edit(String text, {required List<VariationDef> applied, String? name}) =>
      editVariation(context, _exercise, text: text, applied: applied, item: _item, name: name);

  Future<void> _editCustom() async {
    final result = await _edit(_custom, applied: _applied);
    if (result == null || !mounted) return;
    setState(() {
      _custom = result.text;
      _customOn = true;
      _rebuild();
    });
  }

  void _toggleCustom() {
    setState(() {
      _customOn = !_customOn;
      _rebuild();
    });
  }

  /// Where exercises and variations are saved, if anywhere.
  UserLibrary? get _user => widget.isScratch ? null : LibraryScope.read(context)?.user;

  /// This exercise as it was saved, when it was written in the app.
  SavedExercise? get _saved =>
      _exercise.collection.id == UserLibrary.collectionId ? _user?.exercise(_exercise.id) : null;

  bool get _hasCustom => _activeCustom.trim().isNotEmpty;

  /// Saves the current changes, as a variation or as an exercise of their own.
  Future<void> _saveChanges() async {
    final user = _user;
    if (user == null) return;
    final choice = await showDialog<({String name, SaveAs saveAs})>(
      context: context,
      builder: (_) => SaveChangesDialog(
        canBeVariation: _hasCustom,
        exerciseTitle: _exercise.title,
        taken: [for (final v in _exercise.variations) v.name],
      ),
    );
    if (choice == null || !mounted) return;
    switch (choice.saveAs) {
      case SaveAs.variation:
        final names = [for (final v in _applied) v.name, choice.name];
        user.saveVariation(_exercise.fullId, (name: choice.name, source: _custom));
        setState(() {
          // The saved variation takes the place of the text.
          _custom = '';
          _follow(LibraryScope.read(context)?.library, names);
        });
      case SaveAs.exercise:
        final id = user.newId(choice.name);
        user.saveExercise(
          SavedExercise(
            id: id,
            title: choice.name,
            from: _exercise.fullId,
            item: _item == null ? null : _item! + 1,
            changes: [for (final v in _applied) v.source.trim(), if (_hasCustom) _custom.trim()].join('\n'),
          ),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved "${choice.name}" to My exercises'),
            action: SnackBarAction(label: 'Open', onPressed: () => _openSaved(id)),
          ),
        );
    }
  }

  void _openSaved(String id) {
    if (!mounted) return;
    final exercise = LibraryScope.read(context)?.library?.exercise('${UserLibrary.collectionId}/$id');
    if (exercise == null) return;
    _player.pause();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ExercisePage(exercise: exercise, clickSound: widget.clickSound),
      ),
    );
  }

  /// Offers to edit or delete a variation saved in the app.
  Future<void> _manageVariation(VariationDef v) async {
    final delete = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(v.name, style: Theme.of(context).textTheme.titleMedium)),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit variation'),
              onTap: () => Navigator.pop(context, false),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete variation'),
              onTap: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
    );
    final user = _user;
    if (delete == null || user == null || !mounted) return;
    var names = [for (final a in _applied) a.name];
    if (delete) {
      if (!await confirmDelete(context, '"${v.name}"') || !mounted) return;
      user.deleteVariation(_exercise.fullId, v.name);
    } else {
      // Checked on top of what comes before it.
      final at = _applied.indexOf(v);
      final edited = await _edit(
        v.source.trimRight(),
        applied: at < 0 ? const [] : _applied.sublist(0, at),
        name: v.name,
      );
      if (edited == null || !mounted) return;
      final name = edited.name ?? v.name;
      names = [for (final n in names) n == v.name ? name : n];
      user.saveVariation(_exercise.fullId, (name: name, source: edited.text), replacing: v.name);
    }
    setState(() => _follow(LibraryScope.read(context)?.library, names));
  }

  void _editExercise(SavedExercise saved) {
    _player.pause();
    Navigator.of(context).push(ExerciseEditor.route(user: _user!, initial: saved, base: _exercise.base));
  }

  Future<void> _deleteExercise(SavedExercise saved) async {
    final user = _user!;
    final others = [
      for (final e in user.exercises)
        if (e.from == _exercise.fullId) '"${e.title}"',
    ];
    final note = others.isEmpty ? null : 'Made from it, and will stop working: ${others.join(', ')}.';
    if (!await confirmDelete(context, '"${saved.title}"', note: note) || !mounted) return;
    Navigator.of(context).pop();
    user.deleteExercise(saved.id);
    _log?.clear(_exercise.fullId);
  }

  PracticeTempo get _tempo => PracticeTempo(_score.tempo?.bpm ?? 120);

  /// Playing was asked for, but the sounds are not ready yet.
  bool _waitingForSound = false;

  Future<void> _togglePlay() async {
    if (_waitingForSound) return;
    if (!_player.isPlaying) {
      _waitingForSound = true;
      // Better silent than never.
      await widget.clickSound.init().timeout(const Duration(seconds: 5), onTimeout: () {});
      _waitingForSound = false;
      if (!mounted) return;
    }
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

  bool _isLooping(int measureIndex) {
    final s = _player.settings;
    return s.fromMeasure == measureIndex && s.toMeasure == measureIndex;
  }

  void _loopBar(int measureIndex) =>
      _isLooping(measureIndex) ? _playAllBars() : _loopBars((measureIndex, measureIndex));

  void _loopBars((int, int) bars) =>
      _player.settings = _player.settings.copyWith(fromMeasure: () => bars.$1, toMeasure: () => bars.$2, loop: true);

  void _playAllBars() => _player.settings = _player.settings.copyWith(fromMeasure: () => null, toMeasure: () => null);

  /// The bars picked to practice, when not all of them.
  (int, int)? get _selectedBars {
    final s = _player.settings;
    return s.hasRange ? (s.fromMeasure ?? 0, s.toMeasure ?? _score.measures.length - 1) : null;
  }

  void _useTempo(int bpm) => _player.settings = _player.settings.copyWith(tempoScale: _tempo.scale(bpm));

  Widget? _noteInfo() {
    final hit = _picked;
    if (hit == null) return null;
    final item = _exercise.hasItems && _item == null ? _itemOfMeasure(hit.measureIndex) : null;
    final looping = _isLooping(hit.measureIndex);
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
          if (s.playNotes != (_scratchNotes ?? settings.playNotes)) _setPlayNotes(s.playNotes);
          if (s.clickPattern != settings.clickPattern) settings.clickPattern = s.clickPattern;
        },
        syncOffsetMs: settings.syncOffsetMs,
        onSyncOffsetChanged: (ms) => settings.syncOffsetMs = ms,
        instruments: instrumentsIn(_score),
        mix: _sounds.mix,
        onMixChanged: (mix) {
          _sounds.mix = mix;
          _player.refreshSounds();
        },
        onLevelsChanged: (levels) => settings.instrumentLevels = levels,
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
        child: ListenableBuilder(
          listenable: _player,
          builder: (context, _) => DrumNotationView(
            score: _score,
            style: style,
            mode: settings.layout,
            controller: _controller,
            onTap: _onTap,
            selectedBars: _selectedBars,
            onSelectBars: _score.measures.length > 1 ? _loopBars : null,
            enableZoom: false,
          ),
        ),
      ),
    );
    final notationWithInfo = Stack(
      children: [
        Positioned.fill(child: notation),
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: ListenableBuilder(
            listenable: _player,
            builder: (context, _) {
              final info = _noteInfo();
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0, 0.15), end: Offset.zero).animate(animation),
                    child: child,
                  ),
                ),
                child: info == null ? const SizedBox.shrink() : KeyedSubtree(key: const ValueKey('info'), child: info),
              );
            },
          ),
        ),
      ],
    );
    final saved = _saved;
    final panel = VariationPanel(
      exercise: _exercise,
      note: widget.note,
      applied: _applied,
      custom: _custom,
      customOn: _customOn,
      error: _error,
      wide: wide,
      history: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PracticeSummary(version: _version, onUseTempo: _useTempo),
          HomeworkLink(exercise: _exercise, clickSound: widget.clickSound),
        ],
      ),
      onToggle: _toggleVariation,
      onEditCustom: _exercise.supportsVariations ? _editCustom : null,
      onToggleCustom: _toggleCustom,
      onClear: _applied.isEmpty && _custom.isEmpty ? null : _clearVariations,
      onSave: _user != null && (_applied.isNotEmpty || _hasCustom) && _error == null ? _saveChanges : null,
      onManage: _user == null ? null : _manageVariation,
      onEditExercise: saved == null ? null : () => _editExercise(saved),
      onDeleteExercise: saved == null ? null : () => _deleteExercise(saved),
    );
    final picker = _exercise.hasItems
        ? ItemPicker(items: _exercise.items, selected: _item, onSelect: _selectItem)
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
        Shortcut.drumSounds: (_) => _setPlayNotes(!_player.settings.playNotes),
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
          ListenableBuilder(
            listenable: _player,
            builder: (context, _) => TransportBar(
              player: _player,
              controller: _controller,
              tempo: _tempo,
              onPlayPause: _togglePlay,
              onPlayAllBars: _playAllBars,
              onPlayNotes: _setPlayNotes,
              onOpenPractice: _openPractice,
            ),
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
