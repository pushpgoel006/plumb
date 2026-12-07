import 'package:deep_vision/data/routines.dart';
import 'package:deep_vision/data/units.dart';
import 'package:deep_vision/data/workout_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => weightUnit.value = WeightUnit.kg);

  group('units', () {
    test('kilograms show to the nearest quarter kilo', () {
      expect(formatWeight(60, WeightUnit.kg), '60 kg');
      expect(formatWeight(62.5, WeightUnit.kg), '62.5 kg');
      expect(formatWeight(81.333, WeightUnit.kg), '81.25 kg');
    });

    test('pounds convert and round to the nearest half pound', () {
      expect(formatWeight(60, WeightUnit.lb), '132.5 lb');
      expect(formatWeight(20, WeightUnit.lb), '44 lb');
    });

    test('typed pounds are stored as kilograms', () {
      expect(fromDisplayWeight(135, WeightUnit.lb), closeTo(61.235, 0.001));
      expect(
        toDisplayWeight(fromDisplayWeight(135, WeightUnit.lb), WeightUnit.lb),
        closeTo(135, 1e-9),
      );
    });

    test('set text follows the current unit', () {
      const s = LogSet(weightKg: 100, reps: 5);
      expect(s.text, '100 kg × 5');
      weightUnit.value = WeightUnit.lb;
      expect(s.text, '220.5 lb × 5');
    });

    test('weight changes carry a sign', () {
      expect(formatWeightChange(5, WeightUnit.kg), '+5 kg');
      expect(formatWeightChange(-2.5, WeightUnit.kg), '-2.5 kg');
    });
  });

  group('routines', () {
    test('target text reads naturally', () {
      expect(
        const RoutineItem(
          exerciseId: 'x',
          targetSets: 3,
          targetReps: 8,
          targetWeightKg: 60,
        ).targetText,
        '3 × 8 at 60 kg',
      );
      expect(const RoutineItem(exerciseId: 'x', targetSets: 4).targetText, '4 sets');
      expect(const RoutineItem(exerciseId: 'x', targetWeightKg: 20).targetText, '20 kg');
      expect(const RoutineItem(exerciseId: 'x').targetText, isNull);
    });

    test('planned sets repeat the targets', () {
      final sets = const RoutineItem(exerciseId: 'x', targetSets: 3, targetReps: 10).plannedSets;
      expect(sets, hasLength(3));
      expect(sets.every((s) => s.reps == 10 && s.weightKg == null), isTrue);
    });

    test('saving today as a routine keeps order, set counts and first numbers', () {
      final items = routineItemsFromEntries([
        LogEntry(
          id: 2,
          exerciseId: 'cable_pushdown',
          loggedAt: DateTime(2026, 12, 7, 19),
          sets: const [],
        ),
        LogEntry(
          id: 1,
          exerciseId: 'bench_press',
          loggedAt: DateTime(2026, 12, 7, 18),
          sets: const [LogSet(weightKg: 60, reps: 10), LogSet(weightKg: 62.5, reps: 8)],
        ),
        LogEntry(
          id: 3,
          exerciseId: 'bench_press',
          loggedAt: DateTime(2026, 12, 7, 18, 30),
          sets: const [LogSet(weightKg: 65, reps: 5)],
        ),
      ]);
      expect(items.map((i) => i.exerciseId), ['bench_press', 'cable_pushdown']);
      expect(items.first.targetSets, 3);
      expect(items.first.targetReps, 10);
      expect(items.first.targetWeightKg, 60);
      expect(items.last.targetSets, isNull);
    });
  });
}
