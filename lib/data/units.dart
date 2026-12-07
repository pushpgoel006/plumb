import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Weight unit for display and typing. Everything is stored in kilograms;
/// only what the user sees and types is converted.
enum WeightUnit {
  kg('kg'),
  lb('lb');

  const WeightUnit(this.label);
  final String label;
}

const _kgPerLb = 0.45359237;
const _prefsKey = 'weight_unit';

/// The current unit. The app rebuilds when it changes.
final weightUnit = ValueNotifier<WeightUnit>(WeightUnit.kg);

/// Loads the saved unit. Call once at startup.
Future<void> loadWeightUnit() async {
  final prefs = await SharedPreferences.getInstance();
  weightUnit.value = prefs.getString(_prefsKey) == 'lb' ? WeightUnit.lb : WeightUnit.kg;
}

Future<void> setWeightUnit(WeightUnit unit) async {
  weightUnit.value = unit;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_prefsKey, unit.name);
}

/// Kilograms in the current unit.
double toDisplayWeight(double kg, [WeightUnit? unit]) =>
    (unit ?? weightUnit.value) == WeightUnit.lb ? kg / _kgPerLb : kg;

/// A typed value in the current unit, back to kilograms.
double fromDisplayWeight(double value, [WeightUnit? unit]) =>
    (unit ?? weightUnit.value) == WeightUnit.lb ? value * _kgPerLb : value;

/// The number alone, tidy: "60", "62.5", "132.3".
String weightNumber(double kg, [WeightUnit? unit]) {
  final u = unit ?? weightUnit.value;
  var v = toDisplayWeight(kg, u);
  // Kilograms to the nearest 0.25 (plates), pounds to the nearest 0.5.
  v = u == WeightUnit.kg ? (v * 4).round() / 4 : (v * 2).round() / 2;
  if (v == v.roundToDouble()) return v.toStringAsFixed(0);
  final s = v.toStringAsFixed(2);
  return s.endsWith('0') ? s.substring(0, s.length - 1) : s;
}

/// "60 kg" or "132.5 lb".
String formatWeight(double kg, [WeightUnit? unit]) =>
    '${weightNumber(kg, unit)} ${(unit ?? weightUnit.value).label}';

/// A change in weight with a sign: "+5 kg", "-2.5 lb".
String formatWeightChange(double kg, [WeightUnit? unit]) {
  final sign = kg > 0 ? '+' : (kg < 0 ? '-' : '');
  return '$sign${formatWeight(kg.abs(), unit)}';
}
