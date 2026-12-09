import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum DietGoal {
  lose('Lose fat', 'Eat a little less than you burn, with plenty of protein.'),
  maintain('Maintain', 'Eat what you burn and keep your muscle.'),
  gain('Build muscle', 'Eat a little more than you burn to build muscle.');

  const DietGoal(this.label, this.description);
  final String label;
  final String description;
}

enum Sex { male, female }

enum Activity {
  sedentary('Mostly sitting', 1.2),
  light('Light: training 1 to 3 days a week', 1.375),
  moderate('Moderate: training 3 to 5 days a week', 1.55),
  active('Active: training 6 to 7 days a week', 1.725);

  const Activity(this.label, this.factor);
  final String label;
  final double factor;
}

/// What the targets are worked out from, set once on the Diet tab.
class DietProfile {
  const DietProfile({
    required this.goal,
    required this.sex,
    required this.age,
    required this.heightCm,
    required this.weightKg,
    required this.activity,
    this.calorieOverride,
    this.proteinOverride,
  });

  final DietGoal goal;
  final Sex sex;
  final int age;
  final double heightCm;
  final double weightKg;
  final Activity activity;

  /// Set when the user typed their own targets.
  final int? calorieOverride;
  final int? proteinOverride;

  DietProfile copyWith({
    DietGoal? goal,
    double? weightKg,
    int? calorieOverride,
    int? proteinOverride,
    bool clearOverrides = false,
  }) => DietProfile(
    goal: goal ?? this.goal,
    sex: sex,
    age: age,
    heightCm: heightCm,
    weightKg: weightKg ?? this.weightKg,
    activity: activity,
    calorieOverride: clearOverrides ? null : calorieOverride ?? this.calorieOverride,
    proteinOverride: clearOverrides ? null : proteinOverride ?? this.proteinOverride,
  );

  Map<String, Object?> toJson() => {
    'goal': goal.name,
    'sex': sex.name,
    'age': age,
    'height_cm': heightCm,
    'weight_kg': weightKg,
    'activity': activity.name,
    'calories': calorieOverride,
    'protein': proteinOverride,
  };

  static DietProfile? fromJson(Map<String, Object?> j) {
    try {
      return DietProfile(
        goal: DietGoal.values.byName(j['goal']! as String),
        sex: Sex.values.byName(j['sex']! as String),
        age: (j['age']! as num).toInt(),
        heightCm: (j['height_cm']! as num).toDouble(),
        weightKg: (j['weight_kg']! as num).toDouble(),
        activity: Activity.values.byName(j['activity']! as String),
        calorieOverride: (j['calories'] as num?)?.toInt(),
        proteinOverride: (j['protein'] as num?)?.toInt(),
      );
    } on Object {
      return null;
    }
  }
}

/// Daily calories and protein for a profile.
///
/// Calories: resting burn by the Mifflin-St Jeor equation, times the activity
/// factor, then 20% less to lose fat or 10% more to build muscle; rounded to
/// 10. Protein: 2.0 g per kg of bodyweight when losing fat (to keep muscle),
/// 1.8 when building, 1.6 to maintain; rounded to 5. Either can be overridden.
class DietTargets {
  const DietTargets({
    required this.calories,
    required this.protein,
    required this.maintenance,
    this.fat = 0,
    this.carbs = 0,
  });

  final int calories;
  final int protein;

  /// Grams a day: fat at a quarter of calories, carbs the calories left
  /// after protein and fat. Rounded to 5.
  final int fat;
  final int carbs;

  /// Calories that keep weight steady, for reference.
  final int maintenance;

  static double restingBurn(DietProfile p) =>
      10 * p.weightKg + 6.25 * p.heightCm - 5 * p.age + (p.sex == Sex.male ? 5 : -161);

  static double proteinPerKg(DietGoal g) => switch (g) {
    DietGoal.lose => 2.0,
    DietGoal.maintain => 1.6,
    DietGoal.gain => 1.8,
  };

  static DietTargets of(DietProfile p) {
    final maintenance = restingBurn(p) * p.activity.factor;
    final adjusted = switch (p.goal) {
      DietGoal.lose => maintenance * 0.8,
      DietGoal.maintain => maintenance,
      DietGoal.gain => maintenance * 1.1,
    };
    final calories = p.calorieOverride ?? (adjusted / 10).round() * 10;
    final protein = p.proteinOverride ?? (p.weightKg * proteinPerKg(p.goal) / 5).round() * 5;
    final fat = (calories * 0.25 / 9 / 5).round() * 5;
    final carbs = (((calories - protein * 4 - fat * 9) / 4).clamp(0, 2000) / 5).round() * 5;
    return DietTargets(
      calories: calories,
      protein: protein,
      maintenance: (maintenance / 10).round() * 10,
      fat: fat,
      carbs: carbs,
    );
  }
}

const _prefsKey = 'diet_profile';

/// The saved profile, or null before setup. Pages listen to it.
final dietProfile = ValueNotifier<DietProfile?>(null);

Future<void> loadDietProfile() async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString(_prefsKey);
  if (raw == null) return;
  try {
    dietProfile.value = DietProfile.fromJson(jsonDecode(raw) as Map<String, Object?>);
  } on FormatException {
    dietProfile.value = null;
  }
}

Future<void> saveDietProfile(DietProfile p) async {
  dietProfile.value = p;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_prefsKey, jsonEncode(p.toJson()));
}
