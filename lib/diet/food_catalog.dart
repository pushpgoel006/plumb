import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// Where a food's numbers come from.
enum FoodSource {
  indian('Indian Nutrient Databank'),
  usda('USDA FoodData Central'),
  typical('Typical values, check your pack'),
  yours('Added by you');

  const FoodSource(this.label);
  final String label;
}

/// One food you can log: calories and protein for one [unit].
class FoodItem {
  const FoodItem({
    required this.id,
    required this.name,
    required this.unit,
    required this.kcal,
    required this.protein,
    this.grams,
    this.common = false,
    this.fat,
    this.carbs,
  });

  /// "in:ASC001", "us:173424" (SR Legacy), "fn:2705390" (FNDDS),
  /// "ty:whey_protein", "my:12".
  final String id;
  final String name;

  /// "chapati", "bowl", "large", "100 g".
  final String unit;
  final double kcal;
  final double protein;

  /// Fat and carbohydrate in grams for one unit; null for foods added before
  /// they were tracked.
  final double? fat;
  final double? carbs;

  /// Weight of one unit, when known; lets the food be logged in grams.
  final double? grams;

  /// A staple most people eat; ranks first in search.
  final bool common;

  FoodSource get source => switch (id.substring(0, 2)) {
    'in' => FoodSource.indian,
    'us' || 'fn' => FoodSource.usda,
    'ty' => FoodSource.typical,
    _ => FoodSource.yours,
  };

  /// Indian dishes are logged by serving only: their recipe weights include
  /// cooking water, so per-gram numbers would be wrong.
  bool get byGrams => grams != null;

  /// "1 chapati", "1 bowl", "2 tbsp"; units that already start with a number
  /// ("100 g", "2 tbsp") are shown as they are.
  String get unitText {
    final u = cleanUnit(unit);
    return RegExp(r'^\d').hasMatch(u) ? u : '1 $u';
  }

  /// "P 1 · C 27 · F 0" per unit, or just the protein when carbs and fat are
  /// not known.
  String get macroText => macros(protein, carbs, fat);

  factory FoodItem.fromJson(Map<String, Object?> j) => FoodItem(
    id: j['i']! as String,
    name: j['n']! as String,
    unit: j['u']! as String,
    kcal: (j['k']! as num).toDouble(),
    protein: (j['p']! as num).toDouble(),
    grams: (j['g'] as num?)?.toDouble(),
    common: j['c'] == 1,
    fat: (j['f'] as num?)?.toDouble(),
    carbs: (j['cb'] as num?)?.toDouble(),
  );
}

/// The built-in food list (Indian Nutrient Databank, USDA FoodData Central and
/// a few typical-value staples), plus foods you add yourself.
class FoodCatalog {
  FoodCatalog(this.builtIn);

  final List<FoodItem> builtIn;

  static FoodCatalog? _cached;

  static Future<FoodCatalog> load() async {
    final cached = _cached;
    if (cached != null) return cached;
    final raw = jsonDecode(await rootBundle.loadString('assets/food/foods.json')) as Map;
    final foods = [
      for (final f in raw['foods'] as List) FoodItem.fromJson(Map<String, Object?>.from(f as Map)),
    ];
    return _cached = FoodCatalog(foods);
  }

  /// Foods matching [query], best first: ones you log often, then names that
  /// start with the query, then staples, then the rest. An empty query lists
  /// your foods and the staples. [usage] counts how often each id was logged;
  /// [custom] are your own foods.
  List<FoodItem> search(
    String query, {
    Map<String, int> usage = const {},
    List<FoodItem> custom = const [],
    int limit = 60,
  }) {
    final q = query.trim().toLowerCase();
    final all = [...custom, ...builtIn];
    final words = q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final matches = [
      for (final f in all)
        if (words.isEmpty
            ? (usage.containsKey(f.id) || f.common || f.source == FoodSource.yours)
            : words.every((w) => f.name.toLowerCase().contains(w)))
          f,
    ];
    int score(FoodItem f) {
      final name = f.name.toLowerCase();
      var s = 0;
      s += (usage[f.id] ?? 0) * 100;
      if (f.source == FoodSource.yours) s += 60;
      if (q.isNotEmpty && name.startsWith(q)) s += 40;
      if (q.isNotEmpty && RegExp('\\b${RegExp.escape(words.first)}').hasMatch(name)) s += 15;
      if (f.common) s += 30;
      // Shorter names are usually the plain version ("Poha" before "Poha cutlet").
      s -= name.length ~/ 12;
      return s;
    }

    matches.sort((a, b) {
      final byScore = score(b).compareTo(score(a));
      return byScore != 0 ? byScore : a.name.compareTo(b.name);
    });
    return matches.take(limit).toList();
  }
}

/// A unit without database leftovers: 'medium (7" to 7-7/8" long)' becomes
/// "medium", "oz (23 whole kernels)" becomes "oz"; "1 scoop (30 g)" stays.
String cleanUnit(String unit) {
  // Brackets that only give a weight ("1 scoop (30 g)") are worth keeping.
  final u = unit
      .replaceAllMapped(
        RegExp(r'\s*\(([^)]*)\)'),
        (m) => RegExp(r'^\d+(\.\d+)?\s*(g|ml)$').hasMatch(m[1]!.trim()) ? ' (${m[1]!.trim()})' : '',
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return u.isEmpty ? unit.trim() : u;
}

/// "P 21 · C 40 · F 9" in grams; protein alone ("21 g protein") when carbs
/// and fat are unknown.
String macros(double protein, double? carbs, double? fat) {
  String g(double v) =>
      v >= 10 ? '${v.round()}' : (v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1));
  if (carbs == null && fat == null) return '${g(protein)} g protein';
  return 'P ${g(protein)} · C ${g(carbs ?? 0)} · F ${g(fat ?? 0)}';
}
