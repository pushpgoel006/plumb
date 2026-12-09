import '../diet/food_catalog.dart';
import 'coach_ai.dart';

/// One food picked out of a described meal and matched to the food list.
class MealGuess {
  MealGuess({required this.said, required this.food, required this.amount, this.grams = false});

  /// What the user called it: "rotis".
  final String said;
  final FoodItem food;

  /// How many of [food]'s unit, or grams when [grams].
  double amount;
  final bool grams;

  double get kcal =>
      grams && food.grams != null ? food.kcal * amount / food.grams! : food.kcal * amount;
  double get protein =>
      grams && food.grams != null ? food.protein * amount / food.grams! : food.protein * amount;
}

/// The foods in a described meal ("2 rotis, a bowl of dal and some curd").
/// The AI only splits the words into foods and amounts; calories and protein
/// always come from the food list, never from the AI. [notFound] are words
/// that matched nothing.
class MealParse {
  const MealParse(this.items, this.notFound);
  final List<MealGuess> items;
  final List<String> notFound;
}

Future<MealParse> parseMeal(
  String described,
  FoodCatalog catalog, {
  Map<String, int> usage = const {},
  List<FoodItem> custom = const [],
  CoachAi? ai,
}) async {
  final text = await (ai ?? CoachAi()).complete(
    fast: true,
    json: true,
    temperature: 0,
    system:
        'You split a described meal into foods. Reply with JSON only: {"items":[{"said":string,'
        '"search":string,"quantity":number,"unit":string or null}]}.\n'
        'said: the words used ("rotis"). search: a short plain name to look the food up in an '
        'Indian and international food list, singular, no brand or amounts ("chapati", '
        '"dal", "curd", "paneer butter masala", "banana", "whey protein", "egg"). quantity: '
        'how many; "a", "one" and no number are 1, "half" is 0.5. unit: one of piece, bowl, '
        'cup, glass, plate, scoop, slice, tbsp, tsp, g, ml, or null if none was said. '
        'Only include foods and drinks that were said; never add any.',
    prompt: described,
  );
  final list = firstJsonObject(text)?['items'];
  if (list is! List) return const MealParse([], []);
  final items = <MealGuess>[];
  final notFound = <String>[];
  for (final raw in list) {
    if (raw is! Map) continue;
    final said = '${raw['said'] ?? raw['search'] ?? ''}'.trim();
    final search = '${raw['search'] ?? said}'.trim();
    final quantity = raw['quantity'] is num ? (raw['quantity'] as num).toDouble() : 1.0;
    final unit = raw['unit'] is String ? (raw['unit'] as String).toLowerCase() : null;
    final food = _find(catalog, search, said, usage, custom);
    if (food == null) {
      if (said.isNotEmpty) notFound.add(said);
      continue;
    }
    items.add(_amount(said, food, quantity <= 0 ? 1 : quantity, unit));
  }
  return MealParse(items, notFound);
}

FoodItem? _find(
  FoodCatalog catalog,
  String search,
  String said,
  Map<String, int> usage,
  List<FoodItem> custom,
) {
  for (final q in [search, said, ...search.split(' ').where((w) => w.length > 3)]) {
    if (q.isEmpty) continue;
    final hits = catalog.search(q, usage: usage, custom: custom, limit: 1);
    if (hits.isNotEmpty) return hits.first;
  }
  return null;
}

/// Grams and millilitres go by weight when the food knows its weight;
/// otherwise the quantity counts the food's own unit (2 chapatis, 1 bowl).
MealGuess _amount(String said, FoodItem food, double quantity, String? unit) {
  final byWeight = unit == 'g' || unit == 'ml';
  if (byWeight && food.grams != null) {
    return MealGuess(said: said, food: food, amount: quantity, grams: true);
  }
  if (byWeight && food.unit.contains('100')) {
    return MealGuess(said: said, food: food, amount: quantity / 100);
  }
  return MealGuess(said: said, food: food, amount: byWeight ? 1 : quantity);
}
