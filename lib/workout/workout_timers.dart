part of 'workout_session.dart';

enum TimerKind { rest, setTimer, countdown, stopwatch }

/// The one timer shown in the bottom bar of a workout.
class RunningTimer {
  RunningTimer({
    required this.kind,
    required this.total,
    this.exercise,
    this.set,
    this.switchSides = false,
    DateTime? startedAt,
  }) : startedAt = startedAt ?? DateTime.now();

  /// The short pause between the left and right side of a timed hold.
  final bool switchSides;

  final TimerKind kind;
  final DateTime startedAt;

  /// Length in seconds (0 for a stopwatch).
  int total;

  /// What a full progress line stands for, in seconds (owner, 29 Nov: with
  /// the line always meaning "left ÷ total", +15 s barely moved it and −15 s
  /// left it too full). It starts as the timer's length and only grows when
  /// +15 s gives more time than that, so +15 s visibly fills the line and
  /// −15 s visibly empties it.
  late int span = total;
  final LoggedExercise? exercise;
  final LoggedSet? set;

  /// Set timer → rest → next timed set: continue automatically.
  bool chainNext = false;

  /// Rest by heart rate: the rest was stretched waiting for the heart rate.
  bool waitingForHr = false;
  int waitedS = 0;
  final Duration _paused = Duration.zero;

  int get elapsed => (DateTime.now().difference(startedAt) - _paused).inSeconds;

  int get remaining {
    final left = DateTime.now().difference(startedAt) - _paused;
    final ms = total * 1000 - left.inMilliseconds;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  bool get countsDown => kind != TimerKind.stopwatch;

  /// Share of the countdown still left, to the millisecond (smooth line).
  double get fractionLeft {
    if (total <= 0) return 1;
    final left = total * 1000 - (DateTime.now().difference(startedAt) - _paused).inMilliseconds;
    return (left / (span * 1000)).clamp(0.0, 1.0);
  }

  /// ±15 s: the new length, and the line's scale grows only if needed.
  void adjust(int delta) {
    total = (total + delta).clamp(1, 3600);
    if (remaining > span) span = remaining;
  }

  String get label => switch (kind) {
    TimerKind.rest => switchSides ? 'Switch sides' : (waitingForHr ? 'Rest · ♥ to recover' : 'Rest'),
    TimerKind.setTimer =>
      '${set?.subExercise?.name ?? exercise?.exercise.name ?? 'Set'}'
          '${set?.side == null ? '' : (set!.side == Side.left ? ' · left' : ' · right')}',
    TimerKind.countdown => 'Timer',
    TimerKind.stopwatch => 'Stopwatch',
  };
}

/// A distance set in a strength workout measured with GPS.
class SetRun {
  SetRun({required this.exercise, required this.set, this.target}) : startedAt = DateTime.now();

  final LoggedExercise exercise;
  final LoggedSet set;

  /// Metres to run (null = until ■).
  final double? target;
  final DateTime startedAt;
  final _tracker = DistanceTracker();

  double get metres => _tracker.distanceM;
  Duration get elapsed => DateTime.now().difference(startedAt);

  void add(GeoFix fix) => _tracker.add(fix);
}
