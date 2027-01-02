import 'package:drum_notation/drum_notation.dart';

import 'library.dart';
import 'pattern.dart';
import 'tab.dart';
import 'variation.dart';
import 'version.dart';

/// Small beats to show changes on, each fit for the examples that need it.
const _yaml = '''
collection: Try it
parts:
  threes-2: |
    sn | X..X ..X. X..X ..X. |
  ostinato-bd: |
    bd | x..x x..x x..x x..x |
exercises:
  - id: rock
    title: Rock beat
    tab: |
      hh | xxxxxxxx |
      sn | ..x...x. |
      bd | x...x.x. |
  - id: hands-free
    title: Snare and bass drum
    tab: |
      sn | ..x...x. |
      bd | x...x... |
  - id: no-snare
    title: Hi-hat and bass drum
    tab: |
      hh | xxxxxxxx |
      bd | x...x... |
  - id: eighths
    title: 8th notes on the snare
    tab: sn | xxxxxxxx |
  - id: accents
    title: Accents on the snare
    tab: sn | X.xX.xX. |
  - id: ghosts
    title: Backbeat with ghost notes
    tab: |
      hh | x.x. x.x. x.x. x.x. |
      sn | ..g. X..g .g.. X... |
  - id: rhythm
    title: Snare rhythm
    tab: sn | x.xx .xx. x.xx x.x. |
  - id: stickings
    title: Singles
    tab: |
      sn | xxxxxxxx |
      st | RLRLRLRL |
  - id: phrase
    title: Four bars
    tab: sn | x.x.x.x. | x.x.x.x. | x.x.x.x. | x.x.x.x. |
''';

/// The beat for each example that [_usual] doesn't suit: what the example is about has to be in it.
const _demoOf = {
  'replace accented sn with t1, t2, ft in turn': 'accents',
  'accent, ghost sn in turn': 'eighths',
  'add hh, open hh, hf in turn on every 1/32': 'hands-free',
  'replace left-hand sn with ft': 'stickings',
  'double plain sn by 1/32': 'accents',
  'accent every 3rd note': 'eighths',
  'plain sn': 'ghosts',
  'crescendo in bar 2 from p to f': 'phrase',
  'dynamic mf in bar 3': 'phrase',
  'double ghost sn by 1/32': 'ghosts',
  'play 16ths as triplets': 'rhythm',
  'sticking paradiddle': 'eighths',
  'sticking natural': 'rhythm',
  'lead left': 'stickings',
  'layer ostinato-bd': 'eighths',
};
const _usual = 'rock';

final _library = Library.parse(const {'try-it.yaml': _yaml}, showcase: false);

/// The beat that shows what [example] of the reference does.
Exercise demoFor(String example) => _library.exercise('try-it/${_demoOf[example] ?? _usual}')!;

/// A beat with room for a snare part, that knows the names in [lingo].
Exercise demoForNames(Lingo lingo) {
  final library = Library.parse(const {'try-it.yaml': _yaml}, showcase: false);
  lingo.terms.forEach(library.lingo.add);
  return library.exercise('try-it/no-snare')!;
}

final _group = RegExp(r'\bevery (\d+)/(\d+)\b');

/// The rhythm [term] makes on [instrument] by itself, as short as it can be shown: one group for
/// figures that run across barlines ("every 7/16"), one bar when all of them are the same. Null when
/// it can't be shown.
Pattern? rhythmOf(Term term, [String? instrument]) {
  final source = term.on(instrument);
  var time = TimeSignature.fourFour;
  if (_group.firstMatch(source) case final m?) {
    final group = TimeSignature(int.parse(m[1]!), int.parse(m[2]!));
    // Groups that fill a bar of 4/4 are clearer in one.
    if (group.beats > 0 && (Fraction.one / group.measureLength).denominator != 1) time = group;
  }
  try {
    var made = applyVariation(Pattern.rest(time), source).fitted();
    // It changes notes rather than adding any.
    if (made.hits.isEmpty) {
      made = applyVariation(parseTab('${instrument ?? 'sn'} | xxxx xxxx xxxx xxxx |'), source).fitted();
    }
    if (made.hits.isEmpty) return null;
    final bars = {for (var i = 0; i < made.barCount; i++) ExerciseVersion.write(made.slice(i, i))};
    return bars.length == 1 ? made.slice(0, 0) : made;
  } on SourceError {
    return null;
  }
}
