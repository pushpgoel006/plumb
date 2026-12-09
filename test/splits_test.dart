import 'package:deep_vision/data/routines.dart';
import 'package:deep_vision/gym/gym_catalog.dart';
import 'package:deep_vision/gym/muscles.dart';
import 'package:deep_vision/gym/recovery.dart';
import 'package:deep_vision/gym/suggestion.dart';
import 'package:flutter_test/flutter_test.dart';

TrainingEvent at(String id, DateTime t, int sets) => TrainingEvent(gymExerciseById(id)!, t, sets);

final sun = DateTime(2026, 12, 6, 12);
final mon = DateTime(2026, 12, 7, 12);
final tue = DateTime(2026, 12, 8, 12);
final wed = DateTime(2026, 12, 9, 12);

// Legs Sunday, chest Monday, back Tuesday.
final week = [
  at('back_squat', sun, 2),
  at('hack_squat', sun, 2),
  at('leg_extension', sun, 2),
  at('bench_press', mon, 3),
  at('incline_bench_press', mon, 2),
  at('incline_dumbbell_press', mon, 2),
  at('lat_pulldown', tue, 4),
  at('machine_row', tue, 3),
  at('cable_curl', tue, 2),
];

TrainSuggestion suggest(
  TrainingSplit split,
  List<TrainingEvent> events, {
  DateTime? now,
  List<Routine> routines = const [],
}) => suggestTraining(
  recovery: RecoveryMap.compute(events, now ?? wed),
  events: events,
  routines: routines,
  split: split,
);

void main() {
  test('push / pull / legs goes on from the last day done', () {
    final s = suggest(TrainingSplit.ppl, week);
    expect(s.split, DaySplit.legs);
    expect(s.reason, contains('You did pull day yesterday'));
  });

  test('upper / lower alternates', () {
    expect(suggest(TrainingSplit.upperLower, week).split, DaySplit.lower);
  });

  test('body part split follows its order', () {
    // Chest, back, legs, shoulders, arms: back was last, so legs.
    expect(suggest(TrainingSplit.bodyPart, week).split, DaySplit.legs);
  });

  test('a sore next day is skipped for the next one that is ready', () {
    // Heavy legs Monday, pull Tuesday: legs are due Wednesday but still sore.
    final events = [
      at('back_squat', mon, 5),
      at('leg_press', mon, 4),
      at('leg_extension', mon, 3),
      at('lat_pulldown', tue, 4),
      at('machine_row', tue, 3),
      at('cable_curl', tue, 2),
    ];
    final s = suggest(TrainingSplit.ppl, events);
    expect(s.split, DaySplit.push);
    expect(s.reason, contains('Leg day is next'));
    expect(s.reason, contains('still sore'));
  });

  test('with no history a split starts at its first day', () {
    final s = suggest(TrainingSplit.ppl, const []);
    expect(s.split, DaySplit.push);
    expect(s.reason, contains('First day'));
  });

  test('chest day lists several chest exercises', () {
    final s = suggest(TrainingSplit.bodyPart, const []);
    expect(s.split, DaySplit.chest);
    expect(s.exercises.length, greaterThanOrEqualTo(3));
    expect(s.exercises.every((e) => e.primary.contains(MuscleGroup.chest)), isTrue);
  });

  test('my routines run in order after the last one done', () {
    Routine r(String name, List<String> ids) => Routine(
      name: name,
      items: [for (final id in ids) RoutineItem(exerciseId: id, targetSets: 3)],
    );
    final routines = [
      r('Push A', ['bench_press', 'incline_bench_press']),
      r('Pull A', ['lat_pulldown', 'machine_row']),
      r('Legs A', ['back_squat', 'leg_extension']),
    ];
    final s = suggest(TrainingSplit.routines, week, routines: routines);
    expect(s.title, 'Legs A');
    expect(s.routine?.name, 'Legs A');
    expect(s.reason, contains('You did Pull A yesterday'));
  });

  test('my routines without any saved falls back to auto', () {
    final s = suggest(TrainingSplit.routines, week);
    expect(s.split, isNot(DaySplit.legs));
  });

  test('muscle pairs go chest-triceps, back-biceps, shoulders-abs, legs-abs', () {
    // Back and biceps was Tuesday, so shoulders and abs is next.
    final s = suggest(TrainingSplit.pairs, week);
    expect(s.split, DaySplit.shouldersAbs);
    expect(s.exercises.any((e) => e.primary.contains(MuscleGroup.shoulders)), isTrue);
    expect(s.exercises.any((e) => e.primary.contains(MuscleGroup.abs)), isTrue);
  });
}
