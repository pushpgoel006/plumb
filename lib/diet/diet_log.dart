import 'food_catalog.dart';

enum Meal {
  breakfast('Breakfast'),
  lunch('Lunch'),
  snacks('Snacks'),
  dinner('Dinner');

  const Meal(this.label);
  final String label;

  /// The meal you are most likely logging at [t].
  static Meal at(DateTime t) => switch (t.hour) {
    // Before 4 AM still belongs to the day before (see dietDayOf).
    < 4 => Meal.snacks,
    < 11 => Meal.breakfast,
    < 15 => Meal.lunch,
    < 19 => Meal.snacks,
    _ => Meal.dinner,
  };
}

/// Hour the diet day starts. Food logged after midnight but before this
/// counts toward the day you are still awake in, so a late dinner logged at
/// 1 AM lands on the right day.
const dietDayStartHour = 4;

/// The diet day [t] belongs to (midnight of that calendar day).
DateTime dietDayOf(DateTime t) {
  final s = t.subtract(const Duration(hours: dietDayStartHour));
  return DateTime(s.year, s.month, s.day);
}

/// The diet day containing now.
DateTime dietToday() => dietDayOf(DateTime.now());

/// The times a diet day covers: from 4 AM on [day] to 4 AM the next day.
(DateTime, DateTime) dietDayRange(DateTime day) => (
  DateTime(day.year, day.month, day.day, dietDayStartHour),
  DateTime(day.year, day.month, day.day + 1, dietDayStartHour),
);

/// One food eaten: how much, and the calories and protein it came to.
/// Totals are stored, so the log never changes if the food list does.
class FoodLogEntry {
  const FoodLogEntry({
    this.id,
    required this.at,
    required this.meal,
    required this.foodId,
    required this.name,
    required this.amountText,
    required this.kcal,
    required this.protein,
    this.fat,
    this.carbs,
  });

  final int? id;
  final DateTime at;
  final Meal meal;
  final String foodId;
  final String name;

  /// "2 chapati", "150 g", "1.5 bowl".
  final String amountText;
  final double kcal;
  final double protein;

  /// Grams of fat and carbohydrate; null when not known (older entries).
  final double? fat;
  final double? carbs;

  /// [amount] units of [food], or [grams] of it when it has a weight.
  factory FoodLogEntry.of(
    FoodItem food, {
    required DateTime at,
    required Meal meal,
    double amount = 1,
    double? grams,
  }) {
    final factor = grams != null && food.grams != null ? grams / food.grams! : amount;
    return FoodLogEntry(
      at: at,
      meal: meal,
      foodId: food.id,
      name: food.name,
      amountText: grams != null && food.grams != null
          ? '${_trim(grams)} g'
          : '${_trim(amount)} ${food.unitText.replaceFirst(RegExp(r'^1 '), '')}',
      kcal: food.kcal * factor,
      protein: food.protein * factor,
      fat: food.fat == null ? null : food.fat! * factor,
      carbs: food.carbs == null ? null : food.carbs! * factor,
    );
  }

  /// This entry with fat and carbs worked out from [food] when they are
  /// missing, scaled by the calories eaten.
  FoodLogEntry withMacrosFrom(FoodItem? food) {
    if ((fat != null && carbs != null) || food == null || food.kcal <= 0) return this;
    final factor = kcal / food.kcal;
    return FoodLogEntry(
      id: id,
      at: at,
      meal: meal,
      foodId: foodId,
      name: name,
      amountText: amountText,
      kcal: kcal,
      protein: protein,
      fat: fat ?? (food.fat == null ? null : food.fat! * factor),
      carbs: carbs ?? (food.carbs == null ? null : food.carbs! * factor),
    );
  }

  FoodLogEntry copyWith({Meal? meal, DateTime? at}) => FoodLogEntry(
    id: id,
    at: at ?? this.at,
    meal: meal ?? this.meal,
    foodId: foodId,
    name: name,
    amountText: amountText,
    kcal: kcal,
    protein: protein,
    fat: fat,
    carbs: carbs,
  );
}

String _trim(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

/// A group of foods you eat together, logged in one tap.
class SavedMeal {
  const SavedMeal({this.id, required this.name, required this.items});
  final int? id;
  final String name;
  final List<FoodLogEntry> items;

  double get kcal => items.fold(0, (t, e) => t + e.kcal);
  double get protein => items.fold(0, (t, e) => t + e.protein);
}

/// Calories, protein, fat and carbs over a set of entries.
class Totals {
  const Totals(this.kcal, this.protein, {this.fat = 0, this.carbs = 0});
  final double kcal;
  final double protein;
  final double fat;
  final double carbs;

  static Totals of(Iterable<FoodLogEntry> entries) => Totals(
    entries.fold(0, (t, e) => t + e.kcal),
    entries.fold(0, (t, e) => t + e.protein),
    fat: entries.fold(0, (t, e) => t + (e.fat ?? 0)),
    carbs: entries.fold(0, (t, e) => t + (e.carbs ?? 0)),
  );
}

/// One bodyweight reading.
class WeighIn {
  const WeighIn(this.day, this.kg);

  /// Midnight, local time.
  final DateTime day;
  final double kg;
}

/// Average of the last [days] days' readings up to [until], or null with none.
double? averageWeight(List<WeighIn> weighIns, DateTime until, {int days = 7}) {
  final from = DateTime(until.year, until.month, until.day - (days - 1));
  final end = DateTime(until.year, until.month, until.day + 1);
  final inRange = [
    for (final w in weighIns)
      if (!w.day.isBefore(from) && w.day.isBefore(end)) w.kg,
  ];
  if (inRange.isEmpty) return null;
  return inRange.reduce((a, b) => a + b) / inRange.length;
}
