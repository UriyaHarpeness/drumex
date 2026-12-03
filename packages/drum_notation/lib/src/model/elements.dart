import 'fraction.dart';
import 'instrument.dart';

/// Per-notehead modifiers.
enum NoteModifier {
  /// Notehead in parentheses.
  ghost,

  /// Cross stick (rim click): x notehead on the instrument's position.
  crossStick,

  /// Rimshot: slashed notehead.
  rimshot,

  /// Cymbal bell: diamond notehead.
  bell,

  /// Cymbal edge: ornate x notehead.
  edge,

  /// Hi-hat open (o), half open, closed (+).
  open,
  halfOpen,
  closed,

  /// Cymbal choke (apostrophe after the note).
  choke,
}

/// Event-level articulations, drawn once per stem.
enum Articulation { accent, marcato, staccato, tenuto }

enum RollType {
  /// Buzz/press roll: "z" on the stem.
  buzz,

  /// Measured/open roll: tremolo slashes on the stem ([Roll.strokes] slashes).
  tremolo,
}

class Roll {
  final RollType type;

  /// Number of tremolo slashes (1-4). Ignored for buzz rolls.
  final int strokes;

  const Roll.buzz() : type = RollType.buzz, strokes = 0;

  const Roll.tremolo([this.strokes = 3]) : type = RollType.tremolo;

  Map<String, Object?> toJson() => {'type': type.name, if (type == RollType.tremolo) 'strokes': strokes};

  factory Roll.fromJson(Object? json) {
    final m = (json as Map).cast<String, Object?>();
    return RollType.values.byName(m['type'] as String) == RollType.buzz
        ? const Roll.buzz()
        : Roll.tremolo((m['strokes'] as int?) ?? 3);
  }
}

/// Grace notes before the main note: flams, drags, ruffs, or any custom count.
class GraceNotes {
  final int count;

  /// Written value of each grace note (1/8 for a flam, 1/16 for drags, 1/32 for ruffs).
  final Fraction value;

  /// Draw the acciaccatura slash through the stem.
  final bool slashed;

  /// Instrument for the grace notes; defaults to the main note's (first note) instrument.
  final String? instrument;

  /// Sticking per grace note, drawn small above them.
  final List<String>? sticking;

  /// Draw a slur from the grace notes to the main note.
  final bool slur;

  const GraceNotes({
    required this.count,
    required this.value,
    this.slashed = true,
    this.instrument,
    this.sticking,
    this.slur = false,
  });

  factory GraceNotes.flam({String? instrument, String? sticking, bool slur = false}) => GraceNotes(
    count: 1,
    value: Dur.eighth,
    instrument: instrument,
    sticking: sticking == null ? null : [sticking],
    slur: slur,
  );

  factory GraceNotes.drag({String? instrument, List<String>? sticking, bool slashed = true, bool slur = false}) =>
      GraceNotes(
        count: 2,
        value: Dur.sixteenth,
        instrument: instrument,
        sticking: sticking,
        slashed: slashed,
        slur: slur,
      );

  /// A ruff with [count] grace notes (3 for a four-stroke ruff).
  factory GraceNotes.ruff({int count = 3, String? instrument, List<String>? sticking, bool slur = false}) => GraceNotes(
    count: count,
    value: Dur.thirtySecond,
    instrument: instrument,
    sticking: sticking,
    slashed: false,
    slur: slur,
  );

  Map<String, Object?> toJson() => {
    'count': count,
    'value': value.toJson(),
    if (!slashed) 'slashed': false,
    if (instrument != null) 'instrument': instrument,
    if (sticking != null) 'sticking': sticking,
    if (slur) 'slur': true,
  };

  factory GraceNotes.fromJson(Object? json) {
    final m = (json as Map).cast<String, Object?>();
    return GraceNotes(
      count: m['count'] as int,
      value: Fraction.fromJson(m['value']),
      slashed: (m['slashed'] as bool?) ?? true,
      instrument: m['instrument'] as String?,
      sticking: (m['sticking'] as List?)?.cast<String>(),
      slur: (m['slur'] as bool?) ?? false,
    );
  }
}

enum Dynamic { ppp, pp, p, mp, mf, f, ff, fff, sf, sfz, fp, rfz, n }

enum HairpinMark {
  /// Starts a crescendo at this event.
  crescendo,

  /// Starts a diminuendo at this event.
  diminuendo,

  /// Ends the running hairpin at this event.
  end,
}

enum BeamControl {
  /// Beam according to the beat grouping.
  auto,

  /// Start a new beam group at this event.
  breakBefore,

  /// Join this event to the previous beam group across a beat boundary.
  join,

  /// Never beam this event (always use a flag).
  none,
}

/// One notehead in a chord.
class Note {
  final String instrument;
  final Set<NoteModifier> modifiers;

  /// Overrides the instrument's (and modifier's) notehead.
  final NoteheadShape? notehead;

  const Note(this.instrument, {this.modifiers = const {}, this.notehead});

  bool has(NoteModifier m) => modifiers.contains(m);

  Map<String, Object?> toJson() => {
    'instrument': instrument,
    if (modifiers.isNotEmpty) 'modifiers': [for (final m in modifiers) m.name],
    if (notehead != null) 'notehead': notehead!.name,
  };

  factory Note.fromJson(Object? json) {
    if (json is String) return Note(json);
    final m = (json as Map).cast<String, Object?>();
    return Note(
      m['instrument'] as String,
      modifiers: {for (final s in (m['modifiers'] as List?) ?? const []) NoteModifier.values.byName(s as String)},
      notehead: m['notehead'] == null ? null : NoteheadShape.values.byName(m['notehead'] as String),
    );
  }
}

/// An element in a voice: a note/chord, a rest, or a (nestable) tuplet.
sealed class VoiceElement {
  const VoiceElement();

  Map<String, Object?> toJson();

  static VoiceElement fromJson(Object? json) {
    final m = (json as Map).cast<String, Object?>();
    if (m.containsKey('tuplet')) return Tuplet.fromJson(m);
    if (m.containsKey('rest')) return Rest.fromJson(m);
    return NoteEvent.fromJson(m);
  }
}

/// A chord of one or more notes played together for [duration].
///
/// [duration] is the written value in the enclosing context: inside a 5:4 sixteenth tuplet
/// a sixteenth is still `1/16`. Any duration is accepted; values that aren't a single
/// (dotted) note are split into tied notes automatically.
class NoteEvent extends VoiceElement {
  final List<Note> notes;
  final Fraction duration;
  final Set<Articulation> articulations;
  final Roll? roll;
  final GraceNotes? grace;

  /// Sticking rows, e.g. `['R']` or `['R', 'L']` for an alternate sticking line.
  final List<String> sticking;

  final Dynamic? dynamic;
  final HairpinMark? hairpin;

  /// Free text annotation drawn above the staff.
  final String? text;

  /// Overrides the generated count text for this event.
  final String? count;

  /// Ties every note of this event to the same instrument in the next event of the voice.
  final bool tie;

  final BeamControl beam;

  const NoteEvent(
    this.notes,
    this.duration, {
    this.articulations = const {},
    this.roll,
    this.grace,
    this.sticking = const [],
    this.dynamic,
    this.hairpin,
    this.text,
    this.count,
    this.tie = false,
    this.beam = BeamControl.auto,
  });

  /// A single note on [instrument].
  factory NoteEvent.single(
    String instrument,
    Fraction duration, {
    Set<NoteModifier> modifiers = const {},
    Set<Articulation> articulations = const {},
    Roll? roll,
    GraceNotes? grace,
    String? sticking,
    Dynamic? dynamic,
    HairpinMark? hairpin,
    String? text,
    String? count,
    bool tie = false,
    BeamControl beam = BeamControl.auto,
  }) => NoteEvent(
    [Note(instrument, modifiers: modifiers)],
    duration,
    articulations: articulations,
    roll: roll,
    grace: grace,
    sticking: sticking == null ? const [] : [sticking],
    dynamic: dynamic,
    hairpin: hairpin,
    text: text,
    count: count,
    tie: tie,
    beam: beam,
  );

  NoteEvent copyWith({
    List<Note>? notes,
    Fraction? duration,
    Set<Articulation>? articulations,
    Roll? roll,
    GraceNotes? grace,
    List<String>? sticking,
    Dynamic? dynamic,
    HairpinMark? hairpin,
    String? text,
    String? count,
    bool? tie,
    BeamControl? beam,
  }) => NoteEvent(
    notes ?? this.notes,
    duration ?? this.duration,
    articulations: articulations ?? this.articulations,
    roll: roll ?? this.roll,
    grace: grace ?? this.grace,
    sticking: sticking ?? this.sticking,
    dynamic: dynamic ?? this.dynamic,
    hairpin: hairpin ?? this.hairpin,
    text: text ?? this.text,
    count: count ?? this.count,
    tie: tie ?? this.tie,
    beam: beam ?? this.beam,
  );

  @override
  Map<String, Object?> toJson() => {
    'notes': [for (final n in notes) n.toJson()],
    'duration': duration.toJson(),
    if (articulations.isNotEmpty) 'articulations': [for (final a in articulations) a.name],
    if (roll != null) 'roll': roll!.toJson(),
    if (grace != null) 'grace': grace!.toJson(),
    if (sticking.isNotEmpty) 'sticking': sticking,
    if (dynamic != null) 'dynamic': dynamic!.name,
    if (hairpin != null) 'hairpin': hairpin!.name,
    if (text != null) 'text': text,
    if (count != null) 'count': count,
    if (tie) 'tie': true,
    if (beam != BeamControl.auto) 'beam': beam.name,
  };

  factory NoteEvent.fromJson(Map<String, Object?> m) => NoteEvent(
    [for (final n in m['notes'] as List) Note.fromJson(n)],
    Fraction.fromJson(m['duration']),
    articulations: {for (final a in (m['articulations'] as List?) ?? const []) Articulation.values.byName(a as String)},
    roll: m['roll'] == null ? null : Roll.fromJson(m['roll']),
    grace: m['grace'] == null ? null : GraceNotes.fromJson(m['grace']),
    sticking: ((m['sticking'] as List?) ?? const []).cast<String>(),
    dynamic: m['dynamic'] == null ? null : Dynamic.values.byName(m['dynamic'] as String),
    hairpin: m['hairpin'] == null ? null : HairpinMark.values.byName(m['hairpin'] as String),
    text: m['text'] as String?,
    count: m['count'] as String?,
    tie: (m['tie'] as bool?) ?? false,
    beam: BeamControl.values.byName((m['beam'] as String?) ?? 'auto'),
  );
}

/// A rest of any duration; split into properly grouped rests automatically.
class Rest extends VoiceElement {
  final Fraction duration;

  /// Invisible rests take up time without drawing anything.
  final bool visible;

  const Rest(this.duration, {this.visible = true});

  @override
  Map<String, Object?> toJson() => {'rest': duration.toJson(), if (!visible) 'visible': false};

  factory Rest.fromJson(Map<String, Object?> m) =>
      Rest(Fraction.fromJson(m['rest']), visible: (m['visible'] as bool?) ?? true);
}

enum TupletNumber {
  /// Number only, or ratio when the ratio isn't the conventional one (e.g. 5:3).
  auto,
  number,
  ratio,
  none,
}

enum TupletBracket {
  /// Hide the bracket when the tuplet is exactly one beam group.
  auto,
  always,
  never,
}

/// [actual] notes in the time of [normal] notes. Children use written durations and may
/// contain further tuplets (e.g. a triplet inside a quintuplet).
class Tuplet extends VoiceElement {
  final int actual;
  final int normal;
  final List<VoiceElement> children;
  final TupletNumber number;
  final TupletBracket bracket;

  const Tuplet(
    this.actual,
    this.normal,
    this.children, {
    this.number = TupletNumber.auto,
    this.bracket = TupletBracket.auto,
  });

  /// Ratio converting written durations of the children to real time.
  Fraction get ratio => Fraction(normal, actual);

  /// Total written duration of the children.
  Fraction get writtenDuration {
    var total = Fraction.zero;
    for (final c in children) {
      total = total + elementWrittenDuration(c);
    }
    return total;
  }

  /// Real duration in the enclosing context.
  Fraction get duration => writtenDuration * ratio;

  @override
  Map<String, Object?> toJson() => {
    'tuplet': [actual, normal],
    'children': [for (final c in children) c.toJson()],
    if (number != TupletNumber.auto) 'number': number.name,
    if (bracket != TupletBracket.auto) 'bracket': bracket.name,
  };

  factory Tuplet.fromJson(Map<String, Object?> m) {
    final r = (m['tuplet'] as List).cast<int>();
    return Tuplet(
      r[0],
      r[1],
      [for (final c in m['children'] as List) VoiceElement.fromJson(c)],
      number: TupletNumber.values.byName((m['number'] as String?) ?? 'auto'),
      bracket: TupletBracket.values.byName((m['bracket'] as String?) ?? 'auto'),
    );
  }
}

/// Duration of an element in its enclosing context.
Fraction elementWrittenDuration(VoiceElement e) => switch (e) {
  NoteEvent() => e.duration,
  Rest() => e.duration,
  Tuplet() => e.duration,
};
