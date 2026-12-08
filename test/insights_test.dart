import 'package:deep_vision/data/routines.dart';
import 'package:deep_vision/data/workout_store.dart';
import 'package:deep_vision/diet/diet_log.dart';
import 'package:deep_vision/diet/food_catalog.dart';
import 'package:deep_vision/diet/insights.dart';
import 'package:deep_vision/diet/targets.dart';
import 'package:deep_vision/gym/consistency.dart';
import 'package:deep_vision/gym/gym_catalog.dart';
import 'package:deep_vision/gym/overload.dart';
import 'package:flutter_test/flutter_test.dart';

const _profile = DietProfile(
  goal: DietGoal.gain,
  sex: Sex.male,
  age: 25,
  heightCm: 175,
  weightKg: 70,
  activity: Activity.moderate,
);

/// Daily weigh-ins for [days] days ending [end], changing [perDay] kg a day.
List<WeighIn> _weights(DateTime end, int days, double start, double perDay) => [
  for (var i = 0; i < days; i++)
    WeighIn(DateTime(end.year, end.month, end.day - (days - 1 - i)), start + perDay * i),
];

void main() {
  final today = DateTime(2026, 12, 9);

  group('calorie adjustment', () {
    test('building muscle with flat weight suggests eating more', () {
      final a = suggestCalorieAdjustment(_profile, _weights(today, 21, 70, 0), today)!;
      // Expected +0.25 kg a week, got 0: 0.25 × 1100 ≈ 275 → 300 (rounded to 50).
      expect(a.change, 300);
      expect(a.newTarget, DietTargets.of(_profile).calories + 300);
      expect(a.message, contains('held steady'));
    });

    test('losing too fast suggests eating more; on track suggests nothing', () {
      final lose = _profile.copyWith(goal: DietGoal.lose);
      // About 1 kg a week down: 0.5 kg too fast → +550, capped at +300.
      final fast = suggestCalorieAdjustment(lose, _weights(today, 21, 80, -1 / 7), today)!;
      expect(fast.change, 300);
      // 0.5 kg a week down: right on target.
      expect(suggestCalorieAdjustment(lose, _weights(today, 21, 80, -0.5 / 7), today), isNull);
    });

    test('needs three weigh-ins in each week', () {
      final few = [WeighIn(today, 70), WeighIn(today.subtract(const Duration(days: 14)), 70)];
      expect(suggestCalorieAdjustment(_profile, few, today), isNull);
    });
  });

  group('protein ideas', () {
    const whey = FoodItem(
      id: 'ty:whey',
      name: 'Whey protein',
      unit: '1 scoop (30 g)',
      kcal: 120,
      protein: 24,
    );
    const egg = FoodItem(
      id: 'us:egg',
      name: 'Egg, boiled',
      unit: 'large',
      kcal: 78,
      protein: 6.3,
      grams: 50,
    );
    const rice = FoodItem(id: 'us:rice', name: 'Rice', unit: 'cup', kcal: 205, protein: 4.3);
    const dal = FoodItem(id: 'in:dal', name: 'Dal', unit: 'bowl', kcal: 139, protein: 7.4);

    test('closes the gap with protein-dense foods, yours first', () {
      final ideas = proteinIdeas(40, [rice, dal, egg, whey], usage: {'us:egg': 9});
      // Dal (5 g protein per 100 kcal) is not a protein food.
      expect(ideas.map((i) => i.food.id), ['us:egg', 'ty:whey']);
      expect(ideas.first.amount, 3); // 40 / 6.3 = 6.3 eggs → capped at 3
      expect(ideas[1].amount, 2); // 40 / 24 = 1.67 → 2 scoops
      expect(ideas[1].text, '2 scoop (30 g) whey protein');
    });

    test('nothing when almost there, and never low-protein foods', () {
      expect(proteinIdeas(5, [whey]), isEmpty);
      expect(proteinIdeas(30, [rice]), isEmpty);
    });
  });

  group('overload', () {
    final bench = gymExerciseById('bench_press')!;
    final dbPress = gymExerciseById('dumbbell_bench_press')!;

    test('every set hit: add a step; missed: stay', () {
      const hit = [
        LogSet(weightKg: 60, reps: 8),
        LogSet(weightKg: 60, reps: 8),
        LogSet(weightKg: 60, reps: 9),
      ];
      final up = nextTarget(bench, hit)!;
      expect(up.weightKg, 62.5);
      expect(up.reps, 8);
      expect(up.sets, 3);
      expect(up.increased, isTrue);

      const missed = [LogSet(weightKg: 60, reps: 8), LogSet(weightKg: 60, reps: 6)];
      final stay = nextTarget(
        bench,
        missed,
        item: const RoutineItem(exerciseId: 'bench_press', targetReps: 8),
      )!;
      expect(stay.weightKg, 60);
      expect(stay.increased, isFalse);
      expect(stay.reason, contains('Stay at'));
    });

    test('dumbbells go up 1 kg per hand; bodyweight adds a rep', () {
      const last = [LogSet(weightKg: 20, reps: 10), LogSet(weightKg: 20, reps: 10)];
      expect(nextTarget(dbPress, last)!.weightKg, 21);
      const pullups = [LogSet(reps: 8), LogSet(reps: 8)];
      final t = nextTarget(gymExerciseById('pull_up')!, pullups)!;
      expect(t.reps, 9);
      expect(t.weightKg, isNull);
      expect(nextTarget(bench, const []), isNull);
    });
  });

  group('weekly goal and streak', () {
    test('counts weeks in a row that met the goal', () {
      // Wednesday 9 December 2026; weeks start Monday 7 December.
      final days = <DateTime>{
        DateTime(2026, 12, 7), DateTime(2026, 12, 8), // this week: 2
        for (final d in [30, 1, 2, 4])
          d > 7 ? DateTime(2026, 11, d) : DateTime(2026, 12, d), // last week: 4
        for (final d in [23, 24, 25]) DateTime(2026, 11, d), // week before: 3
        for (final d in [16, 17, 18, 19]) DateTime(2026, 11, d), // before that: 4
      };
      final c = Consistency.of(days, 3, today);
      expect(c.daysThisWeek, 2);
      expect(c.metThisWeek, isFalse);
      expect(c.streak, 3);
      expect(Consistency.of(days, 4, today).streak, 1); // the 3-day week breaks it
      expect(Consistency.of(days, 2, today).streak, 4); // this week counts once met
    });
  });
}
