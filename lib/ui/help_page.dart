import 'package:material_ui/material_ui.dart';

import 'changes_reference.dart';
import 'shortcuts.dart';
import 'sounds_tab.dart';

enum HelpTab { guide, changes, sounds, shortcuts, about }

Route<void> helpRoute([HelpTab tab = HelpTab.guide]) => MaterialPageRoute<void>(
  builder: (_) => HelpPage(initialTab: tab),
  settings: RouteSettings(name: 'help', arguments: tab),
);

/// Opens the help on [tab]; when the help is already open on another tab, opens that one instead.
void showHelp(NavigatorState navigator, [HelpTab tab = HelpTab.guide]) {
  RouteSettings? top;
  navigator.popUntil((route) {
    top = route.settings;
    return true;
  });
  if (top?.name != 'help') {
    navigator.push(helpRoute(tab));
  } else if (top?.arguments != tab) {
    navigator.pushReplacement(helpRoute(tab));
  }
}

/// Opens the help on the shortcuts or guide page.
class HelpButton extends StatelessWidget {
  const HelpButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Help (F1), keyboard shortcuts (?)',
    icon: const Icon(Icons.help_outline),
    onPressed: () => showHelp(Navigator.of(context)),
  );
}

/// A guide to the app, every keyboard shortcut, and about.
class HelpPage extends StatelessWidget {
  final HelpTab initialTab;

  const HelpPage({super.key, this.initialTab = HelpTab.guide});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: HelpTab.values.length,
    initialIndex: initialTab.index,
    child: GoBackOnEscape(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Help'),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.center,
            tabs: [
              Tab(text: 'Guide'),
              Tab(text: 'Writing changes'),
              Tab(text: 'Sounds'),
              Tab(text: 'Keyboard shortcuts'),
              Tab(text: 'About'),
            ],
          ),
        ),
        body: const TabBarView(children: [_Guide(), ChangesReference(), SoundsTab(), _ShortcutList(), _About()]),
      ),
    ),
  );
}

/// Content at a readable width, centered. None of it is lazy: a lazy list guesses the height of what it
/// hasn't built, and the scrollbar would change its size while scrolling.
class HelpColumn extends StatelessWidget {
  /// Stays in view above the rest.
  final Widget? header;
  final ScrollController? controller;
  final List<Widget> children;

  const HelpColumn({super.key, this.header, this.controller, required this.children});

  static Widget _centered(Widget child) => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: child),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final content = SingleChildScrollView(
      controller: controller,
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: _centered(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
    );
    final header = this.header;
    if (header == null) return content;
    return Column(
      children: [
        _centered(header),
        const Divider(height: 1),
        Expanded(child: content),
      ],
    );
  }
}

/// The guide: topics, each a few points that start with what they are about.
const _guide = <(IconData, String, List<(String, String)>)>[
  (
    Icons.home_outlined,
    'Find something to practice',
    [
      ('Homework', 'comes first, with the tempo and variations to use.'),
      ('All homework', 'has every lesson, and every page with the lessons it was in.'),
      (
        'Add homework',
        'with + next to it: pick the book and pages, the tempo, and the changes to play. The menu of a '
            'lesson you added edits, moves or deletes it.',
      ),
      ('Collections', 'are below, grouped by what they work on.'),
      ('Search', 'finds exercises by title, tag or level.'),
    ],
  ),
  (
    Icons.play_circle_outline,
    'Play along',
    [
      ('Play', 'starts after a bar of count-in, and the cursor follows the music.'),
      (
        'Tap a note',
        'to continue from there and see what it is. The arrows of its info (or ← and →) step from note to '
            'note, and it can loop just that bar.',
      ),
      (
        'Play some bars',
        'by dragging over them (on a touch screen, hold first, then drag). The × in the bar at the '
            'bottom goes back to all of them.',
      ),
      ('The bar at the bottom', 'turns the drum sounds, the loop and the metronome click on and off.'),
    ],
  ),
  (
    Icons.speed_outlined,
    'Practice settings',
    [
      ('Tap a tempo', 'you hear: press Tap next to the tempo (or the T key) along with the beat a few times.'),
      ('Speed up', 'on each loop, or after several at each tempo, and stop at a target.'),
      (
        'Volume, mute and solo',
        'for every instrument, with the drum sounds on. Mute the part you are playing yourself.',
      ),
      ('The count-in', 'can be clicked or spoken.'),
      (
        'The click',
        'has its own sound, volume, and level for every count, kept for each time signature: 7/8 can click '
            'on just its beats, or on all 7.',
      ),
      ('Gap click', 'drops out for a few bars, to test your time.'),
      ('Click timing', 'corrects a click that feels late.'),
    ],
  ),
  (
    Icons.insights_outlined,
    'Practice history',
    [
      (
        'Last and fastest',
        'tempos are shown on the exercise, separately for every choice of variations. Tap one to '
            'practice at it again.',
      ),
      ('History', 'has the days and a chart.'),
      (
        'What counts',
        'is a pass from the first bar to the last of what you picked. The app can\'t hear you: it knows '
            'what you played along to, not how it went.',
      ),
      ('Other words, same notes', 'keep the same history.'),
    ],
  ),
  (
    Icons.layers_outlined,
    'Variations',
    [
      ('Variations', 'change an exercise: another time signature, half time, accents, different sticking and more.'),
      ('They stack', 'in the order you pick them; the number on each one shows its place.'),
      ('Write your own', 'to change it any way you like. "Writing changes" above has everything you can write.'),
      ('The eye', 'on your changes turns them off and on again, without losing what you wrote.'),
      ('Suggestions', 'under the text show what can come next; tap one, or press Tab for the first.'),
      ('A warning', 'says why, when a line works but changes nothing.'),
      (
        'Names of your own',
        'for common changes come from your library files. The info button next to changes that '
            'use them shows what they stand for.',
      ),
    ],
  ),
  (
    Icons.edit_note,
    'Your own exercises and variations',
    [
      ('Save…', 'next to the variations keeps your changes, as a variation of the exercise or as a new exercise.'),
      ('Write an exercise', 'from scratch with the pencil button on the home page.'),
      (
        'Back up',
        'them from the same button, together with your practice history: they are only kept in the app, on this '
            'device. Restoring a backup only adds what is missing, so it also brings them to another device.',
      ),
      ('Export', 'them, also from there, as a library file like any other.'),
    ],
  ),
  (
    Icons.menu_book_outlined,
    'Book pages',
    [
      ('The whole page', 'opens first, when it has several numbered exercises.'),
      ('Pick a number', 'to practice just that one; the arrows step through All, 1, 2 and so on.'),
    ],
  ),
  (
    Icons.tune_outlined,
    'How the music looks',
    [
      ('The display menu', 'zooms, and shows or hides counts, sticking and the legend.'),
      (
        'Two lines',
        'write the drum set with the hands on one and the feet on the other, as many groove books do (a '
            'book can make that its default).',
      ),
      (
        'Layout',
        'can keep beams straight, put everything on one long line, give every bar the same width, space '
            'notes by time, and change the cursor.',
      ),
      ('Zoom', 'by pinching too, or with Cmd/Ctrl and the scroll wheel.'),
    ],
  ),
  (
    Icons.folder_outlined,
    'Your own library',
    [
      (
        'Choose a folder',
        'of library files (.yaml) with the folder button on the home page. They are added to the '
            'built-in ones.',
      ),
      ('Changes show right away:', 'the app reloads the files whenever they are saved.'),
      ('Problems', 'in the files show up behind the warning icon.'),
      ('The format', 'is described in docs/authoring.md in the DrumEx repository.'),
    ],
  ),
  (Icons.ios_share, 'Share', [('The share button', 'exports the music as an image, prints it, or saves it as a PDF.')]),
];

class _Guide extends StatelessWidget {
  const _Guide();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HelpColumn(
      children: [
        for (final (icon, title, points) in _guide)
          ExpansionTile(
            leading: Icon(icon, color: theme.colorScheme.primary),
            title: Text(title),
            shape: const Border(),
            childrenPadding: const EdgeInsets.fromLTRB(56, 0, 16, 12),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (lead, rest) in points)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: lead,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(text: ' $rest'),
                      ],
                    ),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _ShortcutList extends StatelessWidget {
  const _ShortcutList();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HelpColumn(
      children: [
        for (final group in Shortcut.groups) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 8),
            child: Text(group.title, style: theme.textTheme.titleMedium),
          ),
          for (final s in group.shortcuts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  SizedBox(width: 180, child: KeyCaps(s.keys)),
                  Expanded(child: Text(s.action)),
                ],
              ),
            ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// "Cmd F or /" drawn as keys, with "or" and "/" between alternatives as plain text.
class KeyCaps extends StatelessWidget {
  final String keys;

  const KeyCaps(this.keys, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = keys.split(' ');
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final (i, t) in tokens.indexed)
          if (t == 'or' || t == '…' || (t == '/' && i > 0 && i < tokens.length - 1))
            Text(t, style: theme.textTheme.bodySmall)
          else
            Container(
              constraints: const BoxConstraints(minWidth: 26),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(5),
                border: Border(bottom: BorderSide(color: scheme.outlineVariant, width: 2)),
              ),
              child: Text(t, textAlign: TextAlign.center, style: theme.textTheme.labelMedium),
            ),
      ],
    );
  }
}

class _About extends StatelessWidget {
  const _About();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HelpColumn(
      children: [
        const SizedBox(height: 16),
        Center(
          child: Image.asset('assets/images/icon.png', width: 96, height: 96, filterQuality: FilterQuality.medium),
        ),
        const SizedBox(height: 12),
        Text('DrumEx', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(
          'Drum exercises to read and play along with: grooves, rudiments and book pages, with variations, '
          'a metronome and drum sounds.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 24),
        Center(
          child: OutlinedButton(
            onPressed: () => showLicensePage(
              context: context,
              applicationName: 'DrumEx',
              applicationIcon: Padding(
                padding: const EdgeInsets.all(8),
                child: Image.asset('assets/images/icon.png', width: 64, height: 64),
              ),
            ),
            child: const Text('Open-source licenses'),
          ),
        ),
      ],
    );
  }
}
