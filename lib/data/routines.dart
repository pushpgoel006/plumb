import 'units.dart';
import 'workout_store.dart';

/// One exercise in a routine, with optional targets.
class RoutineItem {
  const RoutineItem({
    required this.exerciseId,
    this.targetSets,
    this.targetReps,
    this.targetWeightKg,
  });

  final String exerciseId;
  final int? targetSets;
  final int? targetReps;
  final double? targetWeightKg;

  RoutineItem copyWith({int? targetSets, int? targetReps, double? targetWeightKg}) => RoutineItem(
    exerciseId: exerciseId,
    targetSets: targetSets ?? this.targetSets,
    targetReps: targetReps ?? this.targetReps,
    targetWeightKg: targetWeightKg ?? this.targetWeightKg,
  );

  /// "3 × 8 at 60 kg", "3 sets", "8 reps", or null with no targets.
  String? get targetText {
    final parts = <String>[];
    final s = targetSets, r = targetReps, w = targetWeightKg;
    if (s != null && r != null) {
      parts.add('$s × $r');
    } else if (s != null) {
      parts.add('$s ${s == 1 ? 'set' : 'sets'}');
    } else if (r != null) {
      parts.add('$r reps');
    }
    if (w != null) parts.add(parts.isEmpty ? formatWeight(w) : 'at ${formatWeight(w)}');
    return parts.isEmpty ? null : parts.join(' ');
  }

  /// Sets to show when running the routine: the target count, each with the
  /// target reps and weight.
  List<LogSet> get plannedSets => [
    for (var i = 0; i < (targetSets ?? 1); i++) LogSet(weightKg: targetWeightKg, reps: targetReps),
  ];
}

/// A saved workout, yours or made by the AI coach.
class Routine {
  const Routine({this.id, required this.name, this.source = 'user', required this.items});

  final int? id;
  final String name;

  /// 'user' or 'ai'.
  final String source;
  final List<RoutineItem> items;
}

/// Builds a routine from what was logged (for "Save today as a routine").
/// Exercises keep their order; each one's target is its first set with
/// numbers, and the set count is how many sets were logged.
List<RoutineItem> routineItemsFromEntries(List<LogEntry> entries) {
  final byExercise = <String, List<LogSet>>{};
  for (final e in [...entries]..sort((a, b) => a.loggedAt.compareTo(b.loggedAt))) {
    byExercise.putIfAbsent(e.exerciseId, () => []).addAll(e.sets);
  }
  return [
    for (final MapEntry(key: id, value: sets) in byExercise.entries)
      RoutineItem(
        exerciseId: id,
        targetSets: sets.isEmpty ? null : sets.length,
        targetReps: sets.where((s) => s.reps != null).firstOrNull?.reps,
        targetWeightKg: sets.where((s) => s.weightKg != null).firstOrNull?.weightKg,
      ),
  ];
}

/// A finished (or in-progress) workout session.
class Workout {
  const Workout({required this.id, required this.startedAt, this.endedAt, this.routineId});
  final int id;
  final DateTime startedAt;
  final DateTime? endedAt;
  final int? routineId;
}
