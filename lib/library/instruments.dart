import 'package:drum_notation/drum_notation.dart';

/// Names accepted for each instrument in tabs and variations (case-insensitive).
const instrumentAliases = <String, List<String>>{
  Drums.hihat: ['hh', 'hihat', 'hi-hat', 'hat', 'hats'],
  Drums.hihatFoot: ['hf', 'hhf', 'hihat foot', 'hi-hat foot', 'hh foot', 'foot hh', 'pedal hh', 'hat foot'],
  Drums.hihatFootSplash: ['hfs', 'hihat splash', 'hi-hat splash', 'foot splash'],
  Drums.snare: ['sn', 'snare', 'sd'],
  Drums.bass: ['bd', 'bass', 'kick', 'bass drum', 'kick drum', 'k'],
  Drums.bass2: ['bd2', 'kick 2', 'bass 2', 'bass drum 2', 'left kick'],
  Drums.ride: ['rd', 'ride', 'ride cymbal'],
  Drums.rideBell: ['rb', 'ride bell', 'bell'],
  Drums.crash: ['cr', 'crash', 'crash cymbal'],
  Drums.crash2: ['cr2', 'crash 2'],
  Drums.splash: ['spl', 'splash'],
  Drums.china: ['ch', 'china'],
  Drums.stack: ['stk', 'stack'],
  Drums.highTom: ['t1', 'ht', 'high tom', 'tom 1', 'rack tom'],
  Drums.midTom: ['t2', 'mt', 'mid tom', 'tom 2'],
  Drums.lowTom: ['t3', 'lt', 'low tom', 'tom 3'],
  Drums.floorTom: ['ft', 'floor tom', 'floor', 't4'],
  Drums.floorTom2: ['ft2', 'floor tom 2', 't5'],
  Drums.cowbell: ['cb', 'cowbell'],
  Drums.woodblock: ['wb', 'woodblock', 'block'],
  Drums.tambourine: ['tb', 'tambourine', 'tamb'],
  Drums.clap: ['cl', 'clap'],
  Drums.rightHand: ['rh', 'right', 'right hand', 'r'],
  Drums.leftHand: ['lh', 'left', 'left hand', 'l'],
};

final Map<String, String> _byAlias = {
  for (final e in instrumentAliases.entries) ...{e.key.toLowerCase(): e.key, for (final a in e.value) a: e.key},
};

/// The instrument id for [name], or null.
String? instrumentFor(String name) => _byAlias[name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ')];

/// All accepted instrument names, longest first (for greedy multi-word matching).
final List<String> instrumentNames = _byAlias.keys.toList()..sort((a, b) => b.length.compareTo(a.length));

/// The short name used in error messages and docs.
String shortName(String instrument) => instrumentAliases[instrument]?.first ?? instrument;

bool isCymbal(String instrument) => const {
  Drums.hihat,
  Drums.ride,
  Drums.rideBell,
  Drums.crash,
  Drums.crash2,
  Drums.splash,
  Drums.china,
  Drums.stack,
}.contains(instrument);

/// Closest of [options] to [word], for "did you mean" hints.
String? suggest(String word, Iterable<String> options) {
  String? best;
  var bestDistance = 1 << 30;
  for (final o in options) {
    final d = _distance(word.toLowerCase(), o.toLowerCase());
    if (d < bestDistance) {
      bestDistance = d;
      best = o;
    }
  }
  return bestDistance <= (word.length <= 4 ? 1 : 2) ? best : null;
}

int _distance(String a, String b) {
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost].reduce((x, y) => x < y ? x : y);
    }
    prev = cur;
  }
  return prev[b.length];
}
