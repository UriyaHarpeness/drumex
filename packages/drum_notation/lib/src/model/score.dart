import 'elements.dart';
import 'fraction.dart';
import 'instrument.dart';
import 'time_signature.dart';

/// A metronome mark: [bpm] beats of [beatUnit] per minute, with optional text like "Swing".
class Tempo {
  final double bpm;
  final Fraction beatUnit;
  final String? text;

  /// Whether to draw the "♩ = 120" part (the text is drawn regardless).
  final bool showMetronome;

  Tempo(this.bpm, {Fraction? beatUnit, this.text, this.showMetronome = true}) : beatUnit = beatUnit ?? Dur.quarter;

  /// Seconds per whole note.
  double get secondsPerWhole => 60.0 / bpm / beatUnit.toDouble();

  Map<String, Object?> toJson() => {
    'bpm': bpm,
    'beatUnit': beatUnit.toJson(),
    if (text != null) 'text': text,
    if (!showMetronome) 'showMetronome': false,
  };

  factory Tempo.fromJson(Object? json) {
    final m = (json as Map).cast<String, Object?>();
    return Tempo(
      (m['bpm'] as num).toDouble(),
      beatUnit: m['beatUnit'] == null ? null : Fraction.fromJson(m['beatUnit']),
      text: m['text'] as String?,
      showMetronome: (m['showMetronome'] as bool?) ?? true,
    );
  }
}

enum SwingFeel {
  none,

  /// Two eighths = quarter-eighth triplet.
  eighth,

  /// Two sixteenths = eighth-sixteenth triplet.
  sixteenth,
}

enum BarlineType { single, double, end, none }

/// One bar. Give either [up] and/or [down] voices explicitly, or [combined] to have notes
/// routed to voices automatically by each instrument's default [Voice].
class Measure {
  final List<VoiceElement> up;
  final List<VoiceElement> down;
  final List<VoiceElement>? combined;

  /// Time signature change starting at this bar.
  final TimeSignature? timeSignature;

  /// Tempo change starting at this bar.
  final Tempo? tempo;

  /// Overrides beam groups: consecutive group lengths that sum to the bar length.
  final List<Fraction>? beamGroups;

  /// Barline at the end of the bar. Defaults to single, and end for the last bar.
  final BarlineType? barline;

  /// A boxed marker above the start of the bar, like a rehearsal mark or an exercise number.
  final String? label;

  const Measure({
    this.up = const [],
    this.down = const [],
    this.combined,
    this.timeSignature,
    this.tempo,
    this.beamGroups,
    this.barline,
    this.label,
  });

  const Measure.combined(
    List<VoiceElement> elements, {
    this.timeSignature,
    this.tempo,
    this.beamGroups,
    this.barline,
    this.label,
  }) : combined = elements,
       up = const [],
       down = const [];

  Map<String, Object?> toJson() => {
    if (up.isNotEmpty) 'up': [for (final e in up) e.toJson()],
    if (down.isNotEmpty) 'down': [for (final e in down) e.toJson()],
    if (combined != null) 'combined': [for (final e in combined!) e.toJson()],
    if (timeSignature != null) 'timeSignature': timeSignature!.toJson(),
    if (tempo != null) 'tempo': tempo!.toJson(),
    if (beamGroups != null) 'beamGroups': [for (final g in beamGroups!) g.toJson()],
    if (barline != null) 'barline': barline!.name,
    if (label != null) 'label': label,
  };

  factory Measure.fromJson(Object? json) {
    final m = (json as Map).cast<String, Object?>();
    List<VoiceElement> list(String key) => [for (final e in (m[key] as List?) ?? const []) VoiceElement.fromJson(e)];
    return Measure(
      up: list('up'),
      down: list('down'),
      combined: m['combined'] == null ? null : list('combined'),
      timeSignature: m['timeSignature'] == null ? null : TimeSignature.fromJson(m['timeSignature']),
      tempo: m['tempo'] == null ? null : Tempo.fromJson(m['tempo']),
      beamGroups: (m['beamGroups'] as List?)?.map(Fraction.fromJson).toList(),
      barline: m['barline'] == null ? null : BarlineType.values.byName(m['barline'] as String),
      label: m['label'] as String?,
    );
  }
}

class Score {
  final String? title;
  final String? subtitle;
  final String? composer;
  final Tempo? tempo;
  final SwingFeel swing;
  final TimeSignature timeSignature;
  final DrumKit kit;
  final List<Measure> measures;

  /// Staff lines: 5 for the drum set, 2 for the hands on a pad (right hand on the upper
  /// line, left on the lower) or the drum set as hands and feet (see [DrumKit.onTwoLines]),
  /// or 1. With 2 lines they are at staff positions 3 and -3, three spaces apart; with 1, at 0.
  final int staffLines;

  Score({
    this.title,
    this.subtitle,
    this.composer,
    this.tempo,
    this.swing = SwingFeel.none,
    this.timeSignature = TimeSignature.fourFour,
    DrumKit? kit,
    required this.measures,
    this.staffLines = 5,
  }) : assert(staffLines == 5 || staffLines == 2 || staffLines == 1, 'staffLines is 5, 2 or 1'),
       kit = kit ?? DrumKit.standard();

  Map<String, Object?> toJson() => {
    if (title != null) 'title': title,
    if (subtitle != null) 'subtitle': subtitle,
    if (composer != null) 'composer': composer,
    if (tempo != null) 'tempo': tempo!.toJson(),
    if (swing != SwingFeel.none) 'swing': swing.name,
    'timeSignature': timeSignature.toJson(),
    'kit': kit.toJson(),
    'measures': [for (final m in measures) m.toJson()],
    if (staffLines != 5) 'staffLines': staffLines,
  };

  /// Parses a score. When `kit` is missing the standard kit is used; a `kitOverrides`
  /// list adds/replaces instruments on top of the standard kit.
  factory Score.fromJson(Object? json) {
    final m = (json as Map).cast<String, Object?>();
    var kit = m['kit'] == null ? DrumKit.standard() : DrumKit.fromJson(m['kit']);
    if (m['kitOverrides'] != null) {
      kit = kit.withInstruments(DrumKit.fromJson(m['kitOverrides']).instruments.values);
    }
    return Score(
      title: m['title'] as String?,
      subtitle: m['subtitle'] as String?,
      composer: m['composer'] as String?,
      tempo: m['tempo'] == null ? null : Tempo.fromJson(m['tempo']),
      swing: SwingFeel.values.byName((m['swing'] as String?) ?? 'none'),
      timeSignature: m['timeSignature'] == null ? TimeSignature.fourFour : TimeSignature.fromJson(m['timeSignature']),
      kit: kit,
      measures: [for (final e in m['measures'] as List) Measure.fromJson(e)],
      staffLines: (m['staffLines'] as num?)?.toInt() ?? 5,
    );
  }
}
