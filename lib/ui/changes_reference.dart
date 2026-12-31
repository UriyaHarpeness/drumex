import 'package:drum_notation/drum_notation.dart';
import 'package:material_ui/material_ui.dart';

import '../library/instruments.dart';
import '../library/variation.dart';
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

/// The language of custom changes: instruments with their names and where they are written,
/// kinds of notes, positions, and every change.
class ChangesReference extends StatelessWidget {
  const ChangesReference({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lingo = lingoOf(context);
    final mono = TextStyle(fontFamily: 'monospace', fontSize: 13, color: scheme.onSurface, height: 1.5);
    Widget heading(String text, [String? note]) => Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: theme.textTheme.titleLarge),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(note, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
            ),
        ],
      ),
    );
    return HelpColumn(
      children: [
        Text(
          'Custom changes ("Write your own" under Variations) are plain text, one change per line, applied top '
          'to bottom. Each line starts with what to do, then which notes, then where. For example, over a '
          'reading page:',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 10),
        _CodeBlock(child: Text.rich(highlightVariation(_example, scheme, style: mono))),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          children: [
            const Text('Colors:'),
            for (final (meaning, style) in variationLegend(scheme)) Text(meaning, style: style),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'This accents the written snare notes, fills every other 16th with plain snare notes, sticks them '
          'right-left, and doubles only the plain ones into 32nds, so the accents stay single strokes.',
          style: theme.textTheme.bodyMedium,
        ),
        if (lingo != null && !lingo.isEmpty) ...[
          heading(
            'Your own names',
            'From the "lingo" of your library files. Used as a change, with an instrument: '
                '"${lingo.terms.first.name} on sn".',
          ),
          for (final term in lingo.terms)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText.rich(highlightVariation('${term.name} on sn', scheme, style: mono, lingo: lingo)),
                  Padding(
                    padding: const EdgeInsets.only(left: 16),
                    child: SelectableText.rich(highlightVariation(term.on('sn'), scheme, style: mono)),
                  ),
                ],
              ),
            ),
        ],
        heading(
          'Instruments',
          'Any of the names works, in tabs and in changes. The staffs show where each is written on five lines '
              'and on two (hands and feet).',
        ),
        const _InstrumentTable(),
        heading('Kinds of notes', 'Before an instrument, these pick only some of its notes.'),
        _Rows(rows: noteKindReference, mono: mono),
        heading('Strokes in tabs', 'The characters in a tab row, like "sn | x.g.X.g. |".'),
        _Rows(rows: _strokes, mono: mono, isTab: true),
        heading('Positions', 'After "on" or "except", or straight after the instrument.'),
        _Rows(rows: positionReference, mono: mono),
        heading('Where', 'Clauses that narrow a change; they combine.'),
        _Rows(rows: whereReference, mono: mono),
        heading('Durations, grids and dynamics'),
        _Rows(rows: _amounts, mono: mono),
        heading('Every change'),
        for (final h in variationReference) _ChangeEntry(help: h, mono: mono),
      ],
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

  const _ChangeEntry({required this.help, required this.mono});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText.rich(highlightSyntax(help.syntax, theme.colorScheme, style: mono)),
          Text.rich(highlightQuotes(help.meaning, theme.colorScheme, code: mono), style: theme.textTheme.bodyMedium),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: 'e.g.  ', style: theme.textTheme.bodySmall),
                highlightVariation(help.example, theme.colorScheme, style: mono),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Every instrument by family: where it is written on five and on two lines, and its names.
class _InstrumentTable extends StatelessWidget {
  const _InstrumentTable();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final five = DrumKit.standard();
    final two = five.onTwoLines();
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
        for (final (group, ids) in instrumentGroups) ...[
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 2),
            child: Text(group, style: theme.textTheme.titleSmall?.copyWith(color: scheme.primary)),
          ),
          for (final id in ids)
            if (five.instruments[id] case final def?)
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
                          instrument: two[id],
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
                              Text(def.name, style: theme.textTheme.titleSmall),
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
