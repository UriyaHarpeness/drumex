import 'package:drum_notation/drum_notation.dart';
import 'package:material_ui/material_ui.dart';

import '../library/demos.dart';
import '../library/instruments.dart';
import '../library/variation.dart';
import 'figures.dart';
import 'gradual_column.dart';
import 'help_page.dart';
import 'lingo.dart';
import 'variation_highlight.dart';

/// Instruments by family, as the reference lists them.
const instrumentGroups = <(String, List<String>)>[
  (
    'Cymbals',
    [Drums.hihat, Drums.ride, Drums.rideBell, Drums.crash, Drums.crash2, Drums.splash, Drums.china, Drums.stack],
  ),
  ('Drums', [Drums.snare, Drums.highTom, Drums.midTom, Drums.lowTom, Drums.floorTom, Drums.floorTom2]),
  ('Feet', [Drums.bass, Drums.bass2, Drums.hihatFoot, Drums.hihatFootSplash]),
  ('Percussion', [Drums.cowbell, Drums.woodblock, Drums.tambourine, Drums.clap]),
  ('Practice pad', [Drums.rightHand, Drums.leftHand]),
];

/// Tab characters and the strokes they write.
const _strokes = <ReferenceRow>[
  (example: '.  -', meaning: 'Nothing.'),
  (example: 'x', meaning: 'A normal note.'),
  (example: 'X', meaning: 'Accented (any capital letter accents its stroke).'),
  (example: 'g', meaning: 'Ghost note.'),
  (example: 'f  d', meaning: 'Flam, drag.'),
  (example: 'z', meaning: 'Buzz roll.'),
  (example: 'r  c', meaning: 'Rimshot, cross-stick.'),
  (example: 'o  +  h', meaning: 'Open, closed and half-open hi-hat (o is a normal note on drums).'),
  (example: 'b  k  e', meaning: 'Bell, choke and edge (cymbals).'),
];

const _amounts = <ReferenceRow>[
  (
    example: '16th, 8th, quarter, half, 1/8, 1/32, dotted 8th, triplet, 16th triplet, beat, 2 16ths',
    meaning: 'Durations.',
  ),
  (
    example: '8ths, 16ths, 32nds, triplets, 16th triplets, quintuplets, septuplets',
    meaning: 'Grids; "sextuplets" are 16th triplets.',
  ),
  (example: 'ppp, pp, p, mp, mf, f, ff, fff, sfz', meaning: 'Dynamics.'),
];

const _example = 'accent on sn\nadd sn on every 16th\nsticking rl\ndouble plain sn by 1/32';

/// A part of the reference, with the rows that match the search.
typedef _Section = ({String title, String? note, List<Widget> rows});

/// The language of custom changes: names of one's own, every change with what it does to a beat,
/// instruments with their names and where they are written, kinds of notes, and positions.
class ChangesReference extends StatefulWidget {
  const ChangesReference({super.key});

  @override
  State<ChangesReference> createState() => _ChangesReferenceState();
}

class _ChangesReferenceState extends State<ChangesReference> {
  final _search = TextEditingController();
  final _scroll = ScrollController();

  /// Where each section is, by its title.
  final _keys = <String, GlobalKey>{};

  final _column = GlobalKey<GradualColumnState>();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _search.addListener(() {
      final query = _search.text.trim().toLowerCase();
      if (query == _query) return;
      setState(() => _query = query);
      _column.currentState?.restart();
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _jumpTo(String title) async {
    _column.currentState?.complete();
    await WidgetsBinding.instance.endOfFrame;
    final section = _keys[title]?.currentContext;
    if (section != null && section.mounted) {
      Scrollable.ensureVisible(section, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  List<_Section> _sections(Lingo? lingo, TextStyle mono) {
    final words = _query.split(RegExp(r'\s+'));
    // Every word has to be somewhere in the row, or in the title of its section.
    bool Function(String) matcher(String title) =>
        (text) => words.every('$title $text'.toLowerCase().contains);

    _Section section(String title, String? note, List<Widget> Function(bool Function(String) matches) rows) =>
        (title: title, note: note, rows: rows(matcher(title)));

    _Section table(String title, List<ReferenceRow> rows, {String? note, bool isTab = false}) =>
        section(title, note, (matches) {
          final found = [
            for (final r in rows)
              if (matches('${r.example} ${r.meaning}')) r,
          ];
          return [if (found.isNotEmpty) _Rows(rows: found, mono: mono, isTab: isTab)];
        });

    return [
      if (lingo != null && !lingo.isEmpty)
        section(
          'Your own names',
          'From the "lingo" of your library files. Used as a change, with an instrument: '
              '"${lingo.terms.first.name} on sn".',
          (matches) => [
            for (final term in lingo.terms)
              if (matches('${term.name} ${term.source}'))
                _NameEntry(key: ValueKey(term.name), term: term, lingo: lingo, mono: mono),
          ],
        ),
      section(
        'Every change',
        null,
        (matches) => [
          for (final h in variationReference)
            if (matches('${h.syntax} ${h.example} ${h.meaning}'))
              _ChangeEntry(key: ValueKey(h.example), help: h, mono: mono),
        ],
      ),
      section(
        'Instruments',
        'Any of the names works, in tabs and in changes. The staffs show where each is written on five lines '
            'and on two (hands and feet).',
        (matches) {
          final groups = [
            for (final (group, ids) in instrumentGroups)
              (
                group,
                [
                  for (final id in ids)
                    if (matches('$group ${_kit.instruments[id]?.name} ${instrumentAliases[id]?.join(' ')}')) id,
                ],
              ),
          ].where((g) => g.$2.isNotEmpty).toList();
          return [if (groups.isNotEmpty) _InstrumentTable(groups)];
        },
      ),
      table('Kinds of notes', noteKindReference, note: 'Before an instrument, these pick only some of its notes.'),
      table('Positions', positionReference, note: 'After "on" or "except", or straight after the instrument.'),
      table('Where', whereReference, note: 'Clauses that narrow a change; they combine.'),
      table('Durations, grids and dynamics', _amounts),
      table('Strokes in tabs', _strokes, note: 'The characters in a tab row, like "sn | x.g.X.g. |".', isTab: true),
    ].where((s) => s.rows.isNotEmpty).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mono = TextStyle(fontFamily: 'monospace', fontSize: 13, color: scheme.onSurface, height: 1.5);
    final sections = _sections(lingoOf(context), mono);
    return HelpColumn(
      controller: _scroll,
      header: _header(sections),
      children: [
        GradualColumn(
          key: _column,
          children: [
            if (_query.isEmpty) ..._intro(theme, mono),
            if (sections.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Text('Nothing matches "${_search.text.trim()}"', textAlign: TextAlign.center),
              ),
            for (final (:title, :note, :rows) in sections) ...[
              Padding(
                key: _keys[title] ??= GlobalKey(),
                padding: const EdgeInsets.only(top: 20, bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleLarge),
                    if (note != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(note, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                      ),
                  ],
                ),
              ),
              ...rows,
            ],
          ],
        ),
      ],
    );
  }

  Widget _header(List<_Section> sections) {
    final links = [
      for (final s in sections)
        ActionChip(
          label: Text(s.title),
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onPressed: () => _jumpTo(s.title),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        TextField(
          controller: _search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Search: ghost, every, ride',
            isDense: true,
            border: const OutlineInputBorder(),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(tooltip: 'Clear', icon: const Icon(Icons.clear), onPressed: _search.clear),
          ),
        ),
        const SizedBox(height: 8),
        // On a wide window all of them fit; on a phone they are one line to swipe.
        if (hasRoomForTwo(context))
          Wrap(spacing: 6, runSpacing: 6, children: links)
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(spacing: 6, children: links),
          ),
        const SizedBox(height: 8),
      ],
    );
  }

  List<Widget> _intro(ThemeData theme, TextStyle mono) => [
    Text(
      'Custom changes ("Write your own" under Variations) are plain text, one change per line, applied top '
      'to bottom. Each line starts with what to do, then which notes, then where. For example, over a '
      'reading page:',
      style: theme.textTheme.bodyMedium,
    ),
    const SizedBox(height: 10),
    _CodeBlock(child: Text.rich(highlightVariation(_example, theme.colorScheme, style: mono))),
    const SizedBox(height: 6),
    Wrap(
      spacing: 12,
      children: [
        const Text('Colors:'),
        for (final (meaning, style) in variationLegend(theme.colorScheme)) Text(meaning, style: style),
      ],
    ),
    const SizedBox(height: 10),
    Text(
      'This accents the written snare notes, fills every other 16th with plain snare notes, sticks them '
      'right-left, and doubles only the plain ones into 32nds, so the accents stay single strokes.',
      style: theme.textTheme.bodyMedium,
    ),
  ];
}

/// A name with what it stands for, in words and in notes.
class _NameEntry extends StatelessWidget {
  final Term term;
  final Lingo lingo;
  final TextStyle mono;

  const _NameEntry({super.key, required this.term, required this.lingo, required this.mono});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final use = '${term.name} on sn';
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: SelectableText.rich(highlightVariation(use, scheme, style: mono, lingo: lingo)),
            ),
            const SizedBox(width: 8),
            TryItButton(exercise: () => demoForNames(lingo), changes: use),
          ],
        ),
        SelectableText.rich(highlightVariation(term.on('sn'), scheme, style: mono.copyWith(fontSize: 11))),
      ],
    );
    final figure = NameFigure(term, 'sn');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: hasRoomForTwo(context)
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: text),
                const SizedBox(width: 24),
                Expanded(flex: 3, child: figure),
              ],
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [text, figure]),
    );
  }
}

class _CodeBlock extends StatelessWidget {
  final Widget child;

  const _CodeBlock({required this.child});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(8),
    ),
    child: child,
  );
}

/// Examples and their meaning, one per row.
class _Rows extends StatelessWidget {
  final List<ReferenceRow> rows;
  final TextStyle mono;

  /// Characters of a tab rather than parts of a change.
  final bool isTab;

  const _Rows({required this.rows, required this.mono, this.isTab = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Table(
      columnWidths: const {0: FlexColumnWidth(2), 1: FlexColumnWidth(3)},
      defaultVerticalAlignment: TableCellVerticalAlignment.top,
      border: TableBorder(horizontalInside: BorderSide(color: theme.dividerColor.withValues(alpha: 0.3))),
      children: [
        for (final r in rows)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 6, 16, 6),
                child: isTab
                    ? SelectableText(r.example, style: mono)
                    : SelectableText.rich(
                        highlightVariation(r.example, theme.colorScheme, style: mono, fragment: true),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text.rich(
                  highlightQuotes(r.meaning, theme.colorScheme, code: mono),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _ChangeEntry extends StatelessWidget {
  final VariationHelp help;
  final TextStyle mono;

  const _ChangeEntry({super.key, required this.help, required this.mono});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectableText.rich(highlightSyntax(help.syntax, theme.colorScheme, style: mono)),
          Text.rich(highlightQuotes(help.meaning, theme.colorScheme, code: mono), style: theme.textTheme.bodyMedium),
          Row(
            children: [
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: 'e.g.  ', style: theme.textTheme.bodySmall),
                      highlightVariation(help.example, theme.colorScheme, style: mono),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TryItButton(exercise: () => demoFor(help.example), changes: help.example),
            ],
          ),
          ChangeFigure(help.example),
        ],
      ),
    );
  }
}

final _kit = DrumKit.standard();
final _kitOnTwoLines = _kit.onTwoLines();

/// Instruments by family: where it is written on five and on two lines, and its names.
class _InstrumentTable extends StatelessWidget {
  final List<(String, List<String>)> groups;

  const _InstrumentTable(this.groups);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final small = theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: 60,
              child: Text('5 lines', textAlign: TextAlign.center, style: small),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 60,
              child: Text('2 lines', textAlign: TextAlign.center, style: small),
            ),
          ],
        ),
        for (final (group, ids) in groups) ...[
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 2),
            child: Text(group, style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary)),
          ),
          for (final id in ids)
            if (_kit.instruments[id] case final def?)
              Container(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.3))),
                ),
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    SizedBox(
                      width: 60,
                      child: Center(
                        child: InstrumentPreview(instrument: def, staffSpace: 8, color: scheme.onSurface),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 60,
                      child: Center(
                        child: InstrumentPreview(
                          instrument: _kitOnTwoLines[id],
                          staffLines: 2,
                          staffSpace: 8,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(child: Text(def.name, style: theme.textTheme.titleSmall)),
                              const SizedBox(width: 8),
                              Text(def.voice == Voice.down ? 'feet' : 'hands', style: small),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final name in instrumentAliases[id] ?? const <String>[])
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: scheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    name,
                                    style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: scheme.tertiary),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ],
    );
  }
}
