import 'package:drum_notation/drum_notation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Bars of 4/4 at 120 bpm: a quarter note every half second.
Score _bars(int n) => Score(
  tempo: Tempo(120),
  measures: [
    for (var i = 0; i < n; i++) Measure(up: [for (var b = 0; b < 4; b++) NoteEvent.single(Drums.snare, Dur.quarter)]),
  ],
);

/// Keeps what is scheduled, in milliseconds of the session clock.
class _Recorder implements ClickScheduler {
  final List<int> clicks = [];
  final List<int> notes = [];
  int starts = 0;
  int stops = 0;
  bool drifted = false;

  @override
  Duration get latency => const Duration(milliseconds: 40);

  @override
  void start(Duration now) => starts++;

  @override
  void schedule(PracticeClick click, Duration at) => clicks.add(at.inMilliseconds);

  @override
  void scheduleNote(PracticeNote note, Duration at) => notes.add(at.inMilliseconds);

  @override
  bool sync(Duration now) {
    final result = drifted;
    drifted = false;
    return result;
  }

  @override
  void cancelFrom(Duration at) {
    for (final list in [clicks, notes]) {
      list.removeWhere((t) => t >= at.inMilliseconds);
    }
  }

  @override
  void stop() => stops++;
}

/// The times between neighbors.
List<int> _gaps(List<int> times) => [for (var i = 1; i < times.length; i++) times[i] - times[i - 1]];

void main() {
  late _Recorder sounds;
  late NotationController controller;
  late PracticePlayer player;

  Future<void> play(
    WidgetTester tester, {
    PracticeSettings settings = const PracticeSettings(click: true, playNotes: true, loop: true),
  }) async {
    sounds = _Recorder();
    final score = _bars(2);
    controller = NotationController()..attach(score);
    player = PracticePlayer(
      vsync: tester,
      controller: controller,
      settings: settings,
      clickScheduler: sounds,
      displayLatency: Duration.zero,
    )..score = score;
    player.play();
    sounds.stops = 0;
    await tester.pump();
  }

  /// Lets [ms] pass with frames.
  Future<void> run(WidgetTester tester, int ms) async {
    for (var t = 0; t < ms; t += 20) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  testWidgets('sounds keep coming when no frames are drawn', (tester) async {
    await play(tester);
    await tester.binding.delayed(const Duration(seconds: 5));
    expect(sounds.notes.length, greaterThanOrEqualTo(11));
    expect(_gaps(sounds.notes), everyElement(500));
    expect(sounds.clicks, sounds.notes);
    player.dispose();
  });

  testWidgets('the first sound leaves the scheduler time to match its clock', (tester) async {
    await play(tester);
    expect(sounds.notes.first, greaterThanOrEqualTo(120));
    player.dispose();
  });

  testWidgets('sounds missed by a long stall are skipped, not played at once', (tester) async {
    await play(tester);
    final before = sounds.notes.length;
    // The scheduler was not run for three seconds.
    (tester.binding as AutomatedTestWidgetsFlutterBinding).elapseBlocking(const Duration(seconds: 3));
    await tester.pump();
    await run(tester, 100);
    final late = sounds.notes.skip(before).toList();
    expect(late, isNotEmpty);
    expect(late.first, greaterThanOrEqualTo(2970));
    expect(_gaps(late), everyElement(500));
    player.dispose();
  });

  testWidgets('changing the click or notes plays on, without a restart', (tester) async {
    await play(tester);
    await run(tester, 1200);
    final position = controller.position!;
    final run1 = player.plan!.run;
    player.settings = player.settings.copyWith(clickSubdivision: 2);
    await run(tester, 1000);
    expect((sounds.starts, sounds.stops), (1, 0));
    expect(player.plan!.run, same(run1));
    expect(controller.position, closeTo(position + 0.5, 0.001));
    expect(_gaps(sounds.notes), everyElement(500));
    expect(_gaps(sounds.clicks.where((t) => t > 1300).toList()), everyElement(250));

    player.settings = player.settings.copyWith(playNotes: false);
    expect(sounds.notes.last, lessThan(2220));
    player.dispose();
  });

  testWidgets('dragging the tempo changes the music once, without a gap', (tester) async {
    await play(tester);
    await run(tester, 1000);
    final before = player.plan!.run;
    for (var i = 1; i <= 10; i++) {
      player.settings = player.settings.copyWith(tempoScale: 1 - i * 0.05);
      expect(player.settings.tempoScale, closeTo(1 - i * 0.05, 1e-9));
      await run(tester, 40);
      expect(player.plan!.run, same(before));
    }
    await run(tester, 2000);
    expect(player.plan!.settings.tempoScale, closeTo(0.5, 1e-9));
    expect((sounds.starts, sounds.stops), (1, 0));
    // Quarters of 500 ms, then one that is partly slower, then 1000 ms.
    final gaps = _gaps(sounds.notes);
    expect(gaps.where((g) => g < 499), isEmpty);
    expect(gaps.where((g) => g > 501 && g < 999).length, lessThanOrEqualTo(1));
    expect(gaps.last, closeTo(1000, 1));
    expect(sounds.clicks, sounds.notes);
    player.dispose();
  });

  testWidgets('a tempo set back before it settled changes nothing', (tester) async {
    await play(tester);
    final before = player.plan!.run;
    player.settings = player.settings.copyWith(tempoScale: 0.5);
    player.settings = player.settings.copyWith(tempoScale: 1);
    await run(tester, 500);
    expect(player.plan!.run, same(before));
    player.dispose();
  });

  testWidgets('a tempo change during the count-in counts in again', (tester) async {
    await play(tester, settings: const PracticeSettings(click: true, countInBars: 1));
    await run(tester, 600);
    player.settings = player.settings.copyWith(tempoScale: 0.5);
    await run(tester, 300);
    expect(player.state!.phase, PracticePhase.countIn);
    expect(player.plan!.countInSeconds, closeTo(4, 1e-9));
    player.dispose();
  });

  testWidgets('sounds are scheduled again after the audio clock moved', (tester) async {
    await play(tester);
    await run(tester, 600);
    sounds.notes.clear();
    sounds.drifted = true;
    await run(tester, 100);
    expect(sounds.notes, isNotEmpty);
    expect(_gaps(sounds.notes), everyElement(500));
    player.dispose();
  });

  testWidgets('nothing is scheduled after a pause', (tester) async {
    await play(tester);
    player.settings = player.settings.copyWith(tempoScale: 0.5);
    player.pause();
    final count = sounds.notes.length;
    await run(tester, 1000);
    expect((sounds.notes.length, sounds.stops, player.isPlaying), (count, 1, false));
    player.dispose();
  });
}
