# Writing exercises

Exercises live in `assets/library/*.yaml`, one collection per file. The app picks up every
`.yaml` file in that folder; nothing else needs registering.

Your own files can live in any folder instead (on macOS, Windows and Linux): pick it with the
folder button on the home screen. Its `.yaml` files are added to the built-in ones (a file with
the same name as a built-in one replaces it), the app remembers the folder, and saving a file
reloads the library, including an exercise that is open. Run `flutter test test/library_test.dart`
after editing: it builds every exercise with every variation and lists problems with file and
line. The app shows the same problems behind the warning icon on the home screen.

## A collection file

```yaml
collection: Grooves              # title
category: Time keeping           # home screen section (collections with the same category group together)
order: 10                        # position on the home screen (lower first)
time: 4/4                        # default meter for the parts below (optional)
description: Core beats ...

parts:                           # named drum parts, written as tabs
  rock-8ths: |
    hh | xxxxxxxx |
    sn | ..x...x. |
    bd | x...x.x. |

  shuffle:                       # a part with its own meter
    time: 12/8
    tab: |
      hh | x.x x.x x.x x.x |

exercises:
  - id: rock-basic               # unique in the file; the full id is grooves/rock-basic
    title: Basic rock beat
    level: 1                     # 1 beginner .. 5 expert
    tempo: 90
    tags: [rock, 8ths]
    description: |
      Shown on the exercise page.
    part: rock-8ths              # or `tab: |` with the tab inline
    variations:
      - name: Ride instead of hi-hat
        do: replace hh with ride
      - name: In 6/8
        description: Optional longer text.
        do: |
          time 6/8
          accent on 1
      - swing                    # a bare line is both the name and the change
```

### Combining parts

`part:` accepts an expression:

| Expression | Meaning |
| --- | --- |
| `a` | the part |
| `a + b` | both at once; the shorter repeats until they line up (3 against 4 takes three bars) |
| `a then b` | one after the other |
| `a x3` | three times |
| `threes*` | every part whose name starts with `threes`, in a row |
| `grooves/rock-8ths` | a part from another file |

### Cells

A cell is a short rhythm on one instrument. A `cells` entry defines parts `<name>-1`,
`<name>-2`, ... and `<name>` (all of them in a row):

```yaml
cells:
  - name: threes
    grid: 16th                 # 8th, 16th, triplet, quintuplet, ...
    instrument: sn
    items: [x.., .x., ..x, xx., .xx, x.x]
```

A cell of three 16ths does not fill a bar; when it's shown it repeats until it ends on a
barline (three bars of 4/4). Combine cells with an ostinato: `part: threes-1 + bd-quarters`.

## Tabs

```text
time 4/4
hh | xxxx xxxx xxxx xxxx |
sn | .... x... .... x... |
bd | x... ..x. x.x. .... |
st | RLRL RLRL RLRL RLRL |
```

- One row per instrument, bars separated by `|`. Every row of a block needs the same number of bars.
- Inside a bar, **spaces separate beats**. The number of characters in a beat is its
  subdivision: `xx` 8ths, `xxx` triplets, `xxxx` 16ths, `xxxxx` quintuplets, `xxxxxx` sextuplets.
  Beats in one bar can differ (`xxx xxxx x.x. 2:xxx`).
- A bar **without spaces** is split evenly over the beats (`xxxxxxxx` is 8ths in 4/4). If it
  can't be split evenly it covers the whole bar: `xxxxx` in 4/4 is five against four, `xxxx` in
  3/4 is four against three.
- `2:xxx` stretches a group over two beats (three against two).
- In compound meters (6/8, 12/8) a beat is a dotted quarter: `x.x x.x` in 6/8 is a shuffle.
- A blank line starts a new block of bars, and so does a row naming an instrument the block
  already has. `time 3/4` on its own line changes the meter.
- `#` starts a comment.
- Notes are written as short as the rhythm allows; rests fill the gaps; tuplets are chosen
  automatically.

### Long exercises

Write a long exercise a line at a time, as it's printed. For one instrument, repeating the
row is enough; each row continues where the one above ended (see `reading.yaml`):

```text
sn | x.....x.x..x.... | ..x...x..x..x... | ....x...x..x.... | ..x..x..x....... |
sn | x..x...x..x...x. | ..x.x...x..x.... | x..x....x..x.... | x..x..x...x.x... |
```

With several instruments, separate the lines with a blank line:

```text
hh | xxxxxxxx | xxxxxxxx |
bd | x...x... | x.x.x... |

hh | xxxxxxxx | xxxxxxxx |
bd | x..x.x.. | x...x.x. |
```

On screen the bars are laid out to fit the width, so a line in the file may wrap or join the
next one. Variations like `bars 1-8` pick a section.

For reading pages, suggest an even layout, where every bar has the same width and the barlines
line up from line to line:

```yaml
    layout:
      bars-per-line: 4     # implies even bars; drops to 2 or 1 on every line when too narrow
      even-bars: true      # same widths, as many bars per line as fit
      proportional: true   # space notes by time alone
      staff: two-lines     # drum set on two lines, hands and feet (default five-lines)
```

The Display menu can override these ("Even bar widths", "Bars per line", "Space notes by time",
"Five-line staff" or "Two lines"), and "Use the exercise's layout" goes back to the suggestion.

A `layout` at the top of a file applies to every exercise in it (or every page of a source); an
exercise or a page can set its own `layout`, changing only the options it names.

## Exercises made from others

`from:` makes an exercise out of another one, in any file. It takes over the tempo, level, layout,
kit, items and variations, and gives its own for those it names; `do:` changes the music:

```yaml
  - id: rock-on-the-ride
    title: Rock on the ride
    from: grooves/rock-basic
    do: replace hh with ride
    tempo: 100
```

For a [page of short exercises](#pages-of-short-exercises), `item: 5` takes only that number.

`variations-for:` at the top level of a file adds variations to exercises of other files:

```yaml
variations-for:
  grooves/rock-basic:
    - name: Pulse
      do: accent hh on beats
```

What is written and saved in the app uses these two (and `homework:`, below). "Export my exercises and
homework" on the home screen gives it all as a library file, ready to put in a library folder or in `assets/library`.
Don't call it `my-exercises.yaml`, the name the app uses for what it keeps itself.

## Pages of short exercises

A page of a groove book, with many short numbered exercises, is one exercise with `items`.
Each item is a tab, a part expression, or a map with `tab` or `part` and a `title`. `over` is
layered with every item, so the items only need what changes (see `pages.yaml`):

```yaml
  - id: bass-drum-8ths
    title: Bass drum on 8ths
    tempo: 80
    over: hands-8ths              # a part name or an inline tab
    items:
      - bd | x...x... |           # No. 1
      - bd | x.x.x... |           # No. 2
      - title: Two bars           # No. 3
        tab: |
          cr | x....... | ........ |
          bd | x..x.x.. | x.x.x..x |
      - some-other-part + bd-quarters
    variations:
      - name: Ride instead of hi-hat
        do: replace hh with ride
      - name: Each one twice
        do: repeat 2
```

The exercise page shows a number picker. **All** shows the whole page with each item's number
in a box above it, a double barline between items, and playback straight through. Tap a note
there to jump to that item. Variations apply to each item separately, so `repeat 2` plays every
item twice before the next.

### Strokes

| Character | Stroke |
| --- | --- |
| `.` `-` | nothing |
| `x` | normal |
| `X` (any capital) | accented |
| `o` | open hi-hat (a normal hit on drums) |
| `+` | closed hi-hat |
| `h` | half-open hi-hat |
| `g` | ghost note |
| `f` | flam |
| `d` | drag |
| `z` | buzz roll |
| `r` | rimshot |
| `c` | cross-stick |
| `b` `k` `e` | bell, choke, edge (cymbals) |

The `st` row puts sticking (`R`, `L`, `B`) under the notes in the same slots.

### Instruments

`hh` hi-hat, `hf` hi-hat foot, `sn` snare, `bd` bass drum, `rd` ride, `rb` ride bell,
`cr` crash, `cr2`, `spl` splash, `ch` china, `t1` `t2` `t3` toms, `ft` floor tom, `ft2`,
`cb` cowbell, `wb` woodblock, `tb` tambourine, `cl` clap, `bd2` second bass drum, `rh` and `lh`
the right and left hand on a pad (also `R` / `L`, `right` / `left`). Longer names work too
(`kick`, `floor tom`, `hi-hat foot`). See `lib/library/instruments.dart`.
In the app, Help → Writing changes lists every instrument with all its names and where it is
written on five and on two lines, as well as kinds of notes, positions and every change.

## Sources: books, pages and shared variations

A file that starts with `source:` instead of `collection:` holds material for other files, like
the pages of a reading book. Its pages are numbered as in the book (they can skip numbers), each
with an optional title:

```yaml
source: Syncopation
author: Ted Reed                # optional, shown on the card
tempo: 70                       # tempo, level, tags, layout, kit and variations apply to every page
layout:
  bars-per-line: 4
pages:
  36:
    layout: {staff: two-lines}  # per page, over the source's layout
    tab: |
      hh | x.x.x.x.x.x.x.x. |
      bd | x.......x....... |
  37: |
    sn | x.....x.x..x.... | ..x...x..x..x... |
  38:
    title: Eighth-note rests
    tab: |
      sn | x..x...x..x...x. | ..x.x...x..x.... |
  40: |
    sn | ....x.x...x.x... | ...xx.x..x..x... |
variations:
  - name: Bass drum on quarters
    do: add bd on beats
```

Sources are listed under "Sources" on the home screen, where every page can be opened and
practiced on its own ("Page 38: Eighth-note rests"); homework can name one as
`syncopation/38`. Other files use pages as parts:

| Part | Plays |
| --- | --- |
| `syncopation/37` | page 37 |
| `syncopation/37-40` | pages 37, 38 and 40 (a range takes the pages the source has) |
| `syncopation/37, 40 x2` | pages 37 and 40, twice |
| `syncopation/40 then fills/a` | page 40, then another part |

When more than one page is played, each starts after a double barline with a boxed "p. 37".

A page with several short numbered exercises has `items` instead of a tab, written like the
items of a [page of short exercises](#pages-of-short-exercises), with an optional `over` layered
under every one and its own `tempo` or `time`:

```yaml
pages:
  12:
    title: Bass drum variations
    tempo: 90
    over: hh | xxxxxxxx |
    items:
      - bd | x...x... |             # 12.1
      - bd | x.x.x... |             # 12.2
      - title: Two bars             # 12.3
        tab: |
          bd | x..x.x.. | x.x.x..x |
  13: |
    sn | ..x...x. |
```

The page opens with a number picker, like any page of short exercises. Its exercises are
named with a dot: homework can use `exercise: grooves/12.3`, and parts can play them:

| Part | Plays |
| --- | --- |
| `grooves/12.3` | exercise 3 on page 12 (over the page's `over` part) |
| `grooves/12.1-2, 13` | exercises 1 and 2 of page 12, then page 13 |
| `grooves/12` | every exercise on page 12 in a row, each with a boxed "12.1", "12.2", ... |

Any file can also define `variation-sets`, named lists of variations, and use them in a
`variations` list with `- set: name` (in the same file) or `- set: file/name`. A source with only
variation sets has nothing to open, so it is not shown on the home screen:

```yaml
source: Odd groupings
variation-sets:
  odd-groupings:
    - name: Left hand in fives
      do: add lh on 1, 3 and 4 of every 5/16
    - name: Left hand in sevens
      do: add lh on 1, 3, 5 and 6 of every 7/16
```

```yaml
    part: syncopation/1-2
    do: replace sn with rh
    variations:
      - set: groupings/odd-groupings
      - name: Lines 1 and 2 only
        do: bars 1-8
```

### Names of your own

Changes that come up often can get a name of your own, like the ones you and a teacher use. Any file
can define them in `lingo:` (the bundled ones are in `lingo.yaml`), with `<inst>` where the instrument
goes:

```yaml
lingo:
  var 2: add <inst> on 2, 3, and 4 of every 4/16
  trade: |                      # several changes, one per line
    remove <inst> in even bars
    accent <inst> on 1
```

A name is then a change like any other, with its instrument: `var 2 on rd`, `var 2 on rh`. One without
`<inst>` in it is used alone, like `hihat threes` for `add hh, open hh, hf in turn on every 1/32`. It
works in every file and in the app, which suggests it, gives it a color and shows what it stands for.

- A name can't start with a word that starts a change (`double threes`), so it is never mistaken for
  one. It can't have `#` or `,` in it either, and each is defined once.
- Nothing can follow the instrument, or a name that takes none.
- A name can use the ones defined above it, so a whole setup can have one too:

  ```yaml
  lingo:
    135 every 7: add <inst> on 1, 3, and 5 of every 7/16
    7s with 135: |
      repeat 7
      remove hh
      135 every 7 on <inst>
  ```

- Changing what a name stands for changes every lesson that uses it; for something new, add a name.

## Pad practice

Mark pad homework with `kit: pad`; it gets a "Pad" label in the library and in homework. A part
for the hands can be written three ways:

```yaml
parts:
  singles: |                  # one drum with sticking; B is both hands
    sn | XxxxXxxxXxxxXxxx |
    st | BLRLRLRLBLRLRLRL |
  two-hands: |                # a row per hand
    R | x.....x.x..x.... |
    L | x.xx.x.xx.x.xx.x |

exercises:
  - id: syncopation-over-fives
    kit: pad
    part: syncopation/1-2
    do: |                     # changes applied to the part before any variations
      replace sn with rh
      add lh on 1, 3 and 4 of every 5/16
```

When some note is played by both hands, the part is shown on a two-line staff: the right hand on
the upper line with stems up, the left hand on the lower line with stems down, and a flam's grace
note on the other hand's line. Otherwise it is shown on one line with the sticking under it. The
Display menu's "Hands" options switch between the two for any hands-only part.

## Variations

A variation is plain text, one change per line, applied top to bottom. Selected variations
stack in the order they were picked; "Write your own" in the app adds lines on top, suggests what
can come next, and shows errors while you type. It also warns about lines that change nothing, such
as `add hh on 4let with splash` where no splash plays there; the library tests fail on those.

| Change | Example |
| --- | --- |
| `time <meter> [continuous]` | `time 6/8`, `time 7/8 (2+2+3)`, `time 3/4 continuous` |
| `tempo <bpm>` / `+10` / `80%` | `tempo 70%` |
| `swing [16ths]` / `straight` | `swing` |
| `replace <inst> with <inst> [where]` | `replace hh with ride on beats` |
| `replace <inst> with <inst>, <inst>... in turn` | `replace accented sn with t1, t2, ft in turn` (each note goes to the next drum, across barlines) |
| `<change>, <change>... [inst] in turn [where]` | `accent, ghost lh in turn` (accent the first, ghost the second, and so on; `-` leaves a note as it is) |
| `add <inst>, <inst>... in turn on <positions>` | `add hh, open hh, hf in turn on every 1/32` (one note at each position; `-` leaves it empty) |
| `swap <inst> and <inst>` | `swap sn and bd` |
| `add [techniques] <inst> on <positions> [in <bars>]` | `add hf on 2 and 4`, `add buzz sn on 2 and 4`, `add accented flam sn on 4`, `add crash with bd on 1 in bar 1` |
| `remove [inst] [where]` | `remove sn except on 2 and 4` |
| `keep only <insts>` | `keep only hh, sn` |
| `accent` / `ghost` / `unaccent [inst] [where]` | `accent every 3rd note` |
| `open` / `close` / `half-open [inst] [where]` | `open hh on 4&` |
| `flam` `drag` `ruff` `buzz` `rimshot` `cross-stick` `bell` `choke` | `flam sn on 2 and 4` |
| `plain [inst] [where]` | removes accents, ghosts and techniques |
| `fill <grid> with [techniques] <inst> [where]` | `fill 16ths with ghost sn` |
| `double <inst> [by <duration>]` | `double ghost sn by 1/32` (the second stroke keeps the sticking) |
| `shift [inst] by <duration> [earlier]` | `shift bd by 16th` |
| `half time` / `double time` | |
| `play <grid> as <grid>` | `play 16ths as triplets` |
| `sticking <letters or name> [lead left]` | `sticking paradiddle`, `sticking RLRRLL` |
| `sticking natural [<grid>]` | right on the beats and "ands", left on "e" and "a" (hand to hand in 16ths) |
| `lead left` | swaps R and L |
| `repeat <n>` / `bars <a>-<b>` | `repeat 2`, `bars 1-2` |
| `use <part>` / `layer <part>` / `then <part>` | `use threes-2`, `layer bd-quarters` |
| `crescendo` / `decrescendo [inst] [where] [from <dyn>] [to <dyn>]` | `crescendo from p to f in bar 2` |
| `dynamic <dyn> [inst] [where]` | `dynamic mf`, `dynamic ff on 1 in bar 4` |

**Positions**: `1`, `2 and 4`, `1&`, `3e`, `4a`, `&` (every "and"), `e`, `a`, `trip`, `let`,
`the and of 2`, `the e of 3`, `beats`, `offbeats`, `backbeats`, `every 8th` (or just `8ths`),
`every 16th` (`16ths`), `every 3rd 32nd`, `every triplet` (`triplets`), `every 3rd note`,
`every other 8th`, `every dotted 8th`, `everywhere`. In compound beats `&` and `a` are the second
and third 8th.

Positions can also follow another instrument: `add bd on every sn`, `accent every other hh`,
`add crash on sn in bar 1`. To pick specific hits in a group of notes, name the slots:
`accent lh on 2 of every 2 lh`, `ghost lh on the first of every 2 lh`,
`accent on 1st and 3rd of every 4 notes`. Any position can be moved by a duration: `add sn 1/16 after every bd`,
`add hf an 8th before 3`. A position moved past the end of
the pattern wraps around to its start.

`last` counts from the end, so it works in any time signature: `last 1/16` (or `last 16th`),
`last triplet`, `last 2 8ths` and `last beat` are at the end of the bar. Add a beat for the end of that
beat: `last 1/16 of beat 2` (or `on beat 2`), `last 1/16 of beats 2 and 4`, `last triplet of every beat`.
For example, `add splash on last 1/16 in bar 2`. Numbers after the beat belong to it, so write other
positions first: `on 1 and last 1/16 of beat 2`.

For figures that repeat in groups of an odd length, name the slots inside each group:
`add bd on 1, 3 and 4 of every 5/16` plays the 1st, 3rd and 4th 16th of every five 16ths, and
`add bd on every 5/16 at 1/16, 3/16 and 4/16` says the same thing. The slots are the group's own
note value: 16ths in `5/16`, 8ths in `3/8`, 16ths in `dotted 8th`. Groups run across barlines; the
last group is cut off at the end of the pattern, keeping only the notes that fit. To make the groups
line up, repeat the pattern first: two bars of 4/4 hold 32 16ths, so `repeat 5` before the `add`
gives 160, exactly 32 groups of five.

**Kinds of notes**: before an instrument, a kind picks only some of its notes: `plain` (no accent,
ghost or technique), `accented`, `unaccented`, `ghost`, `flam`, `drag`, `ruff`, `buzz`, `open`,
`closed`, `half-open`, `rimshot`, `cross-stick`, `choked`, and by the sticking `right-hand` /
`left-hand` (or `right` / `left`): `replace left-hand sn with ft`. They combine (`accented flam sn`), and
without an instrument pick those notes anywhere (`remove ghost notes`). They work wherever notes
are picked: `double plain sn by 1/32`, `add cr on every accented sn`, `add hf with ghost sn`,
`replace accented sn with t1`. Over a reading page,

```
accent on sn
add sn on every 16th
sticking rl
double plain sn by 1/32
```

accents the written notes, fills the other 16ths, and doubles only the added ones.

**Where**: `on <positions>`, `except <positions>`, `in bar 2`, `in bars 1-2`, `in last bar`,
`in odd bars`, `in every 4th bar`, `in every other bar`, `in every 2 bars`, `with <inst>` (only where
it also plays), `without <inst>`, `between <inst> and <inst>` (from each note of the first up to,
not on, the next note of the second: `add hh on every 16th between accented sn and bd` keeps the
hi-hat going from every accent until the bass drum).

**Durations**: `16th`, `8th`, `quarter`, `half`, `1/4`, `1/2`, `quarter-note`, `dotted 8th`,
`triplet`, `16th triplet`, `beat`, `1/8`, `2 16ths`.

**Grids**: `8ths`, `16ths`, `32nds` (`32ths`), `64ths`, `1/16`, `16th-notes`, `triplets`,
`16th triplets`/`sextuplets`, `quintuplets`, `septuplets`.

**Dynamics**: `ppp` to `fff`, `sfz`. A crescendo marks the first and last selected notes.

Errors point at the words that are wrong: in `add snair on 2` only `snair` is underlined.

### Changing the meter

`time` maps beats one to one. Within a beat, straight subdivisions become triplet ones and
back: a hi-hat playing every 8th keeps playing every note of the new grid; single notes move to
the nearest slot (the "and" lands on the last triplet note, which gives the shuffle feel).
By default each bar is rewritten on its own: a 4/4 bar in 3/4 keeps beats 1 to 3, and in 6/8 it
keeps beats 1 and 2 (so the backbeat on 2 stays on beat 2). Add `continuous` to let the pattern
run through every beat across barlines instead; it repeats until it lines up with the new bar.

## Homework

Homework can be written in the app: the + next to "Homework" on the home screen. Or in a file; any file
can have a `homework:` list (the bundled one is `homework.yaml`):

```yaml
homework:
  - title: Lesson 2 — ghost notes
    date: 2026-12-01
    due: 2026-12-08
    notes: Keep the ghost notes low and even.
    items:
      - exercise: grooves/funk                         # collection-file/exercise-id
        variations: [No ghosts (learn the frame first)] # variation names, applied in order
        do: accent on 1                                 # extra changes (optional)
        tempo: 70
        note: Shown at the top of the exercise.
      - exercise: pages/bass-drum-8ths
        item: 5                                         # a numbered item of a page
```

`exercise` can name several pages of a book, as in a part: `mini-monster/13, 15` or
`mini-monster/13-15` gives an item for each page.

`variations` takes names of variations the exercise has, which stack in order. It also takes
changes written on the spot, and each of those is a version of its own, listed separately:

```yaml
      - exercise: the-new-breed/16
        variations:
          - |                                           # shown as written
            replace sn with rh
            tempo 75
          - name: Doubled                               # shown by its name
            do: |
              replace sn with rh
              double rh by 1/32
              tempo 75
```

Names in the same list, and a `do`, apply to every version.

When several versions share the same setup, put it in `start:` (applied before each version; an
empty `-` is the version with nothing added). Add `swap-hands: true` to also generate a hands-swapped
(`lead left`) copy of every version — handy for pad homework:

```yaml
      - exercise: the-new-breed/16
        swap-hands: true
        tempo: 65
        start: |
          swap sn with rh
          add lh on 1 of every 3/32
        variations:
          -
          - double rh by 1/16
          - double rh by 1/32
```

The tempo can also be one of the changes (`tempo 65`), when versions differ in it.

`title:` and `date:` are optional. Lessons with a date come first, newest at the top. Undated lessons
keep their order in the file (newest at the top) and get a label from their exercises. With several
files, those of the file with the lowest `order:` come first; lessons with `older: true` come after
all the others. A lesson can have an `id:`; the same id in a later file replaces it. The app uses
these for the lessons written in it.

The newest lesson is shown on the home screen; "All homework" opens the full list, by lesson or by
page, with a search. Lessons are numbered from the oldest (the last one in the list), so a new lesson
at the top doesn't change the numbers of the others. A key the app doesn't know (`swap-hand:`) is
reported as a problem.

The practice history goes by the notes: changes written in other words, or a renamed variation, keep
what was practiced. A different tempo is still the same version.

## Formatting

`tool/format.sh` formats all the code and the YAML files (with [Prettier](https://prettier.io), which
needs Node.js). It leaves tabs and changes as they are, except for their indentation. CI fails on
files that are not formatted.
