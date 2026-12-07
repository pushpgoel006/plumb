import 'package:deep_vision/data/dashboard_stats.dart';
import 'package:deep_vision/data/workout_store.dart';
import 'package:deep_vision/engine/exercises.dart' as camera;
import 'package:deep_vision/gym/activity.dart';
import 'package:deep_vision/gym/day_classifier.dart';
import 'package:deep_vision/gym/gym_catalog.dart';
import 'package:deep_vision/gym/muscles.dart';
import 'package:flutter_test/flutter_test.dart';

SavedSet set(int day, int reps, {int? form, int hour = 9, String exercise = 'push_up'}) => SavedSet(
  exerciseId: exercise,
  startedAt: DateTime(2026, 12, day, hour),
  duration: const Duration(seconds: 60),
  fullReps: reps,
  shortReps: 0,
  formScore: form,
);

GymExercise ex(String id) => gymExerciseById(id)!;

void main() {
  group('camera progress', () {
    test('trained days are unique calendar days', () {
      final s = ProgressSummary.compute(sets: [set(3, 5), set(3, 6, hour: 18), set(5, 7)]);
      expect(s.trainedDays, {DateTime(2026, 12, 3), DateTime(2026, 12, 5)});
    });

    test('sessions are ordered and the change is first to latest', () {
      final s = ProgressSummary.compute(sets: [set(5, 9), set(1, 4), set(3, 6)]);
      expect(s.sessions.map((e) => e.reps), [4, 6, 9]);
      expect(s.repChange, 5);
      expect(s.bestReps, 9);
    });

    test('form rating averages the latest five and compares with the five before', () {
      final s = ProgressSummary.compute(
        sets: [
          for (var d = 1; d <= 5; d++) set(d, 5, form: 60),
          for (var d = 6; d <= 10; d++) set(d, 5, form: 80),
        ],
      );
      expect(s.rating!.score, 80);
      expect(s.rating!.change, 20);
      expect(s.rating!.label, 'Good');
    });

    test('no sets means an empty page', () {
      final s = ProgressSummary.compute(sets: const []);
      expect(s.isEmpty, isTrue);
      expect(s.rating, isNull);
    });
  });

  group('naming training days', () {
    test('bench press, pec fly and cable pushdown is a chest and triceps day', () {
      final d = classifyDay([ex('bench_press'), ex('pec_fly'), ex('cable_pushdown')]);
      expect(d.label, 'Chest and triceps day');
      expect(d.intensity[MuscleGroup.chest], 1.0);
      expect(d.intensity[MuscleGroup.triceps], 1.0);
      expect(d.intensity[MuscleGroup.shoulders], 0.5); // helped in the bench press
    });

    test('rows and curls make a back and biceps day', () {
      final d = classifyDay([
        ex('lat_pulldown'),
        ex('seated_cable_row'),
        ex('barbell_curl'),
        ex('hammer_curl'),
      ]);
      expect(d.label, 'Back and biceps day');
    });

    test('only leg exercises make a leg day', () {
      expect(
        classifyDay([ex('back_squat'), ex('leg_press'), ex('lying_leg_curl')]).label,
        'Leg day',
      );
    });

    test('curls and pushdowns make an arm day', () {
      expect(classifyDay([ex('barbell_curl'), ex('rope_pushdown')]).label, 'Arm day');
    });

    test('four or more regions make a full body day', () {
      expect(
        classifyDay([ex('bench_press'), ex('barbell_row'), ex('back_squat'), ex('plank')]).label,
        'Full body day',
      );
    });

    test('four or more upper-body regions make an upper body day', () {
      expect(
        classifyDay([
          ex('overhead_press'),
          ex('dumbbell_bench_press'),
          ex('pull_up'),
          ex('skull_crusher'),
          ex('hammer_curl'),
        ]).label,
        'Upper body day',
      );
    });

    test('only cardio makes a cardio day', () {
      expect(classifyDay([ex('treadmill_run'), ex('rowing_machine')]).label, 'Cardio day');
    });

    test('no exercises is a rest day', () {
      expect(classifyDay(const []).label, 'Rest day');
    });
  });

  group('catalog', () {
    test('ids are unique and every camera exercise is in it', () {
      final ids = gymExercises.map((e) => e.id).toList();
      expect(ids.toSet().length, ids.length);
      for (final spec in camera.exercises) {
        expect(gymExerciseById(spec.id), isNotNull, reason: spec.id);
      }
    });

    test('muscle text reads naturally', () {
      expect(ex('bench_press').musclesText, 'Works chest; also triceps and shoulders.');
      expect(ex('leg_extension').musclesText, 'Works quads.');
    });
  });

  group('activity', () {
    test('camera sets and gym entries merge into named days', () {
      final days = buildActivity(
        cameraSets: [set(3, 12, form: 90)],
        logEntries: [
          LogEntry(
            id: 1,
            exerciseId: 'bench_press',
            loggedAt: DateTime(2026, 12, 3, 18),
            sets: const [LogSet(weightKg: 60, reps: 10), LogSet(weightKg: 62.5, reps: 8)],
          ),
          LogEntry(
            id: 2,
            exerciseId: 'cable_pushdown',
            loggedAt: DateTime(2026, 12, 3, 18, 20),
            sets: const [],
          ),
          LogEntry(id: 3, exerciseId: 'leg_press', loggedAt: DateTime(2026, 12, 5), sets: const []),
        ],
      );
      expect(days.keys, containsAll([DateTime(2026, 12, 3), DateTime(2026, 12, 5)]));
      final dec3 = days[DateTime(2026, 12, 3)]!;
      expect(dec3.items.map((i) => i.exercise.id), ['push_up', 'bench_press', 'cable_pushdown']);
      expect(dec3.focus.label, 'Chest and triceps day');
      expect(dec3.items[1].detail, '2 sets: 60 kg × 10, 62.5 kg × 8');
      expect(dec3.items[2].detail, 'Logged without sets');
      expect(dec3.items[0].fromCamera, isTrue);
      expect(days[DateTime(2026, 12, 5)]!.focus.label, 'Leg day');
    });

    test('week and month totals add up muscles across days', () {
      final activity = buildActivity(
        cameraSets: const [],
        logEntries: [
          // Monday 7 Dec: chest and triceps.
          LogEntry(
            id: 1,
            exerciseId: 'bench_press',
            loggedAt: DateTime(2026, 12, 7, 18),
            sets: const [],
          ),
          LogEntry(
            id: 2,
            exerciseId: 'cable_pushdown',
            loggedAt: DateTime(2026, 12, 7, 18),
            sets: const [],
          ),
          // Wednesday 9 Dec: chest again, plus legs.
          LogEntry(
            id: 3,
            exerciseId: 'pec_fly',
            loggedAt: DateTime(2026, 12, 9, 18),
            sets: const [],
          ),
          LogEntry(
            id: 4,
            exerciseId: 'leg_press',
            loggedAt: DateTime(2026, 12, 9, 18),
            sets: const [],
          ),
          // Sunday 6 Dec belongs to the week before.
          LogEntry(
            id: 5,
            exerciseId: 'lat_pulldown',
            loggedAt: DateTime(2026, 12, 6, 18),
            sets: const [],
          ),
        ],
      );

      final week = PeriodSummary.of(activity, ActivityRange.week, DateTime(2026, 12, 10));
      expect(week.start, DateTime(2026, 12, 7));
      expect(week.end, DateTime(2026, 12, 14));
      expect(week.days.map((d) => d.day.day), [7, 9]);
      expect(week.daysPerMuscle[MuscleGroup.chest], 2);
      expect(week.daysPerMuscle[MuscleGroup.quads], 1);
      expect(week.intensity[MuscleGroup.lats], isNull);
      expect(week.regionsMissed, contains(BodyRegion.back));

      final month = PeriodSummary.of(activity, ActivityRange.month, DateTime(2026, 12, 20));
      expect(month.days, hasLength(3));
      expect(month.intensity[MuscleGroup.lats], 1.0);

      final day = PeriodSummary.of(activity, ActivityRange.day, DateTime(2026, 12, 8));
      expect(day.isEmpty, isTrue);
    });

    test('sets with only weight or only reps read well', () {
      expect(const LogSet(weightKg: 20).text, '20 kg');
      expect(const LogSet(reps: 12).text, '12 reps');
    });
  });
}
