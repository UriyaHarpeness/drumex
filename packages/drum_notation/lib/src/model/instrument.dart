/// Notehead shapes. Each shape resolves to black/half/whole glyphs depending on duration.
enum NoteheadShape {
  normal,
  x,
  circleX,
  diamond,
  triangleUp,
  triangleDown,
  slashed,
  plus,
  xOrnate,
  xOrnateEllipse,
  circled,
  slash,
}

/// The two drum-set voices: hands (stems up) and feet (stems down).
enum Voice { up, down }

/// How one instrument is written on the staff.
class InstrumentDef {
  final String id;
  final String name;

  /// Vertical position in half staff spaces relative to the middle line, positive is up.
  /// Lines are at even positions: -4 (bottom) .. 4 (top). 5 is the space above the staff.
  final int staffPosition;

  final NoteheadShape notehead;

  /// The voice notes of this instrument go to when routed automatically.
  final Voice voice;

  /// A short name written at the start of each line, level with [staffPosition] (like "R" and
  /// "L" on a two-line staff for the hands).
  final String? staffLabel;

  const InstrumentDef({
    required this.id,
    required this.name,
    required this.staffPosition,
    this.notehead = NoteheadShape.normal,
    this.voice = Voice.up,
    this.staffLabel,
  });

  InstrumentDef copyWith({String? name, int? staffPosition, NoteheadShape? notehead, Voice? voice}) => InstrumentDef(
    id: id,
    name: name ?? this.name,
    staffPosition: staffPosition ?? this.staffPosition,
    notehead: notehead ?? this.notehead,
    voice: voice ?? this.voice,
    staffLabel: staffLabel,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'staffPosition': staffPosition,
    'notehead': notehead.name,
    'voice': voice.name,
    if (staffLabel != null) 'staffLabel': staffLabel,
  };

  factory InstrumentDef.fromJson(Map<String, Object?> m) => InstrumentDef(
    id: m['id'] as String,
    name: (m['name'] as String?) ?? m['id'] as String,
    staffPosition: m['staffPosition'] as int,
    notehead: NoteheadShape.values.byName((m['notehead'] as String?) ?? 'normal'),
    voice: Voice.values.byName((m['voice'] as String?) ?? 'up'),
    staffLabel: m['staffLabel'] as String?,
  );
}

/// Ids of the instruments in [DrumKit.standard].
abstract final class Drums {
  static const bass = 'bass';
  static const bass2 = 'bass2';
  static const snare = 'snare';
  static const highTom = 'highTom';
  static const midTom = 'midTom';
  static const lowTom = 'lowTom';
  static const floorTom = 'floorTom';
  static const floorTom2 = 'floorTom2';
  static const hihat = 'hihat';
  static const hihatFoot = 'hihatFoot';
  static const hihatFootSplash = 'hihatFootSplash';
  static const ride = 'ride';
  static const rideBell = 'rideBell';
  static const crash = 'crash';
  static const crash2 = 'crash2';
  static const splash = 'splash';
  static const china = 'china';
  static const stack = 'stack';
  static const cowbell = 'cowbell';
  static const woodblock = 'woodblock';
  static const tambourine = 'tambourine';
  static const clap = 'clap';

  /// The hands on a practice pad, for a two-line staff (see [Score.staffLines]).
  static const rightHand = 'rightHand';
  static const leftHand = 'leftHand';
}

/// The notation key: maps instrument ids to their staff position and notehead.
class DrumKit {
  final Map<String, InstrumentDef> instruments;

  const DrumKit(this.instruments);

  /// Defaults follow Norman Weinberg's "Guide to Standardized Drumset Notation" (PAS),
  /// extended with common extra instruments.
  factory DrumKit.standard() => DrumKit.of(const [
    InstrumentDef(id: Drums.crash, name: 'Crash', staffPosition: 6, notehead: NoteheadShape.x),
    InstrumentDef(id: Drums.crash2, name: 'Crash 2', staffPosition: 7, notehead: NoteheadShape.x),
    InstrumentDef(id: Drums.splash, name: 'Splash', staffPosition: 7, notehead: NoteheadShape.xOrnate),
    InstrumentDef(id: Drums.china, name: 'China', staffPosition: 8, notehead: NoteheadShape.circleX),
    InstrumentDef(id: Drums.stack, name: 'Stack', staffPosition: 8, notehead: NoteheadShape.xOrnateEllipse),
    InstrumentDef(id: Drums.hihat, name: 'Hi-Hat', staffPosition: 5, notehead: NoteheadShape.x),
    InstrumentDef(id: Drums.ride, name: 'Ride', staffPosition: 4, notehead: NoteheadShape.x),
    InstrumentDef(id: Drums.rideBell, name: 'Ride Bell', staffPosition: 4, notehead: NoteheadShape.diamond),
    InstrumentDef(id: Drums.tambourine, name: 'Tambourine', staffPosition: 6, notehead: NoteheadShape.triangleUp),
    InstrumentDef(id: Drums.cowbell, name: 'Cowbell', staffPosition: 3, notehead: NoteheadShape.triangleUp),
    InstrumentDef(id: Drums.woodblock, name: 'Woodblock', staffPosition: 2, notehead: NoteheadShape.triangleDown),
    InstrumentDef(id: Drums.highTom, name: 'High Tom', staffPosition: 3),
    InstrumentDef(id: Drums.midTom, name: 'Mid Tom', staffPosition: 2),
    InstrumentDef(id: Drums.snare, name: 'Snare', staffPosition: 1),
    InstrumentDef(id: Drums.clap, name: 'Clap', staffPosition: 1, notehead: NoteheadShape.slash),
    InstrumentDef(id: Drums.lowTom, name: 'Low Tom', staffPosition: 0),
    InstrumentDef(id: Drums.floorTom, name: 'Floor Tom', staffPosition: -1),
    InstrumentDef(id: Drums.floorTom2, name: 'Floor Tom 2', staffPosition: -2),
    InstrumentDef(id: Drums.bass, name: 'Bass Drum', staffPosition: -3, voice: Voice.down),
    InstrumentDef(id: Drums.bass2, name: 'Bass Drum 2', staffPosition: -4, voice: Voice.down),
    InstrumentDef(
      id: Drums.hihatFoot,
      name: 'Hi-Hat Foot',
      staffPosition: -5,
      notehead: NoteheadShape.x,
      voice: Voice.down,
    ),
    InstrumentDef(
      id: Drums.hihatFootSplash,
      name: 'Hi-Hat Foot Splash',
      staffPosition: -5,
      notehead: NoteheadShape.circleX,
      voice: Voice.down,
    ),
    // On a two-line staff these sit on the upper and lower line.
    InstrumentDef(id: Drums.rightHand, name: 'Right hand', staffPosition: 3, staffLabel: 'R'),
    InstrumentDef(id: Drums.leftHand, name: 'Left hand', staffPosition: -3, voice: Voice.down, staffLabel: 'L'),
  ]);

  factory DrumKit.of(Iterable<InstrumentDef> defs) => DrumKit({for (final d in defs) d.id: d});

  InstrumentDef operator [](String id) {
    final def = instruments[id];
    if (def == null) throw ArgumentError('Unknown instrument "$id"; add it to the DrumKit');
    return def;
  }

  /// Staff positions on a two-line staff (see [Score.staffLines]): the hands around the upper
  /// line (cymbals just above it, the snare just below, toms further down), the bass drum on the
  /// lower line and the hi-hat foot under it.
  static const twoLinePositions = {
    Drums.china: 7,
    Drums.stack: 7,
    Drums.crash2: 7,
    Drums.crash: 6,
    Drums.splash: 6,
    Drums.tambourine: 5,
    Drums.ride: 5,
    Drums.rideBell: 5,
    Drums.hihat: 4,
    Drums.cowbell: 3,
    Drums.woodblock: 3,
    Drums.snare: 2,
    Drums.clap: 2,
    Drums.highTom: 1,
    Drums.midTom: 0,
    Drums.lowTom: -1,
    Drums.floorTom: -2,
    Drums.floorTom2: -2,
    Drums.bass: -3,
    Drums.bass2: -3,
    Drums.hihatFoot: -5,
    Drums.hihatFootSplash: -5,
  };

  /// This kit placed for a two-line staff, by [twoLinePositions]; other instruments stay put.
  DrumKit onTwoLines() => DrumKit({
    for (final MapEntry(key: id, value: d) in instruments.entries)
      id: twoLinePositions.containsKey(id) ? d.copyWith(staffPosition: twoLinePositions[id]) : d,
  });

  /// Adds or replaces instruments.
  DrumKit withInstruments(Iterable<InstrumentDef> defs) => DrumKit({...instruments, for (final d in defs) d.id: d});

  DrumKit without(Iterable<String> ids) {
    final copy = Map.of(instruments);
    for (final id in ids) {
      copy.remove(id);
    }
    return DrumKit(copy);
  }

  List<Map<String, Object?>> toJson() => [for (final d in instruments.values) d.toJson()];

  factory DrumKit.fromJson(Object? json) =>
      DrumKit.of([for (final m in json as List) InstrumentDef.fromJson((m as Map).cast<String, Object?>())]);
}
