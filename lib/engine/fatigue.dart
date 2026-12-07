import 'exercise.dart';
import 'pose.dart';
import 'rep_counter.dart';

/// How much of the full range a rep covered: 0 at the start angle, 1 at the
/// target angle or past it (going deeper than the target is still full
/// range). Works for both closing exercises (curls) and opening ones (presses).
double romFraction(ExerciseSpec spec, double deepestAngle) {
  final span = spec.startAngle - spec.targetAngle;
  if (span == 0) return 1;
  return ((spec.startAngle - deepestAngle) / span).clamp(0.0, 1.0);
}

/// Average range of motion of [reps] as a whole percentage, or null for none.
int? averageRomPercent(ExerciseSpec spec, Iterable<RepRecord> reps) {
  if (reps.isEmpty) return null;
  final sum = reps.fold<double>(0, (s, r) => s + romFraction(spec, r.deepestAngle));
  return (100 * sum / reps.length).round();
}

/// Watches a set for signs that the muscles are close to failure, and warns
/// once per set:
/// - reps slowing down: the last two full reps take 40% (and at least a
///   quarter second) longer than the first three;
/// - range shrinking: the last two reps cover 12 points less of the range
///   than the first three;
/// - reps cutting short: two of the last three reps were short.
/// Nothing is checked before five reps, so a slow first rep or a warm-up
/// wobble never triggers it.
class FatigueMonitor {
  FatigueMonitor(this.spec);

  final ExerciseSpec spec;
  final List<RepRecord> _reps = [];
  bool warned = false;

  static const minReps = 5;
  static const slowdown = 1.4;
  static const minSlowdown = Duration(milliseconds: 250);
  static const romDrop = 0.12;

  static const slowingMessage = 'Reps are slowing down. One or two more, then rest.';
  static const shrinkingMessage = 'Your range is getting shorter. Finish with one good rep.';

  /// Adds a finished rep. Returns a warning the first time fatigue shows.
  String? add(RepRecord rep) {
    _reps.add(rep);
    if (warned) return null;
    final message = _check();
    if (message != null) warned = true;
    return message;
  }

  String? _check() {
    final full = _reps.where((r) => r.full).toList();
    if (_reps.length < minReps || full.length < 4) return null;

    final last3 = _reps.sublist(_reps.length - 3);
    if (last3.where((r) => !r.full).length >= 2) return shrinkingMessage;

    final firstMs = _median([for (final r in full.take(3)) r.duration.inMilliseconds.toDouble()]);
    final lastMs = _mean([
      for (final r in full.sublist(full.length - 2)) r.duration.inMilliseconds.toDouble(),
    ]);
    if (lastMs > firstMs * slowdown && lastMs - firstMs >= minSlowdown.inMilliseconds) {
      return slowingMessage;
    }

    final firstRom = _median([for (final r in full.take(3)) romFraction(spec, r.deepestAngle)]);
    final lastRom = _mean([
      for (final r in _reps.sublist(_reps.length - 2)) romFraction(spec, r.deepestAngle),
    ]);
    if (firstRom - lastRom >= romDrop) return shrinkingMessage;
    return null;
  }

  static double _mean(List<double> v) => v.reduce((a, b) => a + b) / v.length;

  static double _median(List<double> v) {
    final s = [...v]..sort();
    final mid = s.length ~/ 2;
    return s.length.isOdd ? s[mid] : (s[mid - 1] + s[mid]) / 2;
  }
}

/// Works out which exercise someone is doing by running a rep counter for
/// every camera exercise on the same frames. Each counter only counts when the
/// body is in that exercise's position (lying for push-ups, hanging for
/// pull-ups, upright for curls...), so usually just one of them counts.
///
/// An exercise is chosen when it has two full reps and more than any other,
/// or, if two are level, at three reps by the cleaner form. Its counter keeps
/// the reps already done, so nothing is lost.
class ExerciseDetector {
  ExerciseDetector(List<ExerciseSpec> specs) : _counters = [for (final s in specs) RepCounter(s)];

  final List<RepCounter> _counters;
  RepCounter? _winner;

  /// The counter of the detected exercise, once there is one.
  RepCounter? get winner => _winner;

  /// The best guess so far with at least one full rep, for an on-screen hint.
  ExerciseSpec? get leading {
    final best = _ranked().first;
    return best.fullReps > 0 ? best.spec : null;
  }

  /// Feeds one frame. Returns the counter once the exercise is known.
  RepCounter? update(PoseFrame frame) {
    if (_winner != null) return _winner;
    for (final c in _counters) {
      c.update(frame);
    }
    final ranked = _ranked();
    final top = ranked.first, second = ranked.length > 1 ? ranked[1] : null;
    final runnerUp = second?.fullReps ?? 0;
    if (top.fullReps >= 2 && top.fullReps > runnerUp) {
      _winner = top;
    } else if (top.fullReps >= 3) {
      _winner = _formScore(top) >= _formScore(second!) ? top : second;
    }
    return _winner;
  }

  List<RepCounter> _ranked() => [..._counters]..sort((a, b) => b.fullReps.compareTo(a.fullReps));

  static int _formScore(RepCounter c) => c.reps.fold(0, (s, r) => s + r.score);
}
