import 'package:deep_vision/data/workout_store.dart';
import 'package:deep_vision/engine/lift_demos.dart';
import 'package:deep_vision/engine/mannequin.dart';
import 'package:deep_vision/gym/activity.dart';
import 'package:deep_vision/gym/gym_catalog.dart';
import 'package:deep_vision/gym/muscles.dart';
import 'package:deep_vision/gym/recovery.dart';
import 'package:deep_vision/gym/strength.dart';
import 'package:deep_vision/gym/suggestion.dart';
import 'package:deep_vision/ui/widgets/rest_timer.dart';
import 'package:deep_vision/ui/widgets/sets_editor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('catalog', () {
    test('ids are unique', () {
      final ids = gymExercises.map((e) => e.id).toList();
      expect(ids.toSet().length, ids.length);
    });

    test('every recommended lift exists and belongs to its group', () {
      for (final MapEntry(key: cat, value: ids) in recommendedIds.entries) {
        expect(ids, isNotEmpty, reason: cat.label);
        for (final id in ids) {
          final e = gymExerciseById(id);
          expect(e, isNotNull, reason: id);
          expect(e!.category, cat, reason: id);
        }
      }
    });

    test('dumbbell work is per hand; one-arm moves are not doubled', () {
      expect(gymExerciseById('dumbbell_bench_press')!.perHand, isTrue);
      expect(gymExerciseById('dumbbell_bench_press')!.oneSided, isFalse);
      expect(gymExerciseById('one_arm_dumbbell_row')!.oneSided, isTrue);
      expect(gymExerciseById('bench_press')!.perHand, isFalse);
      for (final id in oneSidedIds) {
        expect(gymExerciseById(id), isNotNull, reason: id);
      }
    });
  });

  group('per-hand logging', () {
    test('summary says per hand and volume counts both dumbbells', () {
      final entry = LogEntry(
        id: 1,
        exerciseId: 'dumbbell_bench_press',
        loggedAt: DateTime(2026, 12, 7),
        sets: const [LogSet(weightKg: 17.5, reps: 10)],
      );
      expect(entry.summary, '1 set (per hand): 17.5 kg × 10');
      expect(sessionsFrom([entry]).single.volume, 350);

      final barbell = LogEntry(
        id: 2,
        exerciseId: 'bench_press',
        loggedAt: DateTime(2026, 12, 7),
        sets: const [LogSet(weightKg: 60, reps: 10)],
      );
      expect(barbell.summary, '1 set: 60 kg × 10');
      expect(sessionsFrom([barbell]).single.volume, 600);
    });
  });

  group('sets editor', () {
    test('camera reps go into the first set not done, then add sets', () {
      final c = SetsEditorController(
        initial: const [LogSet(weightKg: 20, reps: 10), LogSet(weightKg: 20, reps: 10)],
      );
      expect(c.recordReps(12), 0);
      expect(c.recordReps(9), 1);
      expect(c.recordReps(7), 2);
      expect(c.sets.map((s) => s.reps), [12, 9, 7]);
      expect(c.sets.last.weightKg, 20);
      expect([c.isDone(0), c.isDone(1), c.isDone(2)], [true, true, true]);
      c.dispose();
    });

    test('removing a set keeps the ticks on the sets after it', () {
      final c = SetsEditorController(
        initial: const [LogSet(reps: 1), LogSet(reps: 2), LogSet(reps: 3)],
      );
      c.toggleDone(2);
      c.removeSet(0);
      expect(c.isDone(1), isTrue);
      expect(c.isDone(0), isFalse);
      c.dispose();
    });
  });

  group('rest timer', () {
    test('counts down from the default and can be changed or skipped', () {
      final t = RestTimer()..start(90);
      expect(t.running, isTrue);
      expect(t.remaining, inInclusiveRange(89, 90));
      t.add(15);
      expect(t.remaining, inInclusiveRange(104, 105));
      t.add(-200);
      expect(t.running, isFalse);
      t.start(60);
      t.stop();
      expect(t.running, isFalse);
      t.dispose();
    });
  });

  group('camera sets in the log', () {
    test('a camera set saved into an entry is not counted twice', () {
      final at = DateTime(2026, 12, 7, 9);
      final entries = [
        LogEntry(id: 5, exerciseId: 'push_up', loggedAt: at, sets: const [LogSet(reps: 12)]),
      ];
      final camera = [
        SavedSet(
          exerciseId: 'push_up',
          startedAt: at,
          duration: Duration.zero,
          fullReps: 12,
          shortReps: 0,
          formScore: 94,
          entryId: 5,
        ),
      ];
      final day = buildActivity(cameraSets: camera, logEntries: entries)[dayOf(at)]!;
      expect(day.items, hasLength(1));
      expect(day.items.single.detail, contains('Counted by camera, form 94'));
      final events = trainingEvents(cameraSets: camera, logEntries: entries);
      expect(events, hasLength(1));
      expect(events.single.sets, 1);
    });
  });

  group('suggestions', () {
    test('never two versions of the same movement', () {
      final now = DateTime(2026, 12, 7, 18);
      final events = [
        TrainingEvent(gymExerciseById('bench_press')!, now.subtract(const Duration(hours: 5)), 5),
        TrainingEvent(gymExerciseById('back_squat')!, now.subtract(const Duration(days: 1)), 5),
      ];
      final s = suggestTraining(recovery: RecoveryMap.compute(events, now), events: events);
      final moves = s.exercises.map(movementOf).toList();
      expect(moves.toSet().length, moves.length, reason: moves.join(', '));
      expect(s.split, DaySplit.pull);
      expect(s.exercises.any((e) => e.primary.first == MuscleGroup.biceps), isTrue);
    });
  });

  group('lift demos', () {
    test('every demo is for a real exercise and has steps through the movement', () {
      for (final id in liftDemoIds) {
        expect(gymExerciseById(id), isNotNull, reason: id);
        final d = demoFor(id)!;
        expect(d.steps.first.phase, DemoPhase.start, reason: id);
        expect(d.steps.map((s) => s.phase).toSet().length, greaterThanOrEqualTo(3), reason: id);
      }
      expect(demoFor('push_up'), isNotNull);
      expect(demoFor('plank'), isNull);
    });

    test('figures stand on the floor; lying lifts rest on the bench', () {
      for (final id in liftDemoIds) {
        final m = demoFor(id)!.motion;
        for (final pose in [m.start, m.target]) {
          final s = Mannequin.solve(pose, m.contact);
          final lowest = s.points.values.map((p) => p.y).reduce((a, b) => a < b ? a : b);
          expect(lowest, greaterThan(-0.05), reason: '$id goes through the floor');
          if (m.contact == Contact.bench) {
            expect(s[MJ.pelvis].y, Mannequin.benchHipHeight, reason: id);
            expect(s[MJ.lToe].y, lessThan(0.15), reason: '$id feet reach the floor');
          }
        }
      }
    });

    test('bench press locks out with the arms pointing at the ceiling', () {
      final m = demoFor('bench_press')!.motion;
      final top = Mannequin.solve(m.start, m.contact);
      final arm = (top[MJ.lWrist] - top[MJ.lShoulder]).normalized;
      expect(arm.y, greaterThan(0.95));
    });
  });
}
