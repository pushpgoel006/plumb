import 'diet_log.dart';
import 'food_catalog.dart';
import 'targets.dart';

/// Weight change per week each goal aims for, in kg.
double expectedWeeklyChange(DietGoal goal) => switch (goal) {
  DietGoal.lose => -0.5,
  DietGoal.maintain => 0,
  DietGoal.gain => 0.25,
};

/// A suggested change to the daily calorie target, from the weight trend.
class CalorieAdjustment {
  const CalorieAdjustment({
    required this.change,
    required this.newTarget,
    required this.weeklyChangeKg,
    required this.message,
  });

  /// kcal per day to add (positive) or remove (negative).
  final int change;
  final int newTarget;

  /// How fast weight actually moved, kg per week.
  final double weeklyChangeKg;
  final String message;
}

/// Compares the last 7 days' average weight with the 7 days two weeks before.
/// If weight is moving slower or faster than the goal wants, suggests a new
/// calorie target: about 7,700 kcal per kg, so each 0.1 kg a week is about
/// 110 kcal a day. Nothing is suggested without at least three weigh-ins in
/// each week, or when the difference is under 100 kcal.
CalorieAdjustment? suggestCalorieAdjustment(
  DietProfile profile,
  List<WeighIn> weighIns,
  DateTime today,
) {
  int readings(DateTime until) {
    final from = DateTime(until.year, until.month, until.day - 6);
    return weighIns.where((w) => !w.day.isBefore(from) && !w.day.isAfter(until)).length;
  }

  final before = today.subtract(const Duration(days: 14));
  if (readings(today) < 3 || readings(before) < 3) return null;
  final now = averageWeight(weighIns, today)!;
  final then = averageWeight(weighIns, before)!;
  final weekly = (now - then) / 2;
  final expected = expectedWeeklyChange(profile.goal);
  final gap = weekly - expected;
  var change = (-gap * 1100 / 50).round() * 50;
  change = change.clamp(-300, 300);
  if (change.abs() < 100) return null;

  final target = DietTargets.of(profile).calories;
  final moving = weekly.abs() < 0.1
      ? 'Your weight has held steady for two weeks'
      : 'You are ${weekly > 0 ? 'gaining' : 'losing'} about '
            '${weekly.abs().toStringAsFixed(1)} kg a week';
  final aim = switch (profile.goal) {
    DietGoal.lose => 'losing about 0.5 kg a week',
    DietGoal.maintain => 'holding steady',
    DietGoal.gain => 'gaining about 0.25 kg a week',
  };
  return CalorieAdjustment(
    change: change,
    newTarget: target + change,
    weeklyChangeKg: weekly,
    message:
        '$moving; your goal means $aim. Try ${target + change} kcal a day '
        '(${change > 0 ? '+' : ''}$change).',
  );
}

/// One way to close the protein gap: an amount of a food you eat.
class ProteinIdea {
  const ProteinIdea(this.food, this.amount);
  final FoodItem food;

  /// Servings of [food].
  final double amount;

  double get protein => food.protein * amount;
  double get kcal => food.kcal * amount;

  /// "1.5 scoop whey protein".
  String get text =>
      '${amount == amount.roundToDouble() ? amount.round() : amount} '
      '${food.unitText.replaceFirst(RegExp(r'^1 '), '')} ${food.name.toLowerCase()}';
}

/// Up to [count] high-protein foods, with the amount of each that would close
/// [proteinLeft] grams on its own (half servings, at most three). Foods you
/// log most come first; only foods with at least 5 g protein per serving and
/// 7 g per 100 kcal count as protein foods.
List<ProteinIdea> proteinIdeas(
  double proteinLeft,
  List<FoodItem> candidates, {
  Map<String, int> usage = const {},
  int count = 3,
}) {
  if (proteinLeft < 8) return const [];
  final good =
      [
        for (final f in candidates)
          if (f.protein >= 5 && f.kcal > 0 && f.protein / f.kcal >= 0.07) f,
      ]..sort((a, b) {
        final byUse = (usage[b.id] ?? 0).compareTo(usage[a.id] ?? 0);
        return byUse != 0 ? byUse : (b.protein / b.kcal).compareTo(a.protein / a.kcal);
      });
  final seen = <String>{};
  return [
    for (final f in good)
      if (seen.add(f.name.toLowerCase().split(',').first))
        ProteinIdea(f, ((proteinLeft / f.protein) * 2).ceil().clamp(1, 6) / 2),
  ].take(count).toList();
}
