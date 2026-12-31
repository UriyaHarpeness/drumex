import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../engine/practice.dart';
import '../model/score.dart';
import 'controller.dart';

/// Plays clicks ahead of time on an audio clock, for sample-accurate timing.
///
/// [PracticePlayer] calls [start] when playback (re)starts, then schedules every sound well before
/// it is due, at a time on the same session clock. Times need not be in order.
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

  /// Compares the audio clock with the session clock, which is at [now]. Returns true when they were
  /// matched anew (soon after the start, or when the output stalled), so what is pending must be
  /// scheduled again.
  bool sync(Duration now);

  /// Cancels the sounds scheduled for [at] or later; earlier ones play on.
  void cancelFrom(Duration at);

  /// Silences everything, scheduled or playing.
  void stop();
}

/// Plays a [Score] for practice: moves the [controller]'s cursor and plays metronome clicks
/// through a [ClickScheduler] (or reports them through [onClick]).
///
/// Sounds are scheduled [lookahead] ahead by a timer rather than by frames, so neither slow frames
/// nor a hidden window disturb them. Sounds missed by an even longer stall are skipped.
///
/// Sound and picture share one clock: clicks are shifted by the audio latency, and the cursor
/// shows where the music will be when the frame reaches the screen (measured from frame timings).
/// [syncOffset] corrects any remaining difference by ear; positive values make the clicks later.
class PracticePlayer extends ChangeNotifier {
  final NotationController controller;

  /// Called at the moment each click should sound, when no [clickScheduler] is set.
  void Function(PracticeClick click)? onClick;

  /// Called at the moment each note should sound, when no [clickScheduler] is set.
  void Function(PracticeNote note)? onNote;

  ClickScheduler? clickScheduler;

  Duration _syncOffset;

  /// Fixed display latency; null measures it from frame timings.
  Duration? displayLatency;

  /// How far ahead sounds are scheduled: the longest stall that isn't heard.
  final Duration lookahead;

  static const _scheduleEvery = Duration(milliseconds: 50);

  /// Seconds before the first sound is issued, for [clickScheduler] to match its clock.
  static const _leadIn = 0.12;

  /// Sounds later than this many seconds are skipped, rather than played out of place.
  static const _maxLate = 0.03;

  /// How long tempo and bars must stay put before they are played, so dragging a slider changes
  /// the music once.
  static const _settleTime = Duration(milliseconds: 150);

  late final Ticker _ticker;

  /// The session clock between frames; null until the first frame starts it.
  Stopwatch? _clock;

  /// Session time when [_clock] started.
  double _clockStart = 0;
  Timer? _scheduling;
  Timer? _settling;
  Score? _score;
  PracticeSettings _settings;
  PracticePlan? _plan;
  PracticeState? _state;

  /// Session time at which the start of [_plan] is heard and seen.
  double _origin = 0;

  /// Plan time up to which sounds are scheduled.
  double _scheduledUntil = 0;
  final List<Timer> _timers = [];
  double _measuredDisplay = 2 / 60;

  PracticePlayer({
    required TickerProvider vsync,
    required this.controller,
    this._settings = const PracticeSettings(),
    this.onClick,
    this.onNote,
    this.clickScheduler,
    this._syncOffset = Duration.zero,
    this.displayLatency,
    this.lookahead = const Duration(seconds: 1),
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

  /// Manual correction between clicks and cursor; positive makes clicks later.
  Duration get syncOffset => _syncOffset;

  set syncOffset(Duration value) {
    if (value == _syncOffset) return;
    _syncOffset = value;
    refreshSounds();
  }

  /// Settings can change while playing, and the music goes on: with another click or notes at once,
  /// and with another tempo or bars when those have settled.
  set settings(PracticeSettings value) {
    if (value == _settings) return;
    _settings = value;
    if (isPlaying) _followSettings();
    notifyListeners();
  }

  void _followSettings() {
    final plan = _plan!;
    final heard = plan.settings.withSoundsOf(_settings);
    if (heard != plan.settings) {
      _plan = plan.withSoundsOf(_settings);
      refreshSounds();
    }
    _settling?.cancel();
    // The count-in only matters to the next start.
    final settled = heard.copyWith(countInBars: _settings.countInBars) == _settings;
    _settling = settled ? null : Timer(_settleTime, _changePlan);
  }

  /// Schedules the coming sounds again, after a change to how [clickScheduler] plays them.
  void refreshSounds() {
    if (_clock == null) return;
    final now = _now;
    _cancelFrom(now);
    _scheduledUntil = now - _shift;
    _schedule(now);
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

  double get _offset => _syncOffset.inMicroseconds / 1e6;

  void _restart(double? position, {required bool countIn}) {
    _halt();
    final score = _score;
    if (score == null) return;
    final s = countIn ? _settings : _settings.copyWith(countInBars: 0);
    _plan = PracticePlan(score, s, startPosition: position, timeline: controller.timeline);
    // The first click is issued ahead by the audio latency.
    _origin = math.max(0.05, _audioLatency - _offset + (clickScheduler == null ? 0 : _leadIn));
    _scheduledUntil = 0;
    _state = _plan!.stateAt(0);
    controller.position = _state!.position;
    _ticker.start();
  }

  /// Plays on with the current [settings], from the music that is due now and without a gap.
  void _changePlan() {
    final old = _plan!;
    final now = _now;
    final due = old.stateAt(math.max(0, now - _shift));
    if (_clock == null || due.phase == PracticePhase.countIn) {
      _restart(old.firstPosition, countIn: old.settings.countInBars > 0);
    } else {
      final plan = _plan = PracticePlan(
        _score!,
        _settings.copyWith(countInBars: 0),
        startPosition: due.position,
        timeline: old.timeline,
      );
      _cancelFrom(now);
      _origin = now + _audioLatency - _offset;
      _scheduledUntil = 0;
      _state = plan.stateAt(0);
      _schedule(now);
    }
    notifyListeners();
  }

  void _halt() {
    _endSession();
    _cancelTimers();
    clickScheduler?.stop();
  }

  /// Stops the clock, leaving the last sounds to ring.
  void _endSession() {
    if (_ticker.isActive) _ticker.stop();
    _scheduling?.cancel();
    _settling?.cancel();
    _clock = null;
  }

  void _cancelTimers() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  void _cancelFrom(double now) {
    _cancelTimers();
    clickScheduler?.cancelFrom(_duration(now));
  }

  static Duration _duration(double seconds) => Duration(microseconds: (seconds * 1e6).round());

  /// The session clock, in seconds.
  double get _now => _clockStart + (_clock?.elapsedMicroseconds ?? 0) / 1e6;

  /// From plan time to the session time a sound must be issued at to be heard on time.
  double get _shift => _origin - _audioLatency + _offset;

  /// The cursor follows the ticker's frame time (regular vsync timestamps); the session and audio
  /// clocks start with it on the first frame.
  void _onTick(Duration elapsed) {
    final plan = _plan;
    if (plan == null) return;
    final now = elapsed.inMicroseconds / 1e6;
    if (_clock == null) {
      _clockStart = now;
      _clock = clock.stopwatch()..start();
      clickScheduler?.start(elapsed);
      _schedule(now);
      _scheduling = Timer.periodic(_scheduleEvery, (_) => _keepScheduling());
    }
    final previous = _state;
    // What the music will be doing when this frame is on screen.
    final state = plan.stateAt(math.max(0, now + _display - _origin));
    _state = state;
    controller.position = state.position;
    if (state.phase == PracticePhase.finished) {
      _endSession();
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

  void _keepScheduling() {
    if (clickScheduler?.sync(_duration(_now)) ?? false) {
      refreshSounds();
    } else {
      _schedule(_now);
    }
  }

  /// Schedules the sounds due within [lookahead] of [now] that aren't scheduled yet.
  void _schedule(double now) {
    final plan = _plan!;
    final scheduler = clickScheduler;
    final shift = _shift;
    final from = math.max(_scheduledUntil, now - _maxLate - shift);
    final until = now + lookahead.inMicroseconds / 1e6 - shift;
    if (until <= from) return;
    _scheduledUntil = until;
    if (scheduler != null) {
      for (final click in plan.clicksBetween(from, until)) {
        scheduler.schedule(click, _duration(click.time + shift));
      }
      for (final note in plan.notesBetween(from, until)) {
        scheduler.scheduleNote(note, _duration(note.time + shift));
      }
      return;
    }
    _timers.removeWhere((t) => !t.isActive);
    void later(double time, VoidCallback play) => _timers.add(Timer(_duration(math.max(0, time + shift - now)), play));
    if (onClick case final play?) {
      for (final click in plan.clicksBetween(from, until)) {
        later(click.time, () => play(click));
      }
    }
    if (onNote case final play?) {
      for (final note in plan.notesBetween(from, until)) {
        later(note.time, () => play(note));
      }
    }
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
