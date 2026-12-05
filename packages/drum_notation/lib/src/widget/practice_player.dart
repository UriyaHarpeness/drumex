import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../engine/practice.dart';
import '../model/score.dart';
import 'controller.dart';

/// Plays clicks ahead of time on an audio clock, for sample-accurate timing.
///
/// [PracticePlayer] calls [start] when playback (re)starts, then [schedule]s every click a
/// little before it is due, at a time on the same session clock.
abstract class ClickScheduler {
  /// Delay from a scheduled time to the click being heard (audio buffers plus the output
  /// device). Clicks are scheduled this much earlier.
  Duration get latency;

  /// A playback session starts; [now] is the current session clock time.
  void start(Duration now);

  /// Plays [click] at [at] on the session clock.
  void schedule(PracticeClick click, Duration at);

  /// Plays [note] at [at] on the session clock (when [PracticeSettings.playNotes] is on).
  void scheduleNote(PracticeNote note, Duration at);

  /// Cancels clicks that were scheduled but haven't played yet.
  void stop();
}

/// Plays a [Score] for practice: moves the [controller]'s cursor and plays metronome clicks
/// through a [ClickScheduler] (or reports them through [onClick]).
///
/// Sound and picture share one clock: clicks are scheduled ahead and shifted by the audio
/// latency, and the cursor shows where the music will be when the frame reaches the screen
/// (measured from frame timings). [syncOffset] corrects any remaining difference by ear;
/// positive values make the clicks later.
class PracticePlayer extends ChangeNotifier {
  final NotationController controller;

  /// Called at the moment each click should sound, when no [clickScheduler] is set.
  void Function(PracticeClick click)? onClick;

  /// Called at the moment each note should sound, when no [clickScheduler] is set.
  void Function(PracticeNote note)? onNote;

  ClickScheduler? clickScheduler;

  /// Manual correction between clicks and cursor; positive makes clicks later.
  Duration syncOffset;

  /// Fixed display latency; null measures it from frame timings.
  Duration? displayLatency;

  /// How far ahead clicks are scheduled. Must exceed the audio latency.
  final Duration lookahead;

  late final Ticker _ticker;
  bool _anchored = false;
  Score? _score;
  PracticeSettings _settings;
  PracticePlan? _plan;
  PracticeState? _state;
  double _startDelay = 0;
  double _scheduledUntil = 0;
  double _lastScheduled = 0;
  final List<Timer> _timers = [];
  double _measuredDisplay = 2 / 60;

  PracticePlayer({
    required TickerProvider vsync,
    required this.controller,
    this._settings = const PracticeSettings(),
    this.onClick,
    this.onNote,
    this.clickScheduler,
    this.syncOffset = Duration.zero,
    this.displayLatency,
    this.lookahead = const Duration(milliseconds: 200),
  }) {
    _ticker = vsync.createTicker(_onTick);
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  bool get isPlaying => _ticker.isActive;

  /// The latest playback state, or null when stopped.
  PracticeState? get state => _state;

  PracticePlan? get plan => _plan;

  PracticeSettings get settings => _settings;

  /// The display latency in use (measured unless [displayLatency] is set).
  Duration get effectiveDisplayLatency => displayLatency ?? Duration(microseconds: (_measuredDisplay * 1e6).round());

  /// Changing settings while playing continues from the current position (without a count-in).
  set settings(PracticeSettings value) {
    if (value == _settings) return;
    _settings = value;
    if (isPlaying) _restart(controller.position, countIn: false);
    notifyListeners();
  }

  Score? get score => _score;

  set score(Score? value) {
    if (identical(value, _score)) return;
    stop();
    _score = value;
  }

  /// Starts (or resumes) from the cursor position, with the count-in.
  void play() {
    if (_score == null || isPlaying) return;
    final pos = controller.position;
    final atEnd = pos != null && pos >= controller.timeline!.length - 1e-6;
    _restart(atEnd ? null : pos, countIn: true);
    notifyListeners();
  }

  void pause() {
    if (!isPlaying) return;
    _halt();
    _state = null;
    notifyListeners();
  }

  void stop() {
    _halt();
    _state = null;
    controller.hide();
    notifyListeners();
  }

  void toggle() => isPlaying ? pause() : play();

  /// Moves the cursor to [position]; when playing, continues from there immediately.
  void seek(double position) {
    if (isPlaying) {
      _restart(position, countIn: false);
    } else {
      controller.position = position;
    }
  }

  double get _audioLatency => (clickScheduler?.latency ?? Duration.zero).inMicroseconds / 1e6;

  double get _display => effectiveDisplayLatency.inMicroseconds / 1e6;

  double get _offset => syncOffset.inMicroseconds / 1e6;

  void _restart(double? position, {required bool countIn}) {
    _halt();
    final score = _score;
    if (score == null) return;
    final s = countIn ? _settings : _settings.copyWith(countInBars: 0);
    _plan = PracticePlan(score, s, startPosition: position, timeline: controller.timeline);
    // Room for the first click to be issued ahead by the audio latency.
    _startDelay = math.max(0.05, _audioLatency - _offset + 0.03);
    _scheduledUntil = 0;
    _lastScheduled = 0;
    _state = _plan!.stateAt(0);
    controller.position = _state!.position;
    _anchored = false;
    _ticker.start();
  }

  void _halt() {
    if (_ticker.isActive) _ticker.stop();
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    clickScheduler?.stop();
  }

  /// The session clock is the ticker's frame time (regular vsync timestamps); the audio
  /// clock is anchored to it on the first frame.
  void _onTick(Duration elapsed) {
    final plan = _plan;
    if (plan == null) return;
    if (!_anchored) {
      _anchored = true;
      clickScheduler?.start(elapsed);
    }
    final now = elapsed.inMicroseconds / 1e6;
    final previous = _state;
    // What the music will be doing when this frame is on screen.
    final state = plan.stateAt(math.max(0, now + _display - _startDelay));
    _state = state;
    _scheduleClicks(plan, now);
    controller.position = state.position;
    if (state.phase == PracticePhase.finished) {
      _ticker.stop();
      notifyListeners();
      return;
    }
    if (previous == null ||
        previous.phase != state.phase ||
        previous.loop != state.loop ||
        previous.countInBeat != state.countInBeat) {
      notifyListeners();
    }
  }

  void _scheduleClicks(PracticePlan plan, double now) {
    final scheduler = clickScheduler;
    final callback = onClick;
    final noteCallback = onNote;
    if (scheduler == null && callback == null && noteCallback == null) return;
    // A click at plan time t must be issued at session time t + shift to be heard on time.
    final shift = _startDelay - _audioLatency + _offset;
    final until = now + lookahead.inMicroseconds / 1e6 - shift;
    if (until <= _scheduledUntil) return;
    _timers.removeWhere((t) => !t.isActive);
    void later(double at, VoidCallback play) {
      final delay = Duration(microseconds: ((at - now) * 1e6).round());
      if (delay <= Duration.zero) {
        play();
      } else {
        _timers.add(Timer(delay, play));
      }
    }

    for (final click in plan.clicksBetween(_scheduledUntil, until)) {
      final at = math.max(click.time + shift, _lastScheduled);
      _lastScheduled = at;
      if (scheduler != null) {
        scheduler.schedule(click, Duration(microseconds: (at * 1e6).round()));
      } else if (callback != null) {
        later(at, () => callback(click));
      }
    }
    for (final note in plan.notesBetween(_scheduledUntil, until)) {
      final at = math.max(note.time + shift, now);
      if (scheduler != null) {
        scheduler.scheduleNote(note, Duration(microseconds: (at * 1e6).round()));
      } else if (noteCallback != null) {
        later(at, () => noteCallback(note));
      }
    }
    _scheduledUntil = until;
  }

  void _onTimings(List<FrameTiming> timings) {
    if (timings.isEmpty) return;
    // From the frame callback to the picture on screen: build and raster, then about one
    // refresh until the next vsync presents it.
    var total = 0.0;
    for (final t in timings) {
      total += t.totalSpan.inMicroseconds / 1e6;
    }
    final estimate = (total / timings.length + 1 / _refreshRate()).clamp(0.008, 0.15);
    _measuredDisplay = _measuredDisplay * 0.7 + estimate * 0.3;
  }

  static double _refreshRate() {
    final views = SchedulerBinding.instance.platformDispatcher.views;
    final rate = views.isEmpty ? 60.0 : views.first.display.refreshRate;
    return rate > 1 ? rate : 60;
  }

  @override
  void dispose() {
    _halt();
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    _ticker.dispose();
    super.dispose();
  }
}
