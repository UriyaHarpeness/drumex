// Builds the drum sounds in assets/sounds/drums from public domain (CC0) recordings.
//
//   dart run tool/build_drum_samples.dart
//
// Needs ffmpeg and curl. Downloads are kept in build/drum_sources. For each sound it mixes the
// microphones, starts the file right at the stroke so playback stays in time, shortens the ring,
// and evens out the level: the app sets the volume of each note from its velocity.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const _virtuosity = 'https://raw.githubusercontent.com/sfzinstruments/virtuosity_drums/master/Samples';
const _bigRusty = 'https://raw.githubusercontent.com/sfzinstruments/karoryfer.big-rusty-drums/main/Samples';

const _rate = 44100;
const _sources = 'build/drum_sources';
const _output = 'assets/sounds/drums';

/// The touches of `Touch` in lib/audio/drum_sounds.dart, softest first.
const _touches = ['soft', 'normal', 'hard'];

class _Recipe {
  /// The app's name for the sound (`DrumSound`).
  final String name;

  /// The microphones to mix, as (URL with `{}` for the stroke, gain).
  final List<(String, double)> mics;

  /// The strokes to use: two takes for each touch.
  final List<List<String>> strokes;

  final double seconds;

  /// Peak level, which sets how the instruments balance. Hi-hats and rides are nearly all attack,
  /// so at the same peak they are far quieter than drums and crashes.
  final double peak;

  /// Speed to play at: above 1 is higher and shorter.
  final double pitch;

  /// An ffmpeg filter for the tone, if any.
  final String? tone;

  const _Recipe(
    this.name,
    this.mics,
    this.strokes, {
    required this.seconds,
    required this.peak,
    this.pitch = 1,
    this.tone,
  });
}

/// Two takes of each of the velocity layers [layers].
List<List<String>> _takes(List<int> layers, {String prefix = 'vl'}) => [
  for (final v in layers) ['$prefix${v}_rr1', '$prefix${v}_rr2'],
];

/// Drums recorded once at many velocities: neighbouring layers serve as the takes.
List<List<String>> _layers(List<int> layers) => [
  for (final v in layers) ['vl$v', 'vl${v + 1}'],
];

final _recipes = [
  // A damped 24" drum: a short thump. Undamped ones ring at a pitch, like a tom.
  _Recipe(
    'kick',
    const [('$_bigRusty/kick_24/kick/kick/k_{}.flac', 1), ('$_bigRusty/kick_24/kick/oh/k_{}.flac', 0.7)],
    _takes([3, 8, 13]),
    seconds: 0.45,
    peak: 0.9,
    // Tuned up from 30-50 Hz, with more of the beater, so small speakers can play it.
    pitch: 1.2,
    tone: 'equalizer=frequency=75:width_type=o:width=1.2:gain=5,treble=gain=8:frequency=2500',
  ),
  for (final (name, stroke, layers) in const [
    ('snare', 'center', [6, 20, 33]),
    ('rimshot', 'rimshot', [3, 7, 11]),
    ('crossStick', 'crossstick', [4, 9, 15]),
  ])
    _Recipe(
      name,
      [
        ('$_virtuosity/snaremic/snare/snaremic_snare_${stroke}_{}.flac', 1),
        ('$_virtuosity/oh/snare/oh_snare_${stroke}_{}.flac', 1),
      ],
      _layers(layers),
      seconds: name == 'crossStick' ? 0.35 : 0.6,
      peak: 0.75,
    ),
  for (final (name, stroke, layers, seconds, peak) in const [
    ('hatClosed', 'closed', [1, 3, 4], 0.35, 0.95),
    ('hatHalf', 'half', [1, 3, 4], 0.9, 0.3),
    ('hatOpen', 'open', [1, 3, 4], 2.2, 0.8),
    ('hatFoot', 'pedal', [1, 2, 3], 0.35, 0.4),
  ])
    _Recipe(name, [('$_virtuosity/oh/hh/oh_hh_${stroke}_{}.flac', 1)], _takes(layers), seconds: seconds, peak: peak),
  const _Recipe(
    'hatSplash',
    [('$_virtuosity/oh/hh/oh_hh_splash_{}.flac', 1)],
    [
      ['rr1', 'rr2'],
      ['rr3', 'rr4'],
      ['rr2', 'rr3'],
    ],
    seconds: 1.4,
    peak: 0.3,
  ),
  for (final (name, stroke, seconds) in const [('ride', 'ride', 3.0), ('rideBell', 'bell', 2.6)])
    _Recipe(
      name,
      [('$_virtuosity/oh/ride/oh_ride_${stroke}_{}.flac', 1)],
      _takes([1, 2, 3]),
      seconds: seconds,
      peak: 0.95,
    ),
  for (final (name, pitch, seconds) in const [('crash', 1.0, 3.2), ('splash', 1.6, 1.1)])
    _Recipe(
      name,
      const [('$_virtuosity/oh/crash/oh_crash_crash_{}.flac', 1)],
      _takes([1, 2, 3]),
      seconds: seconds,
      peak: 0.45,
      pitch: pitch,
    ),
  _Recipe('china', const [('$_bigRusty/china_18/cn/oh/cn_{}.flac', 1)], _takes([1, 3, 5]), seconds: 2, peak: 0.45),
  for (final (name, drum, pitch, seconds) in const [
    ('tomHigh', 'htom', 1.12, 0.9),
    ('tomMid', 'htom', 0.94, 1.0),
    ('tomLow', 'ltom', 1.2, 1.2),
    ('tomFloor', 'ltom', 1.0, 1.5),
  ])
    _Recipe(
      name,
      [('$_virtuosity/oh/$drum/oh_${drum}_center_{}.flac', 1)],
      _layers([4, 10, 15]),
      seconds: seconds,
      peak: 0.75,
      pitch: pitch,
    ),
  _Recipe(
    'cowbell',
    const [('$_virtuosity/perc/oh/cowbell/Cowbell1_Normal_{}_Overhead.wav', 1)],
    _takes([1, 2, 3], prefix: 'v'),
    seconds: 0.6,
    peak: 0.55,
  ),
  _Recipe(
    'woodblock',
    const [('$_virtuosity/perc/oh/woodblock/woodblock_hi_{}.wav', 1)],
    _takes([2, 4, 6]),
    seconds: 0.3,
    peak: 0.7,
  ),
];

Future<void> main() async {
  Directory(_output).createSync(recursive: true);
  for (final recipe in _recipes) {
    await _build(recipe);
  }
}

Future<void> _build(_Recipe recipe) async {
  final strokes = [for (final takes in recipe.strokes) ...takes];
  // One channel of each stereo microphone pair: summing the two would blur the stroke. The louder
  // is the one nearer the drum; every stroke uses the same one, so the drum doesn't move.
  final mics = <(List<List<Float64List>>, double)>[];
  for (final (url, gain) in recipe.mics) {
    mics.add((await Future.wait([for (final s in strokes) _load(url.replaceFirst('{}', s), recipe)]), gain));
  }
  final channels = [
    for (final (files, _) in mics)
      Iterable<int>.generate(files.first.length).reduce((a, b) {
        double energy(int channel) => files.fold(0, (sum, f) => sum + _energy(f[channel]));
        return energy(a) >= energy(b) ? a : b;
      }),
  ];

  for (var i = 0; i < strokes.length; i++) {
    final mix = Float64List(mics.map((m) => m.$1[i].first.length).reduce(math.max));
    for (final (m, (files, gain)) in mics.indexed) {
      final x = files[i][channels[m]];
      for (var j = 0; j < x.length; j++) {
        mix[j] += x[j] * gain;
      }
    }
    final out = _trim(mix, recipe.seconds);
    final peak = _peak(out);
    for (var j = 0; j < out.length; j++) {
      out[j] *= recipe.peak / peak;
    }
    final file = '$_output/${recipe.name}_${_touches[i ~/ 2]}_${i % 2}.flac';
    await _save(out, file);
    stdout.writeln(
      '$file ${strokes[i].padRight(9)} ${(out.length / _rate).toStringAsFixed(2)} s, '
      'recorded peak ${_db(peak)} dB, ${File(file).lengthSync() ~/ 1024} KB',
    );
  }
}

/// [x] from just before its stroke, fading out over the second half of [seconds].
Float64List _trim(Float64List x, double seconds) {
  final threshold = 0.05 * _peak(x);
  final lead = _rate ~/ 1000;
  final start = math.max(0, x.indexWhere((v) => v.abs() > threshold) - lead);
  final n = math.min(x.length - start, (seconds * _rate).round());
  final out = Float64List.fromList(x.sublist(start, start + n));
  for (var i = 0; i < lead; i++) {
    out[i] *= i / lead;
  }
  final half = n ~/ 2;
  for (var i = half; i < n; i++) {
    out[i] *= 0.5 + 0.5 * math.cos(math.pi * (i - half) / (n - half));
  }
  return out;
}

/// The channels of the recording at [url], at [_rate] with the pitch and tone of [recipe].
Future<List<Float64List>> _load(String url, _Recipe recipe) async {
  final file = File('$_sources/${Uri.parse(url).pathSegments.join('_')}');
  if (!file.existsSync()) {
    file.parent.createSync(recursive: true);
    await _run('curl', ['-sfL', '--retry', '3', '-o', file.path, url]);
  }
  final info = await _run('ffprobe', [
    ...['-v', 'error', '-select_streams', 'a:0', '-of', 'csv=p=0'],
    ...['-show_entries', 'stream=sample_rate,channels', file.path],
  ]);
  final [rate, count] = String.fromCharCodes(info).trim().split(',').map(int.parse).toList();
  final bytes = await _run('ffmpeg', [
    ...['-v', 'error', '-i', file.path],
    ...[
      '-af',
      ['asetrate=${(rate * recipe.pitch).round()}', 'aresample=$_rate', ?recipe.tone].join(','),
    ],
    ...['-f', 'f64le', '-'],
  ]);
  final all = Float64List.sublistView(Uint8List.fromList(bytes));
  return [
    for (var c = 0; c < count; c++) Float64List.fromList([for (var i = c; i < all.length; i += count) all[i]]),
  ];
}

Future<void> _save(Float64List x, String path) async {
  final ffmpeg = await Process.start('ffmpeg', [
    ...['-v', 'error', '-y', '-f', 'f64le', '-ar', '$_rate', '-ac', '1', '-i', '-'],
    ...['-sample_fmt', 's16', '-compression_level', '12', '-map_metadata', '-1', path],
  ]);
  ffmpeg.stdin.add(Uint8List.sublistView(x));
  await ffmpeg.stdin.close();
  if (await ffmpeg.exitCode != 0) throw Exception('Could not write $path');
}

Future<List<int>> _run(String command, List<String> arguments) async {
  final result = await Process.run(command, arguments, stdoutEncoding: null);
  if (result.exitCode != 0) throw Exception('$command ${arguments.last}: ${result.stderr}');
  return result.stdout as List<int>;
}

double _energy(Float64List x) => x.fold(0, (sum, v) => sum + v * v);

double _peak(Float64List x) => x.fold(1e-9, (max, v) => math.max(max, v.abs()));

String _db(double level) => (20 * math.log(level) / math.ln10).toStringAsFixed(1);
