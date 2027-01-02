import 'package:drum_notation/drum_notation.dart';
import 'package:material_ui/material_ui.dart';

import '../app_settings.dart';
import '../library/demos.dart';
import '../library/library.dart';
import '../library/pattern.dart';
import '../library/variation.dart';
import 'exercise_page.dart';
import 'sounds_tab.dart';

/// Music as an illustration: small, with its counts, and nothing to interact with.
class NotationFigure extends StatelessWidget {
  final Score score;
  final bool showTempo;

  const NotationFigure(this.score, {super.key, this.showTempo = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = AppScope.of(context);
    return DrumNotationView(
      score: score,
      scrollable: false,
      enableZoom: false,
      shrinkToFit: true,
      style: NotationStyle(
        staffSpace: 6,
        showHeader: false,
        showTempo: showTempo,
        showMeasureNumbers: false,
        showCounts: true,
        slopedBeams: settings.notationStyle(theme.brightness).slopedBeams,
        padding: const EdgeInsets.symmetric(vertical: 4),
      ).withColors(NotationColors.of(theme.brightness)).copyWith(backgroundColor: Colors.transparent),
    );
  }
}

Score _scoreOf(Pattern pattern, BuildContext context) =>
    pattern.withHandsView(HandsView.auto).toScore(staff: AppScope.of(context).drumStaffFor(null));

/// The rhythm a name stands for; nothing when it can't be shown.
class NameFigure extends StatefulWidget {
  final Term term;
  final String? instrument;

  const NameFigure(this.term, [this.instrument, Key? key]) : super(key: key);

  @override
  State<NameFigure> createState() => _NameFigureState();
}

class _NameFigureState extends State<NameFigure> {
  late Pattern? _rhythm = rhythmOf(widget.term, widget.instrument);

  @override
  void didUpdateWidget(NameFigure old) {
    super.didUpdateWidget(old);
    if (old.term != widget.term || old.instrument != widget.instrument) {
      _rhythm = rhythmOf(widget.term, widget.instrument);
    }
  }

  @override
  Widget build(BuildContext context) => switch (_rhythm) {
    final rhythm? => NotationFigure(_scoreOf(rhythm, context)),
    null => const SizedBox.shrink(),
  };
}

/// A beat before and after [example]: side by side when there is room.
class ChangeFigure extends StatefulWidget {
  final String example;

  const ChangeFigure(this.example, {super.key});

  @override
  State<ChangeFigure> createState() => _ChangeFigureState();
}

class _ChangeFigureState extends State<ChangeFigure> {
  late final Pattern _before = demoFor(widget.example).patterns().single;
  late final Pattern _after = demoFor(widget.example).patterns(custom: widget.example).single;

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.labelSmall;
    final showTempo = _before.tempo != _after.tempo || _before.swing != _after.swing;
    Widget figure(String name, Pattern pattern) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(name, style: label),
        NotationFigure(_scoreOf(pattern, context), showTempo: showTempo),
      ],
    );
    final before = figure('Before', _before);
    final after = figure('After', _after);
    if (!hasRoomForTwo(context)) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [before, after]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: before),
        const SizedBox(width: 24),
        Expanded(child: after),
      ],
    );
  }
}

/// Whether two figures, or a figure and its text, fit next to each other.
bool hasRoomForTwo(BuildContext context) => MediaQuery.sizeOf(context).width >= 640;

/// Opens [exercise] with [changes], to hear and edit. Nothing about it is kept.
class TryItButton extends StatelessWidget {
  final Exercise Function() exercise;
  final String changes;

  const TryItButton({super.key, required this.exercise, required this.changes});

  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.play_arrow, size: 18),
    label: Text('Try it', semanticsLabel: 'Try "$changes"'),
    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
    onPressed: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ExercisePage(
          exercise: exercise(),
          clickSound: SoundScope.of(context),
          initialCustom: changes,
          isScratch: true,
        ),
      ),
    ),
  );
}
