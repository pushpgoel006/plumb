import 'dart:convert';
import 'dart:io';

import 'package:deep_vision/diet/diet_log.dart';
import 'package:deep_vision/diet/food_catalog.dart';
import 'package:deep_vision/diet/targets.dart';
import 'package:flutter_test/flutter_test.dart';

const _profile = DietProfile(
  goal: DietGoal.maintain,
  sex: Sex.male,
  age: 25,
  heightCm: 175,
  weightKg: 70,
  activity: Activity.moderate,
);

List<FoodItem> _realFoods() {
  final raw = jsonDecode(File('assets/food/foods.json').readAsStringSync()) as Map;
  return [
    for (final f in raw['foods'] as List) FoodItem.fromJson(Map<String, Object?>.from(f as Map)),
  ];
}

void main() {
  group('targets', () {
    test('resting burn follows Mifflin-St Jeor', () {
      // 10 × 70 + 6.25 × 175 − 5 × 25 + 5 = 1673.75
      expect(DietTargets.restingBurn(_profile), closeTo(1673.75, 0.01));
      final female = DietProfile(
        goal: DietGoal.maintain,
        sex: Sex.female,
        age: 25,
        heightCm: 175,
        weightKg: 70,
        activity: Activity.moderate,
      );
      expect(DietTargets.restingBurn(female), closeTo(1507.75, 0.01));
    });

    test('calories follow the goal and protein the bodyweight', () {
      final maintain = DietTargets.of(_profile);
      expect(maintain.maintenance, 2590); // 1673.75 × 1.55 = 2594 → 2590
      expect(maintain.calories, 2590);
      expect(maintain.protein, 110); // 70 × 1.6 = 112 → 110

      final lose = DietTargets.of(_profile.copyWith(goal: DietGoal.lose));
      expect(lose.calories, 2080); // × 0.8
      expect(lose.protein, 140); // 70 × 2.0

      final gain = DietTargets.of(_profile.copyWith(goal: DietGoal.gain));
      expect(gain.calories, 2850); // × 1.1
      expect(gain.protein, 125); // 70 × 1.8 = 126 → 125
    });

    test('your own numbers override the formula', () {
      final t = DietTargets.of(_profile.copyWith(calorieOverride: 2200, proteinOverride: 150));
      expect(t.calories, 2200);
      expect(t.protein, 150);
      final cleared = _profile.copyWith(calorieOverride: 2200).copyWith(clearOverrides: true);
      expect(DietTargets.of(cleared).calories, 2590);
    });

    test('profile survives saving', () {
      final p = _profile.copyWith(goal: DietGoal.lose, proteinOverride: 150);
      final back = DietProfile.fromJson(
        jsonDecode(jsonEncode(p.toJson())) as Map<String, Object?>,
      )!;
      expect(back.goal, DietGoal.lose);
      expect(back.proteinOverride, 150);
      expect(back.weightKg, 70);
      expect(DietProfile.fromJson({'goal': 'nonsense'}), isNull);
    });
  });

  group('logging', () {
    const roti = FoodItem(
      id: 'in:X',
      name: 'Chapati/Roti',
      unit: 'chapati',
      kcal: 73,
      protein: 2.1,
    );
    const egg = FoodItem(
      id: 'us:1',
      name: 'Egg, boiled',
      unit: 'large',
      kcal: 78,
      protein: 6.3,
      grams: 50,
    );
    final at = DateTime(2026, 12, 8, 9);

    test('servings multiply calories and protein', () {
      final e = FoodLogEntry.of(roti, at: at, meal: Meal.breakfast, amount: 3);
      expect(e.kcal, closeTo(219, 0.01));
      expect(e.protein, closeTo(6.3, 0.01));
      expect(e.amountText, '3 chapati');
      expect(
        FoodLogEntry.of(roti, at: at, meal: Meal.lunch, amount: 1.5).amountText,
        '1.5 chapati',
      );
    });

    test('grams work for foods with a weight, not for Indian dishes', () {
      final e = FoodLogEntry.of(egg, at: at, meal: Meal.breakfast, grams: 100);
      expect(e.kcal, closeTo(156, 0.01));
      expect(e.amountText, '100 g');
      expect(egg.byGrams, isTrue);
      expect(roti.byGrams, isFalse);
      expect(roti.source, FoodSource.indian);
    });

    test('a diet day runs from 4 AM to 4 AM', () {
      expect(dietDayOf(DateTime(2026, 12, 8, 1, 10)), DateTime(2026, 12, 7));
      expect(dietDayOf(DateTime(2026, 12, 8, 3, 59)), DateTime(2026, 12, 7));
      expect(dietDayOf(DateTime(2026, 12, 8, 4)), DateTime(2026, 12, 8));
      expect(dietDayOf(DateTime(2026, 12, 8, 23, 30)), DateTime(2026, 12, 8));
      final (from, until) = dietDayRange(DateTime(2026, 12, 7));
      expect(from, DateTime(2026, 12, 7, 4));
      expect(until, DateTime(2026, 12, 8, 4));
      // Entries filled in for a past day are stored at midday, inside its range.
      expect(dietDayOf(DateTime(2026, 12, 7, 12)), DateTime(2026, 12, 7));
    });

    test('the meal follows the time of day', () {
      expect(Meal.at(DateTime(2026, 1, 1, 8)), Meal.breakfast);
      expect(Meal.at(DateTime(2026, 1, 1, 13)), Meal.lunch);
      expect(Meal.at(DateTime(2026, 1, 1, 17)), Meal.snacks);
      expect(Meal.at(DateTime(2026, 1, 1, 21)), Meal.dinner);
      expect(Meal.at(DateTime(2026, 1, 2, 2)), Meal.snacks);
    });

    test('totals and the 7-day weight average', () {
      final t = Totals.of([
        FoodLogEntry.of(roti, at: at, meal: Meal.lunch, amount: 2),
        FoodLogEntry.of(egg, at: at, meal: Meal.lunch, amount: 2),
      ]);
      expect(t.kcal, closeTo(302, 0.01));
      expect(t.protein, closeTo(16.8, 0.01));

      final w = [
        WeighIn(DateTime(2026, 12, 1), 71),
        WeighIn(DateTime(2026, 12, 5), 70),
        WeighIn(DateTime(2026, 12, 8), 69),
        WeighIn(DateTime(2026, 11, 20), 80),
      ];
      expect(averageWeight(w, DateTime(2026, 12, 8)), closeTo(69.5, 0.01));
      expect(averageWeight(w, DateTime(2026, 10, 1)), isNull);
    });
  });

  group('food list', () {
    final foods = _realFoods();
    final catalog = FoodCatalog(foods);

    test('every food has an id, calories and protein, and ids are unique', () {
      expect(foods.length, greaterThan(800));
      expect(foods.map((f) => f.id).toSet().length, foods.length);
      for (final f in foods) {
        expect(f.kcal, greaterThan(0), reason: f.name);
        expect(f.protein, greaterThanOrEqualTo(0), reason: f.name);
      }
    });

    test('no deep-fried dish with the frying oil counted (poori at 900+ kcal)', () {
      for (final f in foods) {
        expect(f.kcal, lessThanOrEqualTo(900), reason: '${f.name}: ${f.kcal} per ${f.unit}');
      }
      final poori = foods.where((f) => f.name == 'Poori').single;
      expect(poori.kcal, lessThan(150));
    });

    test('everyday Indian food is there with sensible numbers', () {
      FoodItem find(String name) => foods.firstWhere((f) => f.name.startsWith(name));
      expect(find('Chapati/Roti').kcal, inInclusiveRange(60, 110));
      expect(find('Idli').kcal, inInclusiveRange(25, 80));
      expect(find('Boiled egg').protein, inInclusiveRange(5, 8));
      expect(find('Whey protein').protein, 24);
    });

    test('search puts staples and your foods first', () {
      final roti = catalog.search('roti');
      expect(roti.first.name, 'Chapati/Roti');
      final dal = catalog.search('dal');
      expect(dal.take(5).any((f) => f.common), isTrue);
      expect(catalog.search('paneer curry').first.name, 'Paneer curry');

      final usage = {catalog.search('soya roti').first.id: 5};
      expect(catalog.search('roti', usage: usage).first.name, 'Soya roti');

      const mine = FoodItem(
        id: 'my:1',
        name: 'My protein lassi',
        unit: 'bottle',
        kcal: 150,
        protein: 15,
      );
      expect(catalog.search('lassi', custom: [mine]).first.id, 'my:1');
      expect(catalog.search('', custom: [mine]).any((f) => f.id == 'my:1'), isTrue);
      expect(catalog.search('zzzz'), isEmpty);
    });
  });
}
