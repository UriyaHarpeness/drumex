import 'engine/counting.dart';
import 'layout/result.dart';
import 'model/elements.dart';
import 'model/fraction.dart';
import 'model/instrument.dart';
import 'model/score.dart';

/// A human readable description of a tapped spot in the score.
class HitDescription {
  /// E.g. `Bar 2 · Beat 3 · "&"`.
  final String title;

  /// One entry per voice that plays at this spot (hands first).
  final List<VoiceDescription> voices;

  const HitDescription(this.title, this.voices);

  @override
  String toString() => [title, for (final v in voices) '${v.label}: ${v.summary}'].join('\n');
}

class VoiceDescription {
  final Voice voice;

  /// "Hands" or "Feet".
  final String label;

  /// One entry per notehead, e.g. `Snare (ghost)`; `Rest` for a rest.
  final List<String> notes;

  /// Note value, tuplet, articulations, sticking, rolls, grace notes, dynamics...
  final List<String> details;

  final bool isRest;

  const VoiceDescription(this.voice, this.label, this.notes, this.details, {this.isRest = false});

  String get summary => [notes.join(' + '), ...details].join(' · ');
}

/// Describes [hit] in plain language using the instrument names of [score]'s kit.
HitDescription describeHit(NotationHit hit, Score score, {CountLabels labels = const CountLabels()}) {
  final bar = 'Bar ${hit.measureIndex + 1}';
  final column = hit.column;
  if (column == null) return HitDescription(bar, const []);
  var voices = <VoiceDescription>[for (final v in Voice.values) ?_describeVoice(v, column, score.kit)];
  if (voices.any((v) => !v.isRest)) voices = voices.where((v) => !v.isRest).toList();
  return HitDescription('$bar · ${describePosition(hit.measure, column.localTime, labels)}', voices);
}

/// E.g. `Beat 3`, `Beat 3 · "&"`, or `Beat 2 + 2/5` when there's no count syllable.
String describePosition(MeasureBox measure, Fraction localTime, CountLabels labels) {
  final ts = measure.timeSignature;
  final starts = ts.beatStarts;
  var beat = 0;
  for (var i = 0; i < starts.length; i++) {
    if (starts[i] <= localTime) beat = i;
  }
  final offset = localTime - starts[beat];
  final title = 'Beat ${beat + 1}';
  if (offset.isZero) return title;
  final label = countFor(ts, localTime, labels);
  if (label.isNotEmpty) return '$title · "$label"';
  final ratio = offset / ts.beatLengths[beat];
  return '$title + ${ratio.numerator}/${ratio.denominator}';
}

VoiceDescription? _describeVoice(Voice v, ColumnBox column, DrumKit kit) {
  final refs = column.events.where((e) => e.voice == v).toList();
  if (refs.isEmpty) return null;
  final label = v == Voice.up ? 'Hands' : 'Feet';
  final ref = refs.first;
  final event = ref.event;
  if (event == null) {
    return VoiceDescription(v, label, const ['Rest'], [noteValueName(ref.writtenValue, ref.dots)], isRest: true);
  }
  final notes = [for (final n in event.notes) describeNote(n, kit)];
  final details = <String>[
    noteValueName(ref.writtenValue, ref.dots),
    if (ref.tuplets.isNotEmpty) _tupletText(ref.tuplets),
    if (ref.tiedFromPrevious) 'held from the previous note',
    if (!ref.tiedFromPrevious) ..._eventDetails(event),
  ];
  return VoiceDescription(v, label, notes, details);
}

/// E.g. `Hi-Hat (open)` or `Snare (ghost, rimshot)`.
String describeNote(Note n, DrumKit kit) {
  final name = kit.instruments[n.instrument]?.name ?? n.instrument;
  if (n.modifiers.isEmpty) return name;
  return '$name (${n.modifiers.map(_modifierName).join(', ')})';
}

/// E.g. `dotted eighth note`.
String noteValueName(Fraction value, int dots) {
  final base = switch (value.toJson()) {
    '2' => 'double whole',
    '1' => 'whole',
    '1/2' => 'half',
    '1/4' => 'quarter',
    '1/8' => 'eighth',
    '1/16' => '16th',
    '1/32' => '32nd',
    '1/64' => '64th',
    '1/128' => '128th',
    final other => other,
  };
  final dotted = switch (dots) {
    0 => '',
    1 => 'dotted ',
    _ => 'double-dotted ',
  };
  return '$dotted$base note';
}

String _tupletText(List<(int, int)> tuplets) => tuplets.reversed.map((t) => _tupletName(t.$1, t.$2)).join(' inside a ');

String _tupletName(int actual, int normal) {
  const names = {
    2: 'duplet',
    3: 'triplet',
    4: 'quadruplet',
    5: 'quintuplet',
    6: 'sextuplet',
    7: 'septuplet',
    8: 'octuplet',
    9: 'nonuplet',
  };
  return '${names[actual] ?? '$actual-tuplet'} ($actual:$normal)';
}

List<String> _eventDetails(NoteEvent e) => [
  for (final a in e.articulations) _articulationName(a),
  if (e.grace case final g?) _graceName(g),
  if (e.roll case final r?) r.type == RollType.buzz ? 'buzz roll' : 'measured roll (${r.strokes} slashes)',
  if (e.sticking.isNotEmpty) e.sticking.map(_stickingName).join(' or '),
  if (e.dynamic case final d?) _dynamicName(d),
  if (e.hairpin case final h?) _hairpinName(h),
  if (e.text case final t?) '"$t"',
];

String _modifierName(NoteModifier m) => switch (m) {
  NoteModifier.ghost => 'ghost',
  NoteModifier.crossStick => 'cross-stick',
  NoteModifier.rimshot => 'rimshot',
  NoteModifier.bell => 'bell',
  NoteModifier.edge => 'edge',
  NoteModifier.open => 'open',
  NoteModifier.halfOpen => 'half-open',
  NoteModifier.closed => 'closed',
  NoteModifier.choke => 'choke',
};

String _articulationName(Articulation a) => switch (a) {
  Articulation.accent => 'accent',
  Articulation.marcato => 'strong accent',
  Articulation.staccato => 'staccato',
  Articulation.tenuto => 'tenuto',
};

String _graceName(GraceNotes g) {
  final kind = switch (g.count) {
    1 => 'flam',
    2 => 'drag',
    _ => 'ruff (${g.count} grace notes)',
  };
  final sticking = g.sticking;
  return sticking == null || sticking.isEmpty ? kind : '$kind, grace ${sticking.join()}';
}

String _stickingName(String s) => switch (s.trim().toUpperCase()) {
  'R' => 'right hand',
  'L' => 'left hand',
  'RL' || 'LR' || 'B' => 'both hands',
  _ => 'sticking $s',
};

String _dynamicName(Dynamic d) => switch (d) {
  Dynamic.ppp => 'ppp (very very soft)',
  Dynamic.pp => 'pp (very soft)',
  Dynamic.p => 'p (soft)',
  Dynamic.mp => 'mp (medium soft)',
  Dynamic.mf => 'mf (medium loud)',
  Dynamic.f => 'f (loud)',
  Dynamic.ff => 'ff (very loud)',
  Dynamic.fff => 'fff (very very loud)',
  Dynamic.sf => 'sf (sudden accent)',
  Dynamic.sfz => 'sfz (sudden accent)',
  Dynamic.fp => 'fp (loud then soft)',
  Dynamic.rfz => 'rfz (reinforced)',
  Dynamic.n => 'niente (fade to silence)',
};

String _hairpinName(HairpinMark h) => switch (h) {
  HairpinMark.crescendo => 'crescendo starts',
  HairpinMark.diminuendo => 'diminuendo starts',
  HairpinMark.end => 'hairpin ends',
};

/// A spoken summary of the whole score header, e.g. `Rock Beat. 4/4, quarter = 100. 8 bars.`
String describeScore(Score score) {
  final parts = <String>[
    ?score.title,
    ?score.subtitle,
    [
      '${score.timeSignature.beats}/${score.timeSignature.beatValue}',
      if (score.tempo case final t?) '${_beatUnitName(t.beatUnit)} = ${_number(t.bpm)}',
    ].join(', '),
    '${score.measures.length} ${score.measures.length == 1 ? 'bar' : 'bars'}',
  ];
  return '${parts.join('. ')}.';
}

String _beatUnitName(Fraction unit) {
  final dotted = unit.numerator == 3;
  final base = dotted ? Fraction(1, unit.denominator ~/ 2) : unit;
  return noteValueName(base, dotted ? 1 : 0).replaceAll(' note', '');
}

String _number(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

/// A spoken summary of one bar, e.g. `Bar 1, 4/4. Beat 1: Hi-Hat, Bass Drum. "&": Hi-Hat.`
String describeMeasure(MeasureBox measure, Score score, {CountLabels labels = const CountLabels()}) {
  final ts = measure.timeSignature;
  final out = StringBuffer('Bar ${measure.index + 1}, ${ts.beats}/${ts.beatValue}.');
  for (final c in measure.columns) {
    final hit = describeHit(NotationHit(measure.index, c, measure), score, labels: labels);
    final played = [
      for (final v in hit.voices)
        if (!v.isRest) ...v.notes,
    ];
    if (played.isEmpty) continue;
    final where = describePosition(measure, c.localTime, labels);
    out.write(' $where: ${played.join(', ')}.');
  }
  return out.toString();
}
