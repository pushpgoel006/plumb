import 'package:flutter_test/flutter_test.dart';
import 'package:deep_vision/data/routines.dart';
import 'package:deep_vision/data/workout_store.dart';
import 'package:deep_vision/gym/gym_catalog.dart';
import 'package:deep_vision/gym/muscles.dart';
import 'package:deep_vision/gym/recovery.dart';
import 'package:deep_vision/gym/suggestion.dart';

final now = DateTime(2026, 12, 7, 18);

TrainingEvent ev(String id, Duration ago, int sets) =>
    TrainingEvent(gymExerciseById(id)!, now.subtract(ago), sets);

void main() {
  group('training events', () {
    test('entries without sets count as three sets, camera sets as one', () {
      final events = trainingEvents(
        cameraSets: [
          SavedSet(
            exerciseId: 'squat',
            startedAt: now,
            duration: Duration.zero,
            fullReps: 8,
            shortReps: 0,
            formScore: 90,
          ),
        ],
        logEntries: [
          LogEntry(id: 1, exerciseId: 'bench_press', loggedAt: now, sets: const []),
          LogEntry(
            id: 2,
            exerciseId: 'pec_fly',
            loggedAt: now,
            sets: const [LogSet(reps: 10), LogSet(reps: 10)],
          ),
        ],
      );
      final sets = {for (final e in events) e.exercise.id: e.sets};
      expect(sets, {'squat': 1, 'bench_press': 3, 'pec_fly': 2});
    });

    test('helping muscles get half the sets', () {
      final e = ev('bench_press', Duration.zero, 4);
      expect(e.setsFor(MuscleGroup.chest), 4);
      expect(e.setsFor(MuscleGroup.triceps), 2);
      expect(e.setsFor(MuscleGroup.quads), 0);
    });
  });

  group('recovery', () {
    test('a 9-set chest day: sore next day, recovering on day two, fresh by day four', () {
      RecoveryStatus at(Duration ago) => RecoveryMap.compute([
        ev('bench_press', ago, 4),
        ev('incline_bench_press', ago, 3),
        ev('pec_fly', ago, 2),
      ], now).status(MuscleGroup.chest);

      expect(at(const Duration(hours: 20)), RecoveryStatus.sore);
      expect(at(const Duration(hours: 48)), RecoveryStatus.recovering);
      expect(at(const Duration(hours: 90)), RecoveryStatus.fresh);
    });

    test('untrained muscles are fresh and hours to fresh is zero', () {
      final map = RecoveryMap.compute([ev('bench_press', const Duration(hours: 2), 4)], now);
      expect(map.status(MuscleGroup.quads), RecoveryStatus.fresh);
      expect(map.muscles[MuscleGroup.quads]!.hoursToFresh, 0);
      expect(map.muscles[MuscleGroup.quads]!.lastTrained, isNull);
      expect(map.muscles[MuscleGroup.chest]!.hoursToFresh, greaterThan(0));
    });

    test('training older than the window is ignored but still sets last trained', () {
      final map = RecoveryMap.compute([ev('bench_press', const Duration(days: 20), 20)], now);
      expect(map.status(MuscleGroup.chest), RecoveryStatus.fresh);
      expect(map.muscles[MuscleGroup.chest]!.lastTrained, isNotNull);
    });
  });

  group('weekly volume', () {
    test('sums sets per muscle inside the week only', () {
      final events = [
        ev('bench_press', const Duration(hours: 2), 4), // Monday
        ev('bench_press', const Duration(days: 3), 5), // previous Friday
      ];
      final weeks = volumeByWeek(events, now, weeks: 2);
      expect(weeks.last.sets[MuscleGroup.chest], 4);
      expect(weeks.first.sets[MuscleGroup.chest], 5);
      expect(weeks.last.weekStart, DateTime(2026, 12, 7));
    });
  });

  group('what to train today', () {
    test('after a hard chest day it does not suggest push', () {
      final events = [
        ev('bench_press', const Duration(hours: 20), 5),
        ev('incline_bench_press', const Duration(hours: 20), 4),
        ev('overhead_press', const Duration(hours: 20), 4),
      ];
      final s = suggestTraining(recovery: RecoveryMap.compute(events, now), events: events);
      expect(s.isRest, isFalse);
      expect(s.split, isNot(DaySplit.push));
      expect(s.exercises, isNotEmpty);
      for (final e in s.exercises) {
        expect(e.primary.contains(MuscleGroup.chest), isFalse);
      }
    });

    test('suggests the muscles trained longest ago, using your usual exercises', () {
      final events = [
        ev('lat_pulldown', const Duration(days: 30), 3),
        ev('squat', const Duration(days: 2), 5),
        ev('bench_press', const Duration(days: 3), 5),
      ];
      final s = suggestTraining(recovery: RecoveryMap.compute(events, now), events: events);
      expect(s.split, DaySplit.pull);
      expect(s.exercises.first.id, 'lat_pulldown');
    });

    test('covers each muscle of the day without piling on one', () {
      final events = [
        ev('squat', const Duration(days: 2), 5),
        ev('bench_press', const Duration(days: 2), 5),
      ];
      final s = suggestTraining(recovery: RecoveryMap.compute(events, now), events: events);
      expect(s.split, DaySplit.pull);
      expect(s.exercises.any((e) => e.primary.first == MuscleGroup.biceps), isTrue);
      final lats = s.exercises.where((e) => e.primary.first == MuscleGroup.lats).length;
      expect(lats, lessThanOrEqualTo(2));
    });

    test('picks a matching routine', () {
      final events = [
        ev('squat', const Duration(days: 2), 5),
        ev('bench_press', const Duration(days: 2), 5),
      ];
      const pull = Routine(
        id: 7,
        name: 'Back',
        items: [
          RoutineItem(exerciseId: 'barbell_row'),
          RoutineItem(exerciseId: 'lat_pulldown'),
        ],
      );
      final s = suggestTraining(
        recovery: RecoveryMap.compute(events, now),
        events: events,
        routines: [pull],
      );
      expect(s.routine?.id, 7);
      expect(s.toRoutine().name, 'Back');
    });

    test('rest when everything is worked', () {
      final events = [
        for (final id in [
          'bench_press',
          'barbell_row',
          'squat',
          'romanian_deadlift',
          'barbell_curl',
          'overhead_press',
          'crunch',
          'standing_calf_raise',
          'skull_crusher',
          'barbell_shrug',
          'plank',
          'lying_leg_curl',
        ])
          if (gymExerciseById(id) != null) ev(id, const Duration(hours: 3), 8),
      ];
      final s = suggestTraining(recovery: RecoveryMap.compute(events, now), events: events);
      expect(s.isRest, isTrue);
      expect(s.title, 'Rest day');
    });
  });

  // A leg day logged afterwards for Sunday, then chest Monday and back
  // Tuesday, as two or so heavy sets each. Wednesday must not be leg day.
  group('leg day logged for an earlier day', () {
    TrainingEvent at(String id, DateTime t, int sets) =>
        TrainingEvent(gymExerciseById(id)!, t, sets);
    final sun = DateTime(2026, 12, 6, 12),
        mon = DateTime(2026, 12, 7, 12),
        tue = DateTime(2026, 12, 8, 12);
    final week = [
      at('back_squat', sun, 2),
      at('hack_squat', sun, 2),
      at('leg_extension', sun, 2),
      at('cable_pushdown', sun, 1),
      at('bench_press', mon, 3),
      at('incline_bench_press', mon, 2),
      at('incline_dumbbell_press', mon, 2),
      at('skull_crusher', mon, 1),
      at('lat_pulldown', tue, 4),
      at('machine_row', tue, 3),
      at('t_bar_row', tue, 1),
      at('barbell_row', tue, 1),
      at('cable_curl', tue, 2),
    ];

    test('quads read sore the day after and recovering on Wednesday', () {
      expect(RecoveryMap.compute(week, mon).status(MuscleGroup.quads), RecoveryStatus.sore);
      final wed = RecoveryMap.compute(week, DateTime(2026, 12, 9, 12));
      expect(wed.status(MuscleGroup.quads), RecoveryStatus.recovering);
    });

    test('Wednesday does not suggest legs again', () {
      final wed = DateTime(2026, 12, 9, 12);
      final s = suggestTraining(recovery: RecoveryMap.compute(week, wed), events: week);
      expect(s.split, isNot(DaySplit.legs));
    });

    test('legs come back by Friday', () {
      final fri = DateTime(2026, 12, 11, 12);
      expect(RecoveryMap.compute(week, fri).status(MuscleGroup.quads), RecoveryStatus.fresh);
    });
  });
}
