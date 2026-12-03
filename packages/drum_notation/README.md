# drum_notation

Drum set notation rendering for Flutter, engraved with the SMuFL [Bravura](https://github.com/steinbergmedia/bravura) font (SIL OFL, see `fonts/Bravura-OFL.txt`).

You describe *what* is played; the package handles engraving: splitting into dotted/tied values, rests, beaming, stems, tuplet brackets, ties, spacing, line breaks, and the playback cursor.

## Quick start

```dart
import 'package:drum_notation/drum_notation.dart';

final score = Score(
  title: 'Groove',
  tempo: Tempo(96),
  measures: [
    Measure(
      up: [ // hands, stems up
        for (var i = 0; i < 8; i++)
          NoteEvent([const Note(Drums.hihat), if (i == 2 || i == 6) const Note(Drums.snare)], Dur.eighth),
      ],
      down: [ // feet, stems down; missing time is filled with rests
        NoteEvent.single(Drums.bass, Dur.quarter),
        Rest(Dur.quarter),
        NoteEvent.single(Drums.bass, Dur.eighth),
        NoteEvent.single(Drums.bass, Dur.eighth),
      ],
    ),
  ],
);

DrumNotationView(score: score, controller: controller, onTap: (hit) => ...);
```

See `lib/samples.dart` for scores exercising every feature.

## Model

| Concept | Type |
| --- | --- |
| Score | `Score` (title, subtitle, composer, tempo, swing, time signature, kit, measures) |
| Bar | `Measure(up:, down:)` or `Measure.combined([...])` (notes routed to voices by instrument), with optional `timeSignature`, `tempo`, `beamGroups`, `barline` changes |
| Voice content | `NoteEvent`, `Rest`, `Tuplet` (nestable) |
| Notehead | `Note(instrument, modifiers: {...}, notehead: override)` |

**Durations** are exact `Fraction`s of a whole note and are *written* values: inside `Tuplet(5, 4, ...)` a sixteenth is still `Dur.sixteenth`. Any duration is accepted. Values that aren't a single (dotted) note, or that cross beats or the barline, become tied notes following standard engraving rules. Notes that overflow a bar continue (tied) into the next bar.

**Per note** (`NoteModifier`): `ghost`, `crossStick`, `rimshot`, `bell`, `edge`, `open`, `halfOpen`, `closed`, `choke`.

**Per event**: `articulations` (accent, marcato, staccato, tenuto), `roll` (`Roll.buzz()`, `Roll.tremolo(n)`), `grace` (`GraceNotes.flam/drag/ruff` or custom), `sticking` (rows, e.g. `['R', 'L']`), `dynamic`, `hairpin` (start crescendo/diminuendo, end), `text`, `count` override, `tie`, `beam` control (`breakBefore`, `join`, `none`).

**Tuplets**: `Tuplet(actual, normal, children, number:, bracket:)`. They nest to any depth, and each voice has its own (e.g. hands in 5 over feet in 3). Brackets are hidden automatically when the beam already shows the group. A ratio (`5:3`) is shown when the tuplet isn't conventional.

**Notation key**: `DrumKit.standard()` follows Weinberg/PAS. Override or add instruments (staff position in half-spaces from the middle line, notehead shape, default voice):

```dart
final kit = DrumKit.standard().withInstruments([
  const InstrumentDef(id: 'pad1', name: 'Pad 1', staffPosition: 7, notehead: NoteheadShape.triangleUp),
]);
```

**Time signatures**: `TimeSignature(7, 8, grouping: [2, 2, 3], showGrouping: true)`, common and cut symbols. The grouping drives beaming, rest/tie splitting and counting.

**JSON**: `Score.toJson()` / `Score.fromJson()` round-trip everything, including custom kits.

## Display

`NotationStyle` controls size (`staffSpace`), colors (`withColors(NotationColors.dark)`, or `NotationColors.of(brightness)` to follow the app theme), counts (`showCounts`, `countLabels`), sticking (above/below), legend, header, measure numbers, dynamics, beaming options (`beamOverRests`, `eighthsByHalfBar`), sloped beams, spacing, and line breaking. A last line that is at least `justifyLastSystemRatio` full is stretched to the full width; a shorter one keeps the spacing of the line above.

`DrumNotationView`:
- `mode`: `NotationLayoutMode.page` (wraps lines) or `.continuous` (one horizontal line).
- `controller`: a `NotationController`. Set `position` (whole notes) or `setSeconds(...)` / `setElapsed(...)` from your clock or audio; the view draws the cursor, highlights the current notes, and auto-scrolls (`followCursor`).
- `style.cursorMode`: `smooth` (moving line), `stepped` (jumps from note to note with a short `cursorGlide`), `column` (box over the sounding notes), `beat` (box over the beat), or `none` (highlight only).
- `onTap`: returns a `NotationHit` with the bar and, if close enough, the column with its `EventRef`s (voice, index path into your elements, source `NoteEvent`).
- Pinch, trackpad and ctrl+wheel zoom (`enableZoom`, `minScale`, `maxScale`).
- Screen readers get a summary of the header and a description of every bar; activating a bar calls `onTap`.

`describeHit(hit, score)` turns a tap into readable text (bar, beat and count, instruments, techniques, note value, tuplets, sticking, dynamics). `describeMeasure` and `describeScore` summarize bars and scores.

## Practice

`PracticePlayer(vsync:, controller:, onClick:)` plays a score for practice and moves the controller's cursor. `PracticeSettings` covers:
- a bar range (`fromMeasure`, `toMeasure`) and `loop`,
- `tempoScale` relative to the written tempo,
- a tempo ramp after each loop (`rampStep`, up to `rampTarget`),
- `countInBars`,
- a metronome `click`, with `clickSubdivision` clicks per beat (accented downbeats).

The package doesn't play audio itself: `onClick` receives each `PracticeClick` at the moment it should sound (clicks are scheduled ahead on timers, not on frames). The demo app plays them with `flutter_soloud`. `PracticePlan` is the underlying pure schedule, if you drive playback yourself.

`NotationExporter.png(...)` and `.pdf(...)` render outside the widget tree. PDFs are vector (glyphs as outlines, text in Helvetica, or pass a TrueType `textFont` for non-Latin text), and systems are never split across pages.

For custom rendering, `NotationLayouter(score, style).layout(width:)` returns the positioned `DrawCommand`s, system/bar/column boxes and the timeline.

## Development

- `flutter test` runs the engine, practice and golden tests and writes sample renders to `build/renders/`.
- Golden images live in `test/goldens/`. After an intended rendering change, run `flutter test --update-goldens test/golden_test.dart` and review the diffs. Comparisons tolerate 0.5% differing pixels for font antialiasing differences between machines.
- `python3 tool/gen_outlines.py` (needs `pip install fonttools`) regenerates the glyph outlines used by the PDF export.
- `python3 tool/gen_glyphs.py` regenerates `lib/src/render/glyphs.g.dart` from the SMuFL metadata in `tool/smufl/`.
