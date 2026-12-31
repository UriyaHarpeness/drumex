# DrumEx

A drum practice app: a library of exercises shown in proper drum notation, with variations
you stack on top ("in 6/8", "ride instead of hi-hat", "accent every 3rd note"), a click, a
playback cursor and practice tools (looping any bars, count-in, tempo ramps, a gap click, a mixer and
a practice history). Exercises, variations and homework can also be written, saved and exported in the app,
and backed up to a file together with the practice history.

The previous C++/ImGui version lives on the `legacy-cpp` branch.

## Layout

| Path | What |
| --- | --- |
| `lib/` | The app: library, exercise page, practice tools, settings |
| `lib/library/` | Tab parser, variation language, exercise library (pure Dart) |
| `assets/library/*.yaml` | The exercises, one collection per file |
| `docs/authoring.md` | How to write exercises, variations and homework |
| `packages/drum_notation/` | The notation renderer (Bravura/SMuFL), playback timeline and cursor |

## Running

```sh
flutter run -d macos
# open an exercise straight away while writing it:
flutter run -d macos --dart-define=DRUMEX_OPEN=grooves/rock-basic "--dart-define=DRUMEX_VARIATIONS=In 6/8"
```

## Formatting

```sh
tool/format.sh           # Dart and YAML; needs Node.js for Prettier
tool/format.sh --check   # only report, as CI does
```

## Tests

```sh
flutter test                              # app, including every library file with every variation
(cd packages/drum_notation && flutter test)
```

Notation reference images are in `packages/drum_notation/test/goldens`; after an intended
rendering change, update them with `flutter test --update-goldens` and review the diff.
