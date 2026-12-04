/// Example scores covering the supported notation. Also a reference for authoring.
library;

import 'drum_notation.dart';

NoteEvent _n(
  String inst,
  Fraction d, {
  Set<NoteModifier> mods = const {},
  Set<Articulation> arts = const {},
  String? stick,
  Roll? roll,
  GraceNotes? grace,
  bool tie = false,
  Dynamic? dyn,
  HairpinMark? hairpin,
  String? text,
}) => NoteEvent.single(
  inst,
  d,
  modifiers: mods,
  articulations: arts,
  sticking: stick,
  roll: roll,
  grace: grace,
  tie: tie,
  dynamic: dyn,
  hairpin: hairpin,
  text: text,
);

NoteEvent _chord(
  List<String> insts,
  Fraction d, {
  Set<Articulation> arts = const {},
  Set<NoteModifier> mods = const {},
}) => NoteEvent(
  [for (final i in insts) Note(i, modifiers: i == Drums.hihat || i == Drums.crash ? mods : const {})],
  d,
  articulations: arts,
);

final _e = Dur.eighth;
final _s = Dur.sixteenth;
final _q = Dur.quarter;

/// A basic rock beat, written with `Measure.combined` (notes routed to voices automatically).
Score rockBeat() => Score(
  title: 'Rock Beat',
  subtitle: 'Eighth-note groove',
  composer: 'Exercise 1',
  tempo: Tempo(100),
  measures: [
    Measure.combined([
      _chord([Drums.hihat, Drums.bass], _e),
      _chord([Drums.hihat], _e),
      _chord([Drums.hihat, Drums.snare], _e),
      _chord([Drums.hihat], _e),
      _chord([Drums.hihat, Drums.bass], _e),
      _chord([Drums.hihat, Drums.bass], _e),
      _chord([Drums.hihat, Drums.snare], _e),
      _chord([Drums.hihat], _e),
    ]),
    Measure.combined([
      _chord([Drums.crash, Drums.bass], _e, arts: {Articulation.accent}),
      _chord([Drums.hihat], _e),
      _chord([Drums.hihat, Drums.snare], _e),
      _chord([Drums.hihat, Drums.bass], _e),
      _chord([Drums.hihat], _e, mods: {NoteModifier.open}),
      _chord([Drums.hihat, Drums.bass], _e, mods: {NoteModifier.closed}),
      _chord([Drums.snare], _s),
      _chord([Drums.snare], _s),
      _chord([Drums.highTom], _s),
      _chord([Drums.floorTom], _s),
    ]),
  ],
);

/// Sixteenth-note funk groove with ghost notes, accents, open hi-hat, sticking.
Score funkGroove() => Score(
  title: 'Ghost Note Funk',
  tempo: Tempo(92, text: 'Funky'),
  measures: [
    Measure(
      up: [
        for (var i = 0; i < 16; i++)
          if (i == 4 || i == 12)
            NoteEvent(
              [const Note(Drums.hihat), const Note(Drums.snare)],
              _s,
              articulations: {Articulation.accent},
              sticking: const ['L'],
            )
          else if (i == 7 || i == 9 || i == 15)
            NoteEvent(
              [
                const Note(Drums.hihat),
                const Note(Drums.snare, modifiers: {NoteModifier.ghost}),
              ],
              _s,
              sticking: const ['L'],
            )
          else if (i == 14)
            NoteEvent(
              [
                const Note(Drums.hihat, modifiers: {NoteModifier.open}),
              ],
              _s,
              sticking: const ['R'],
            )
          else
            NoteEvent([const Note(Drums.hihat)], _s, sticking: [i.isEven ? 'R' : 'L']),
      ],
      down: [
        _n(Drums.bass, _e),
        Rest(_s),
        _n(Drums.bass, _s),
        Rest(_q),
        Rest(_e),
        _n(Drums.bass, _e),
        _n(Drums.bass, _s),
        Rest(Dur.dotted(_e)),
      ],
    ),
  ],
);

/// Every modifier: rolls, grace notes, techniques, dynamics and hairpins.
Score techniques() => Score(
  title: 'Techniques',
  tempo: Tempo(80),
  measures: [
    Measure(
      up: [
        _n(
          Drums.snare,
          _q,
          grace: GraceNotes.flam(sticking: 'l'),
          stick: 'R',
          text: 'flam',
        ),
        _n(
          Drums.snare,
          _q,
          grace: GraceNotes.drag(sticking: ['l', 'l']),
          stick: 'R',
          text: 'drag',
        ),
        _n(Drums.snare, _q, grace: GraceNotes.ruff(), stick: 'R', text: 'ruff'),
        _n(Drums.snare, _q, mods: {NoteModifier.ghost}, stick: 'L'),
      ],
    ),
    Measure(
      up: [
        _n(Drums.snare, _q, roll: const Roll.buzz(), dyn: Dynamic.p, hairpin: HairpinMark.crescendo, tie: true),
        _n(Drums.snare, _q, roll: const Roll.buzz()),
        _n(Drums.snare, _q, roll: const Roll.tremolo(3), dyn: Dynamic.f, hairpin: HairpinMark.end),
        _n(Drums.snare, _q, roll: const Roll.tremolo(1)),
      ],
    ),
    Measure(
      up: [
        _n(Drums.snare, _e, mods: {NoteModifier.crossStick}),
        _n(Drums.snare, _e, mods: {NoteModifier.rimshot}, arts: {Articulation.marcato}),
        _n(Drums.ride, _e),
        _n(Drums.ride, _e, mods: {NoteModifier.bell}),
        _n(Drums.rideBell, _e, arts: {Articulation.staccato}),
        _n(Drums.crash, _e, mods: {NoteModifier.choke}, arts: {Articulation.accent}),
        _n(Drums.hihat, _e, mods: {NoteModifier.halfOpen}),
        _n(Drums.china, _e, arts: {Articulation.tenuto}),
      ],
      down: [_n(Drums.bass, _q), _n(Drums.hihatFoot, _q), _n(Drums.bass, _q), _n(Drums.hihatFootSplash, _q)],
    ),
    Measure(
      up: [
        _n(Drums.splash, _q, dyn: Dynamic.mf, hairpin: HairpinMark.diminuendo),
        _n(Drums.stack, _q),
        _n(Drums.cowbell, _q),
        _n(Drums.tambourine, _q, hairpin: HairpinMark.end, dyn: Dynamic.pp),
      ],
    ),
  ],
);

/// Polyrhythms: hands in five against feet in four, nested tuplets, 3 over 2, 7:4.
Score polyrhythms() => Score(
  title: 'Polyrhythms',
  subtitle: '5:4, 3:2, nested and 7:4',
  tempo: Tempo(70),
  measures: [
    // Quintuplet sixteenths over quarter-note feet.
    Measure(
      up: [
        for (var b = 0; b < 4; b++)
          Tuplet(5, 4, [
            for (var i = 0; i < 5; i++)
              _n(Drums.snare, _s, stick: i.isEven ? 'R' : 'L', arts: i == 0 ? {Articulation.accent} : const {}),
          ]),
      ],
      down: [for (var b = 0; b < 4; b++) _n(Drums.bass, _q)],
    ),
    // Quarter-note triplets (3 over 2) over eighths; a triplet nested in a quintuplet.
    Measure(
      up: [
        Tuplet(3, 2, [_n(Drums.ride, _q), _n(Drums.ride, _q), _n(Drums.ride, _q)]),
        Tuplet(5, 4, [
          _n(Drums.snare, _s),
          _n(Drums.snare, _s),
          Tuplet(3, 2, [
            _n(Drums.highTom, Dur.thirtySecond),
            _n(Drums.highTom, Dur.thirtySecond),
            _n(Drums.highTom, Dur.thirtySecond),
          ]),
          _n(Drums.floorTom, _s),
          _n(Drums.floorTom, _s),
        ]),
        Tuplet(3, 2, [_n(Drums.snare, _e), Rest(_e), _n(Drums.snare, _e)]),
      ],
      down: [for (var i = 0; i < 8; i++) _n(i.isEven ? Drums.bass : Drums.hihatFoot, _e)],
    ),
    // Septuplets and a sextuplet with a dotted rhythm inside.
    Measure(
      up: [
        Tuplet(7, 4, [for (var i = 0; i < 7; i++) _n(i < 4 ? Drums.snare : Drums.midTom, _s)]),
        Tuplet(6, 4, [
          _n(Drums.snare, Dur.dotted(_s)),
          _n(Drums.snare, Dur.thirtySecond),
          for (var i = 0; i < 4; i++) _n(Drums.snare, _s),
        ]),
        Tuplet(5, 4, [_n(Drums.snare, _e), Rest(_s), _n(Drums.snare, _e)]),
        Tuplet(
          3,
          2,
          [_n(Drums.snare, _e), _n(Drums.snare, _e), _n(Drums.snare, _e)],
          number: TupletNumber.ratio,
          bracket: TupletBracket.always,
        ),
      ],
      down: [
        Tuplet(3, 2, [_n(Drums.bass, _q), _n(Drums.bass, _q), _n(Drums.bass, _q)]),
        Tuplet(3, 2, [_n(Drums.bass, _q), _n(Drums.bass, _q), _n(Drums.bass, _q)]),
      ],
    ),
  ],
);

/// Odd and compound meters, meter/tempo changes, counts, ties across the barline, swing.
Score meters() => Score(
  title: 'Meters',
  tempo: Tempo(120, text: 'Swing'),
  swing: SwingFeel.eighth,
  timeSignature: const TimeSignature(7, 8, grouping: [2, 2, 3]),
  measures: [
    Measure.combined([
      _chord([Drums.hihat, Drums.bass], _e),
      _chord([Drums.hihat], _e),
      _chord([Drums.hihat, Drums.snare], _e),
      _chord([Drums.hihat], _e),
      _chord([Drums.hihat, Drums.bass], _e),
      _chord([Drums.hihat, Drums.snare], _e),
      _chord([Drums.hihat], _e),
    ]),
    Measure(
      timeSignature: const TimeSignature(6, 8),
      up: [
        _n(Drums.ride, Dur.dotted(_q)),
        _n(Drums.ride, _e),
        _n(Drums.ride, _s),
        _n(Drums.ride, _s),
        _n(Drums.ride, _e),
      ],
      down: [_n(Drums.bass, Dur.dotted(_q)), _n(Drums.bass, Dur.dotted(_q))],
    ),
    Measure(
      timeSignature: TimeSignature.fourFour,
      tempo: Tempo(90),
      up: [
        _n(Drums.snare, Dur.dotted(_q)),
        _n(Drums.snare, _e),
        _n(Drums.snare, Fraction(5, 16)),
        _n(Drums.crash, Fraction(3, 16) + _q),
      ],
      down: [Rest(_q), _n(Drums.bass, _q), _n(Drums.bass, Dur.half)],
    ),
    Measure(
      // The crash from the previous bar overflows by a quarter and is tied over the barline.
      up: [_n(Drums.snare, _e), _n(Drums.snare, Dur.dotted(_q)), _n(Drums.snare, _q)],
      down: [_n(Drums.bass, _q), Rest(_q), Rest(_e), _n(Drums.bass, Dur.dotted(_q))],
    ),
    Measure(
      timeSignature: const TimeSignature(5, 4),
      up: [
        _n(Drums.snare, Dur.whole, roll: const Roll.tremolo(3), tie: true),
        _n(Drums.snare, _q),
      ],
    ),
    Measure(
      timeSignature: TimeSignature.common,
      up: [
        _n(Drums.crash, Dur.whole, arts: {Articulation.accent}),
      ],
      down: [_n(Drums.bass, Dur.whole)],
      barline: BarlineType.end,
    ),
  ],
);

/// All sample scores by name.
/// Pad practice on a two-line staff: right hand above, left hand below, a flam and both
/// hands together.
Score hands() {
  const r = Drums.rightHand;
  const l = Drums.leftHand;
  final acc = {Articulation.accent};
  return Score(
    title: 'Hands',
    subtitle: 'Right hand reads, left hand plays fives',
    tempo: Tempo(80),
    staffLines: 2,
    measures: [
      Measure(
        up: [
          _n(r, _e, arts: acc),
          Rest(_s),
          _n(r, _s),
          Rest(_e),
          _n(r, _e),
          _n(
            r,
            _q,
            arts: acc,
            grace: GraceNotes.flam(instrument: l),
          ),
          Rest(_e),
          _n(r, _e),
        ],
        down: [
          _n(l, _s),
          Rest(_s),
          _n(l, _s),
          _n(l, _s),
          Rest(_s),
          _n(l, _s),
          Rest(_s),
          _n(l, _s),
          _n(l, _s),
          Rest(_s),
          _n(l, _s),
          Rest(_s),
          _n(l, _s),
          _n(l, _s),
          Rest(_s),
          _n(l, _s),
        ],
      ),
    ],
  );
}

Map<String, Score Function()> get sampleScores => {
  'Rock beat': rockBeat,
  'Funk groove': funkGroove,
  'Techniques': techniques,
  'Polyrhythms': polyrhythms,
  'Meters': meters,
  'Hands': hands,
};
