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

/// Content at a readable width, centered. All of it is laid out at once: a lazy list guesses the height
/// of what it hasn't built, and the scrollbar would change its size while scrolling.
class HelpColumn extends StatelessWidget {
  final List<Widget> children;

  const HelpColumn({super.key, required this.children});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ),
    ),
  );
}

const _guide = [
  (
    Icons.home_outlined,
    'Find something to practice',
    [
      'Homework from your teacher comes first, with the tempo and variations to use; “All homework” has every '
          'lesson, and every page with the lessons it was in. Below it are the collections, grouped by what they work on. Search finds exercises '
          'by title, tag or level.',
      'To add homework, press + next to it: pick the book and pages, the tempo, and the changes to play. The menu of a '
          'lesson you added edits, moves or deletes it.',
    ],
  ),
  (
    Icons.play_circle_outline,
    'Play along',
    [
      'Play starts after a bar of count-in. The cursor follows the music; tap any note to continue from '
          'there and to see what it is. The note info stays open while you tap other notes; its arrows (or ← '
          'and →) step from note to note, and it can loop just that bar.',
      'To match a tempo you hear, tap it: press Tap next to the tempo in Practice settings (or the T key) along with the beat a few times.',
      'The bar at the bottom turns the drum sounds, the loop and the metronome click on and off. Practice '
          'settings hold the rest: tempo, which bars to play, speeding up on each loop, the count-in (clicked '
          'or spoken), the volume of each instrument, the click (its sound, its volume, and the level of every count, so '
          '7/8 can click on just its beats or on all 7; kept for each time signature), a gap click that drops out for a few bars to test your time, and '
          'a timing correction if the click feels late.',
      'To play only some bars, drag over them on the music (on a touch screen, hold first, then drag). The '
          '× in the bar at the bottom goes back to all of them.',
      'Speeding up can wait for several loops at each tempo, and stop at a target. With the drum sounds '
          'on, every instrument has its own volume, mute and solo: mute the part you are playing yourself.',
    ],
  ),
  (
    Icons.insights_outlined,
    'Practice history',
    [
      'The app keeps the tempos you played each exercise at, separately for every choice of variations. The '
          'exercise shows the last and the fastest one; tap either to practice at that tempo again. History '
          'has the days and a chart. Only passes from the first bar to the last of what you picked count, '
          'and the app can\'t hear you: it knows what you played along to, not how it went.',
      'It goes by the notes: writing the same changes in other words keeps the history.',
    ],
  ),
  (
    Icons.layers_outlined,
    'Variations',
    [
      'Variations change an exercise: another time signature, half time, accents, different sticking and '
          'more. They stack in the order you pick them; the number on each one shows its place. "Write your '
          'own" lets you write your own steps; "Writing changes" above lists every instrument, kind of note, '
          'position and change.',
      'While you write, the row under the text suggests what can come next; tap a suggestion, or press Tab '
          'for the first. A line that works but changes nothing gets a warning that says why.',
    ],
  ),
  (
    Icons.edit_note,
    'Your own exercises and variations',
    [
      'Save… next to the variations keeps your changes, as a variation of the exercise or as a new exercise. '
          'The pencil button on the home page writes an exercise from scratch.',
      'They are kept in the app, on this device. To back them up or share them, export them from the same '
          'button: the file is a library file like any other.',
    ],
  ),
  (
    Icons.menu_book_outlined,
    'Book pages',
    [
      'A page with several numbered exercises opens on the whole page. Pick a number to practice just '
          'that one; the arrows step through All, 1, 2 and so on.',
    ],
  ),
  (
    Icons.tune_outlined,
    'How the music looks',
    [
      'The display menu zooms, and shows or hides counts, sticking and the legend. It can write the drum '
          'set on two lines, the hands on one and the feet on the other, as many groove books do (a book can make that its default). It can keep beams '
          'straight, put everything on one long line, give every bar the same width, space notes by time, '
          'and change the cursor. You can also zoom by pinching, or with Cmd/Ctrl and the scroll wheel.',
    ],
  ),
  (
    Icons.folder_outlined,
    'Your own library',
    [
      'Choose a folder of library files (.yaml) with the folder button on the home page. Its files are '
          'added to the built-in ones, and the app reloads them whenever they change, so you can edit '
          'an exercise and see it straight away. Problems in the files show up behind the warning icon.',
      'The file format is described in docs/authoring.md in the DrumEx repository.',
    ],
  ),
  (Icons.ios_share, 'Share', ['Export the music as an image, or print it or save it as a PDF, from the share button.']),
];

class _Guide extends StatelessWidget {
  const _Guide();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HelpColumn(
      children: [
        for (final (icon, title, paragraphs) in _guide)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleMedium),
                      for (final p in paragraphs)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(p, style: theme.textTheme.bodyMedium),
                        ),
                    ],
                  ),
                ),
              ],
            ),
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
