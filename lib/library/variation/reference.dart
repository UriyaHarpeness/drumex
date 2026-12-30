/// What the variation language can do, as shown in the editor and the help.
library;

/// One entry of the variation reference shown in the editor and the authoring guide.
typedef VariationHelp = ({String syntax, String example, String meaning});

const variationReference = <VariationHelp>[
  (
    syntax: 'time <meter> [continuous]',
    example: 'time 6/8',
    meaning: 'Rewrite in another meter. Beats map one to one; straight subdivisions become triplet feel and back. "continuous" lets the pattern run across barlines instead of restarting every bar.',
  ),
  (syntax: 'tempo <bpm> | tempo +10 | tempo 80%', example: 'tempo 70', meaning: 'Set or change the tempo.'),
  (syntax: 'swing [16ths] | straight', example: 'swing', meaning: 'Swing the 8ths (or 16ths), or play straight.'),
  (
    syntax: 'replace <inst> with <inst> [where]',
    example: 'replace hh with ride',
    meaning: 'Move notes to another instrument.',
  ),
  (
    syntax: 'replace <inst> with <inst>, <inst>... [in turn]',
    example: 'replace accented sn with t1, t2, ft in turn',
    meaning: 'Take turns: the first note goes to the first drum, the next to the second, and so on, across barlines.',
  ),
  (
    syntax: 'accent, ghost [inst] in turn [where]',
    example: 'accent, ghost sn in turn',
    meaning:
        'Take turns between changes: accent the first note, ghost the second, accent the third… Works with any '
        'number of techniques; "-" leaves a note as it is ("accent, -, - sn in turn").',
  ),
  (
    syntax: 'add <inst>, <inst>... in turn on <positions>',
    example: 'add hh, open hh, hf in turn on every 1/32',
    meaning: 'Take turns between added notes, one at each position; "-" leaves a position empty.',
  ),
  (
    syntax: 'replace left-hand <inst> with <inst>',
    example: 'replace left-hand sn with ft',
    meaning: 'Move one hand around the kit (after a sticking, or with the sticking row of a tab).',
  ),
  (syntax: 'swap <inst> and <inst>', example: 'swap sn and bd', meaning: 'Exchange two instruments.'),
  (
    syntax: 'add [buzz|flam|ghost|accented|...] <inst> on <positions> [in <bars>]',
    example: 'add hf on 2 and 4',
    meaning: 'Add notes. "add crash with bd in bar 1" adds them where the bass drum plays.',
  ),
  (
    syntax: 'add <inst> on every <inst> | <duration> after/before <position>',
    example: 'add sn 1/16 after every bd',
    meaning: 'Positions can follow another instrument ("on every snare", "on every other bd"), and be moved by a duration ("an 8th before 3").',
  ),
  (
    syntax: 'add <inst> on <slots> of every <group> | on every <group> at <slots>',
    example: 'add bd on 1, 3 and 4 of every 5/16',
    meaning:
        'Repeat a figure in groups that run across barlines: the 1st, 3rd and 4th 16th of every five 16ths. '
        'Same as "on every 5/16 at 1/16, 3/16 and 4/16". A group cut off by the end of the pattern keeps only '
        'the notes that fit; add "repeat 5" first to make the groups line up.',
  ),
  (syntax: 'remove [inst] [where]', example: 'remove bd on 3', meaning: 'Take notes out.'),
  (
    syntax: '<change> [kind] <inst>',
    example: 'double plain sn by 1/32',
    meaning:
        'Pick notes by what they are: plain, accented, unaccented, ghost, flam, buzz, open, rimshot… '
        '"accent on sn", then "add sn every 16th", then "double plain sn by 1/32" doubles only the added notes.',
  ),
  (syntax: 'keep only <insts>', example: 'keep only hh, sn', meaning: 'Remove every other instrument.'),
  (
    syntax: 'accent | ghost | unaccent [inst] [where]',
    example: 'accent every 3rd note',
    meaning: 'Dynamics. Positions like "every 3rd note" count across barlines.',
  ),
  (
    syntax: 'open | close | half-open [inst] [where]',
    example: 'open hh on 4&',
    meaning: 'Hi-hat openings (hi-hat by default).',
  ),
  (
    syntax: 'flam | drag | ruff | buzz | rimshot | cross-stick | bell | choke [inst] [where]',
    example: 'flam sn on 2 and 4',
    meaning: 'Techniques.',
  ),
  (syntax: 'plain [inst] [where]', example: 'plain sn', meaning: 'Clear accents, ghosts and techniques.'),
  (
    syntax: 'crescendo | decrescendo [inst] [where] [from <dynamic>] [to <dynamic>]',
    example: 'crescendo in bar 2 from p to f',
    meaning: 'A hairpin from the first to the last selected note (hand notes when there are any).',
  ),
  (
    syntax: 'dynamic <ppp…fff> [inst] [where]',
    example: 'dynamic mf in bar 3',
    meaning: 'Write a dynamic on the first selected note, or on every "on" position.',
  ),
  (
    syntax: 'fill <grid> with [ghost|accented|buzz|...] <inst> [where]',
    example: 'fill 16ths with ghost sn',
    meaning: 'Put a note on every empty slot of the grid (empty in that hand or foot voice).',
  ),
  (
    syntax: 'double <inst> [by <duration>] [where]',
    example: 'double ghost sn by 1/32',
    meaning: 'Add a second note right after each one, in the same hand (a double stroke keeps its sticking).',
  ),
  (
    syntax: 'shift [inst] by <duration> [earlier]',
    example: 'shift bd by 16th',
    meaning: 'Move notes later (or earlier), wrapping around the pattern.',
  ),
  (syntax: 'half time | double time', example: 'half time', meaning: 'Play the pattern at half or double length.'),
  (
    syntax: 'play <grid> as <grid>',
    example: 'play 16ths as triplets',
    meaning: 'Keep the note order but put it on another grid; the pattern repeats until it lines up with the bar.',
  ),
  (
    syntax: 'sticking <RL...|name> [lead left] [where]',
    example: 'sticking paradiddle',
    meaning: 'Sticking for the hand notes: singles, doubles, paradiddle, double paradiddle, paradiddle-diddle, or letters. "sticking off" removes it.',
  ),
  (
    syntax: 'sticking natural [<grid>] [lead left]',
    example: 'sticking natural',
    meaning:
        'Hand to hand by where each note falls: right on the 16ths that land on a beat or an "and", left on '
        '"e" and "a", as if the hands kept moving in 16ths. "sticking natural 8ths" for an 8th-note motion.',
  ),
  (syntax: 'lead left', example: 'lead left', meaning: 'Swap R and L, and the notes of rh and lh.'),
  (syntax: 'repeat <n> | bars <a>-<b>', example: 'repeat 2', meaning: 'Repeat the pattern, or keep some of its bars.'),
  (syntax: 'use <part>', example: 'use threes-2', meaning: 'Start over from another part (keeping the tempo).'),
  (
    syntax: 'layer <part> | then <part>',
    example: 'layer ostinato-bd',
    meaning: 'Play another part on top (repeating until both line up), or after.',
  ),
];

/// Positions: `1`, `2 and 4`, `1&`, `3e`, `4a`, `&` (every "and"), `e`, `a`, `trip`, `let`,
/// `beats`, `offbeats`, `backbeats`, `every 8th` (or `8ths`), `every 16th`, `every triplet`,
/// `every 3rd note`, `every other 8th`, `every sn`, `1/16 after every bd`, `last 1/16`,
/// `last 1/16 of beat 2`, `last beat`, `everywhere`.
/// Where: `on <positions>`, `except [on] <positions>`, `in bar 2`, `in bars 1-2`,
/// `in last bar`, `in odd bars`, `in every 4th bar`, `with <inst>`, `without <inst>`.
const positionsHelp =
    'Positions: 1, 2 and 4, 1&, the and of 2, 3e, 4a, & (every and), e, a, trip, let, beats, offbeats, '
    'backbeats, every 8th (or 8ths), every 16th, every triplet, every dotted 8th, every 3rd note, '
    'every 3 16ths, every other 8th, every sn, every other bd, 1/16 after every bd, an 8th before 3, 1, 3 and 4 of every 5/16, '
    'every 5/16 at 1/16 and 3/16, last 1/16, last 1/16 of beat 2, last 2 8ths, last beat, everywhere. '
    'Where: on <positions>, except <positions>, in bar 2, in bars 1-2, in last bar, in odd bars, '
    'in every 4th bar, with <inst>, without <inst>, between <inst> and <inst>. '
    'Kinds of notes before an instrument: plain, accented, unaccented, ghost, flam, buzz, open, rimshot...';

/// One row of the reference tables in the help: an example and what it means.
typedef ReferenceRow = ({String example, String meaning});

/// Words that pick notes by what they are, written before an instrument or "notes".
const noteKindReference = <ReferenceRow>[
  (example: 'plain sn', meaning: 'Snare notes with no accent, ghost or technique.'),
  (example: 'accented sn', meaning: 'Accented snare notes.'),
  (example: 'unaccented sn', meaning: 'Snare notes without an accent (ghost notes included).'),
  (example: 'ghost sn', meaning: 'Ghost notes (also "ghosted").'),
  (example: 'flam sn', meaning: 'Flams; "drag" and "ruff" likewise (also "flammed", "dragged").'),
  (example: 'buzz sn', meaning: 'Buzz rolls (also "buzzed").'),
  (example: 'open hh', meaning: 'Open hi-hat notes; "closed" and "half-open" likewise.'),
  (example: 'rimshot sn', meaning: 'Rimshots; "cross-stick" likewise.'),
  (example: 'choked cr', meaning: 'Choked cymbal notes.'),
  (
    example: 'right-hand sn, left sn',
    meaning: 'By the sticking: notes the right (or left) hand plays. Notes without sticking are neither.',
  ),
  (example: 'accented flam sn', meaning: 'Kinds combine: accented flams.'),
  (example: 'ghost notes', meaning: 'Without an instrument: those notes on any instrument.'),
];

/// Where a change applies in each bar, or across the pattern.
const positionReference = <ReferenceRow>[
  (example: '1, 2 and 4', meaning: 'Beats.'),
  (example: '1&, 3e, 4a, 2trip', meaning: 'A subdivision of one beat; also "the and of 2", "the e of 3".'),
  (example: '&, e, a, trip, let', meaning: 'That subdivision of every beat ("ands" and "offbeats" too).'),
  (example: 'beats, backbeats', meaning: 'Every beat; beats 2 and 4.'),
  (example: 'every 8th, 16ths, every triplet', meaning: 'Every slot of a grid; "every dotted 8th" too.'),
  (example: 'every other 8th, every 3rd 32nd', meaning: 'Every nth slot, counted across barlines.'),
  (example: 'every 3rd note', meaning: 'Every nth note that is there.'),
  (example: 'every sn, every other bd', meaning: 'Where an instrument plays (all, or every nth of its notes).'),
  (
    example: '2 of every 2 lh, 1st and 3rd of every 4 notes',
    meaning: 'Specific hits in every group of notes (numbers, 1st/2nd, or first/second).',
  ),
  (example: 'every accented sn', meaning: 'Where it plays notes of a kind (see note kinds).'),
  (example: '1/16 after every bd, an 8th before 3', meaning: 'Any position moved later or earlier.'),
  (
    example: '1, 3 and 4 of every 5/16',
    meaning: 'Slots inside groups of odd length, across barlines; same as "every 5/16 at 1/16, 3/16 and 4/16".',
  ),
  (example: 'last 1/16, last beat, last 2 8ths', meaning: 'The end of every bar, in any time signature.'),
  (
    example: 'last 1/16 of beat 2, last triplet of every beat',
    meaning: 'The end of a beat; "on beat 2" works too, and "of beats 2 and 4" for several.',
  ),
  (example: 'everywhere', meaning: 'Every note.'),
];

/// Clauses after the instrument that narrow a change.
const whereReference = <ReferenceRow>[
  (example: 'on 2 and 4', meaning: 'Only at these positions.'),
  (example: 'except on 1', meaning: 'Everywhere but these positions.'),
  (example: 'in bar 2, in bars 1-2', meaning: 'Only in these bars.'),
  (example: 'in last bar, in odd bars, in every 4th bar', meaning: 'Bars by their place.'),
  (example: 'with bd, with accented sn', meaning: 'Only where that instrument (or kind of note) also plays.'),
  (example: 'without hh', meaning: 'Only where it does not.'),
  (
    example: 'between accented sn and bd',
    meaning: 'From each accented snare note up to (not on) the next bass drum note, around the pattern.',
  ),
];
