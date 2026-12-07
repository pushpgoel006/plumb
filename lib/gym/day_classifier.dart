import 'gym_catalog.dart';
import 'muscles.dart';

/// What a training day worked, and what to call it.
class DayFocus {
  const DayFocus({required this.label, required this.intensity});

  /// "Chest and triceps day", "Leg day", "Full body day", "Rest day"...
  final String label;

  /// 1.0 for muscles an exercise was mainly for, 0.5 for helpers.
  final Map<MuscleGroup, double> intensity;

  static const rest = DayFocus(label: 'Rest day', intensity: {});
}

/// Names a day from the exercises done in it.
///
/// Each exercise votes for the body regions of its main muscles. Regions that
/// got at least half the top vote count make up the name, e.g. bench press,
/// pec fly and cable pushdown give "Chest and triceps day".
DayFocus classifyDay(Iterable<GymExercise> exercises) {
  final list = exercises.toList();
  if (list.isEmpty) return DayFocus.rest;

  final intensity = <MuscleGroup, double>{};
  for (final e in list) {
    for (final m in e.secondary) {
      if ((intensity[m] ?? 0) < 0.5) intensity[m] = 0.5;
    }
    for (final m in e.primary) {
      intensity[m] = 1.0;
    }
  }

  if (list.every((e) => e.category == GymCategory.cardio)) {
    return DayFocus(label: 'Cardio day', intensity: intensity);
  }

  final votes = <BodyRegion, int>{};
  for (final e in list) {
    for (final r in {for (final m in e.primary) m.region}) {
      votes[r] = (votes[r] ?? 0) + 1;
    }
  }
  final ranked = votes.entries.toList()
    ..sort((a, b) {
      final byVotes = b.value.compareTo(a.value);
      return byVotes != 0 ? byVotes : a.key.index.compareTo(b.key.index);
    });
  final top = ranked.first.value;
  final focus = [
    for (final e in ranked)
      if (e.value * 2 >= top) e.key,
  ];
  // Forearms come along with most pulling and curling; they only name the
  // day when nothing else does.
  if (focus.length > 1) focus.remove(BodyRegion.forearms);

  final String label;
  if (focus.length >= 4 && !focus.contains(BodyRegion.legs)) {
    label = 'Upper body day';
  } else if (focus.length >= 4) {
    label = 'Full body day';
  } else if (focus.length == 2 &&
      focus.contains(BodyRegion.biceps) &&
      focus.contains(BodyRegion.triceps)) {
    label = 'Arm day';
  } else if (focus.length == 1 && focus.single == BodyRegion.legs) {
    label = 'Leg day';
  } else {
    final words = [for (final r in focus) r.word];
    final joined = words.length == 1
        ? words.single
        : '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}';
    label = '${joined[0].toUpperCase()}${joined.substring(1)} day';
  }
  return DayFocus(label: label, intensity: intensity);
}
