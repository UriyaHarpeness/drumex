import 'variation.dart';

/// A shorter way to write [count] lines of changes, from the 1-based [line] on.
typedef SimplerLines = ({int line, int count, String text});

/// The largest group written out step by step; a longer list is no easier to read.
const _maxSteps = 8;

/// Finds lines that each take their turn in a group and together fill all of it, which "in turn" says
/// in one line: `add hh on 1 of every 2/16` and `add hf on 2 of every 2/16` are `add hh, hf in turn on
/// every 1/16`.
SimplerLines? simplify(String text) {
  final lines = [for (final line in text.split('\n')) _TurnLine.parse(line)];
  for (var from = 0; from < lines.length; from++) {
    final first = lines[from];
    if (first == null) continue;
    final steps = List<String?>.filled(first.size, null);
    var to = from;
    for (; to < lines.length; to++) {
      final line = lines[to];
      if (line == null || !line.sharesGroupWith(first) || line.slots.any((s) => steps[s - 1] != null)) break;
      for (final slot in line.slots) {
        steps[slot - 1] = line.step;
      }
    }
    if (to - from < 2 || steps.contains(null)) continue;
    return (line: from + 1, count: to - from, text: first.inTurn(steps.join(', ')));
  }
  return null;
}

/// `add <step> on <slots> of every <size>/<unit>`, or `<step> <notes> on <slots> of every <size> <notes>`.
class _TurnLine {
  /// What is added, or the technique the notes get.
  final String step;
  final List<int> slots;
  final int size;

  /// The length of a slot (`32` in 3/32) when adding notes; otherwise the notes that are counted.
  final String unit;
  final bool adds;

  _TurnLine._(this.step, this.slots, this.size, this.unit, {required this.adds});

  static final _add = RegExp(r'^add ([^,]+?) on (.+) of every (\d+)/(\d+)$', caseSensitive: false);
  static final _technique = RegExp(r'^(\S+) ([^,]+?) on (.+) of every (\d+) (.+)$', caseSensitive: false);
  static final _slot = RegExp(r'^(\d+)(?:st|nd|rd|th)?$');

  static _TurnLine? parse(String line) {
    final text = line.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (_add.firstMatch(text) case final m?) return _of(m[1]!, m[2]!, m[3]!, m[4]!, adds: true);
    final m = _technique.firstMatch(text);
    if (m == null || !noteTechniques.contains(m[1]!.toLowerCase())) return null;
    // Counting other notes than those it changes can't be said with "in turn".
    if (m[2]!.toLowerCase() != m[5]!.toLowerCase()) return null;
    return _of(m[1]!, m[3]!, m[4]!, m[2]!, adds: false);
  }

  static _TurnLine? _of(String step, String slotsText, String sizeText, String unit, {required bool adds}) {
    final size = int.parse(sizeText);
    if (size < 2 || size > _maxSteps) return null;
    final slots = <int>{};
    for (final word in slotsText.split(RegExp('[, ]+'))) {
      if (word == 'and') continue;
      final slot = int.tryParse(_slot.firstMatch(word)?[1] ?? '');
      if (slot == null || slot < 1 || slot > size || !slots.add(slot)) return null;
    }
    return _TurnLine._(step, slots.toList(), size, unit, adds: adds);
  }

  bool sharesGroupWith(_TurnLine o) => adds == o.adds && size == o.size && unit.toLowerCase() == o.unit.toLowerCase();

  String inTurn(String steps) => adds ? 'add $steps in turn on every 1/$unit' : '$steps $unit in turn';
}
