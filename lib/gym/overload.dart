import '../data/routines.dart';
import '../data/units.dart';
import '../data/workout_store.dart';
import 'gym_catalog.dart';

/// What to aim for this time, from what you did last time.
class OverloadTarget {
  const OverloadTarget({
    required this.sets,
    required this.reps,
    this.weightKg,
    required this.increased,
    required this.reason,
  });

  final int sets;
  final int reps;
  final double? weightKg;

  /// True when this is a step up from last time.
  final bool increased;
  final String reason;

  List<LogSet> get plannedSets => [
    for (var i = 0; i < sets; i++) LogSet(weightKg: weightKg, reps: reps),
  ];
}

/// Weight step for an exercise: 1 kg per hand for dumbbell work, 2.5 kg for
/// everything else.
double weightStep(GymExercise ex) => ex.perHand ? 1.0 : 2.5;

/// Progressive overload: if every set at last time's top weight reached the
/// target reps, add one weight step; otherwise repeat the weight until it does.
/// Bodyweight work (no weight) adds a rep instead. Null without a last time.
OverloadTarget? nextTarget(GymExercise ex, List<LogSet> last, {RoutineItem? item}) {
  // Drop sets are extra work after a set, not what to progress from.
  final main = [
    for (final s in last)
      if (!s.drop) s,
  ];
  final withReps = [
    for (final s in main)
      if (s.reps != null) s,
  ];
  if (withReps.isEmpty) return null;
  final sets = item?.targetSets ?? main.length;
  final weighted = [
    for (final s in withReps)
      if (s.weightKg != null) s,
  ];

  if (weighted.isEmpty) {
    final best = withReps.map((s) => s.reps!).reduce((a, b) => a > b ? a : b);
    final target = item?.targetReps ?? best;
    final hit = withReps.every((s) => s.reps! >= target);
    return OverloadTarget(
      sets: sets,
      reps: hit ? target + 1 : target,
      increased: hit,
      reason: hit
          ? 'You hit $target reps on every set last time, so try ${target + 1}.'
          : 'Aim for $target reps on every set.',
    );
  }

  final top = weighted.map((s) => s.weightKg!).reduce((a, b) => a > b ? a : b);
  final atTop = [
    for (final s in weighted)
      if (s.weightKg == top) s,
  ];
  final reps = item?.targetReps ?? atTop.map((s) => s.reps!).reduce((a, b) => a < b ? a : b);
  final hit = atTop.length >= (item?.targetSets ?? 1) && atTop.every((s) => s.reps! >= reps);
  final next = hit ? top + weightStep(ex) : top;
  return OverloadTarget(
    sets: sets,
    reps: reps,
    weightKg: next,
    increased: hit,
    reason: hit
        ? 'You hit $reps reps on every set at ${formatWeight(top)}, so go up to ${formatWeight(next)}.'
        : 'Stay at ${formatWeight(top)} until you hit $reps reps on every set.',
  );
}
