// Builds the drum and metronome sounds in assets/sounds from public domain (CC0) recordings.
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
const _output = 'assets/sounds';

/// The touches of `Touch` in lib/audio/drum_sounds.dart, softest first.
const _touches = ['soft', 'normal', 'hard'];

class _Recipe {
  /// The app's name for the sound: a `DrumSound`, or for a click its `ClickTone` and `ClickPitch`.
  final String name;

  /// The microphones to mix, as (URL with `{}` for the stroke, gain).
  final List<(String, double)> mics;

  /// The strokes to use: two takes for each touch, or a single one for a click.
  final List<List<String>> strokes;

  final double seconds;

  /// Peak level of the hard strokes, which sets how the instruments balance. Hi-hats and rides are nearly all attack,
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

  bool get isClick => strokes.length == 1;

  /// The files to write, one for each of the strokes in order.
  List<String> get files => isClick
      ? ['$_output/clicks/$name.flac']
      : [
          for (final touch in _touches)
            for (var take = 0; take < 2; take++) '$_output/drums/${name}_${touch}_$take.flac',
        ];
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
    ('snareBuzz', 'buzz', [3, 7, 11]),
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
    ('tomLow', 'ltom', 1.05, 1.3),
  ])
    _Recipe(
      name,
      [('$_virtuosity/oh/$drum/oh_${drum}_center_{}.flac', 1)],
      _layers([4, 10, 15]),
      seconds: seconds,
      peak: name == 'tomLow' ? 0.95 : 0.75,
      pitch: pitch,
    ),
  for (final (name, inches, layers, pitch) in const [
    ('tomFloor', 18, [2, 5, 8], 1.1),
    ('tomFloor2', 22, [2, 4, 7], 1.15),
  ])
    _Recipe(
      name,
      [
        ('$_bigRusty/tom_$inches/center/cl/t${inches}_{}.flac', 1),
        ('$_bigRusty/tom_$inches/center/oh/t${inches}_{}.flac', 1),
      ],
      _takes(layers),
      seconds: 1.3,
      peak: 0.85,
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
  for (final (pitch, ratio) in const [('accent', 1.15), ('beat', 1.0), ('subdivision', 0.87)]) ...[
    _Recipe(
      'cowbell_$pitch',
      const [('$_virtuosity/perc/close/cowbell/Cowbell1_Normal_{}_Close.wav', 1)],
      const [
        ['v3_rr1'],
      ],
      seconds: 0.3,
      peak: 0.5,
      pitch: ratio,
    ),
    _Recipe(
      'wood_$pitch',
      const [('$_virtuosity/perc/oh/woodblock/woodblock_hi_{}.wav', 1)],
      const [
        ['vl6_rr1'],
      ],
      seconds: 0.2,
      peak: 0.95,
      pitch: ratio,
    ),
    // Claves: two hardwood sticks struck together. Drumsticks are a little lower and drier.
    _Recipe(
      'stick_$pitch',
      const [('$_virtuosity/perc/close/claves/Claves1_Hit_{}_Close.wav', 1)],
      const [
        ['v3_rr1'],
      ],
      seconds: 0.12,
      peak: 0.95,
      pitch: 0.85 * ratio,
    ),
  ],
];

Future<void> main() async {
  for (final folder in ['drums', 'clicks']) {
    Directory('$_output/$folder').createSync(recursive: true);
  }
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

  final outputs = <Float64List>[];
  for (var i = 0; i < strokes.length; i++) {
    final mix = Float64List(mics.map((m) => m.$1[i].first.length).reduce(math.max));
    for (final (m, (files, gain)) in mics.indexed) {
      final x = files[i][channels[m]];
      for (var j = 0; j < x.length; j++) {
        mix[j] += x[j] * gain;
      }
    }
    outputs.add(_trim(mix, recipe.seconds));
  }

  // Every stroke gets the loudness of the hard ones at [_Recipe.peak]. Levelling by the peak would
  // make soft strokes the louder ones, as they have less of a spike at the start.
  final hard = outputs.sublist(recipe.isClick ? 0 : outputs.length - 2);
  final target = recipe.peak * hard.map((x) => _loudness(x) / _peak(x)).reduce(math.min);
  for (final (i, file) in recipe.files.indexed) {
    final x = outputs[i];
    final gain = math.min(target / _loudness(x), 0.99 / _peak(x));
    for (var j = 0; j < x.length; j++) {
      x[j] *= gain;
    }
    await _save(x, file);
    stdout.writeln(
      '$file ${strokes[i].padRight(9)} ${(x.length / _rate).toStringAsFixed(2)} s, '
      'peak ${_db(_peak(x))} dB, loudness ${_db(_loudness(x))} dB, ${File(file).lengthSync() ~/ 1024} KB',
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

/// The average level of the first 150 ms, about what the ear takes in as one stroke.
double _loudness(Float64List x) {
  final start = Float64List.sublistView(x, 0, math.min(x.length, _rate * 150 ~/ 1000));
  return math.sqrt(_energy(start) / start.length);
}

double _peak(Float64List x) => x.fold(1e-9, (max, v) => math.max(max, v.abs()));

String _db(double level) => (20 * math.log(level) / math.ln10).toStringAsFixed(1);
