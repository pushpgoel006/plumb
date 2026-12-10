import 'dart:convert';

import '../diet/food_catalog.dart';
import 'coach_ai.dart';

/// One food picked out of a described meal and matched to the food list.
class MealGuess {
  MealGuess({
    required this.said,
    required this.food,
    required this.amount,
    this.grams = false,
    this.candidates = const [],
  });

  /// What the user called it: "rotis".
  final String said;
  FoodItem food;

  /// How many of [food]'s unit, or grams when [grams].
  double amount;
  bool grams;

  /// Other foods it could be, best first, to swap to.
  final List<FoodItem> candidates;

  double get _factor => grams && food.grams != null ? amount / food.grams! : amount;
  double get kcal => food.kcal * _factor;
  double get protein => food.protein * _factor;
  double? get carbs => food.carbs == null ? null : food.carbs! * _factor;
  double? get fat => food.fat == null ? null : food.fat! * _factor;

  /// Switches to [other]; the amount carries over by weight when both foods
  /// know their weight, otherwise it becomes one of the new unit.
  void swapTo(FoodItem other) {
    final weight = grams
        ? amount
        : food.grams == null
        ? null
        : amount * food.grams!;
    food = other;
    if (weight != null && other.grams != null) {
      grams = true;
      amount = weight;
    } else {
      grams = false;
      amount = 1;
    }
  }
}

/// The foods in a described meal ("2 rotis, a bowl of dal and some curd").
/// The AI only splits the words into foods and picks among foods found in
/// the list; calories and nutrients always come from the food list. [notFound]
/// are words that matched nothing.
class MealParse {
  const MealParse(this.items, this.notFound);
  final List<MealGuess> items;
  final List<String> notFound;
}

/// How many foods to offer the AI (and the swap list) per item.
const _candidates = 6;

Future<MealParse> parseMeal(
  String described,
  FoodCatalog catalog, {
  Map<String, int> usage = const {},
  List<FoodItem> custom = const [],
  CoachAi? ai,
}) async {
  final coach = ai ?? CoachAi();
  // 1. Split the meal into items.
  final text = await coach.complete(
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

  final wanted = <({String said, double quantity, String? unit, List<FoodItem> options})>[];
  final notFound = <String>[];
  for (final raw in list) {
    if (raw is! Map) continue;
    final said = '${raw['said'] ?? raw['search'] ?? ''}'.trim();
    final search = '${raw['search'] ?? said}'.trim();
    final quantity = raw['quantity'] is num ? (raw['quantity'] as num).toDouble() : 1.0;
    final unit = raw['unit'] is String ? (raw['unit'] as String).toLowerCase() : null;
    final options = _find(catalog, search, said, usage, custom);
    if (options.isEmpty) {
      if (said.isNotEmpty) notFound.add(said);
      continue;
    }
    wanted.add((said: said, quantity: quantity <= 0 ? 1 : quantity, unit: unit, options: options));
  }
  if (wanted.isEmpty) return MealParse(<MealGuess>[], notFound);

  // 2. Let the AI choose among the foods found and convert the amount.
  final picks = await _pick(coach, wanted);
  final items = <MealGuess>[];
  for (final (i, w) in wanted.indexed) {
    final p = picks[i];
    final food = p == null ? w.options.first : w.options[p.choice.clamp(0, w.options.length - 1)];
    final guess = p == null
        ? _amount(w.said, food, w.quantity, w.unit)
        : (p.grams != null && food.grams != null
              ? MealGuess(said: w.said, food: food, amount: p.grams!, grams: true)
              : MealGuess(said: w.said, food: food, amount: p.amount ?? w.quantity));
    items.add(
      MealGuess(
        said: guess.said,
        food: guess.food,
        amount: guess.amount <= 0 ? 1 : guess.amount,
        grams: guess.grams,
        candidates: w.options,
      ),
    );
  }
  return MealParse(items, notFound);
}

/// The AI's choice for each item: which candidate, and the amount in that
/// food's unit or in grams. Null entries fall back to the first candidate.
Future<List<({int choice, double? amount, double? grams})?>> _pick(
  CoachAi coach,
  List<({String said, double quantity, String? unit, List<FoodItem> options})> wanted,
) async {
  final none = List<({int choice, double? amount, double? grams})?>.filled(wanted.length, null);
  try {
    final text = await coach.complete(
      fast: true,
      json: true,
      temperature: 0,
      system:
          'For each eaten item, pick the food from its candidates that best matches what was '
          'said, and give the amount. Reply with JSON only: {"picks":[{"i":int,"c":int,'
          '"amount":number or null,"grams":number or null}]}. c is the candidate index. '
          'amount counts the candidate\'s own unit (2 rotis = 2 when the unit is chapati). '
          'Use grams instead when the item was said in g, ml or a unit that differs from the '
          'candidate\'s and the candidate has grams (1 cup of rice is about 160 g, a bowl is '
          'about 150 g, a glass 250 ml). Prefer plain, everyday versions over fancy ones.',
      prompt: const JsonEncoder.withIndent(' ').convert([
        for (final (i, w) in wanted.indexed)
          {
            'i': i,
            'said': w.said,
            'quantity': w.quantity,
            'unit': w.unit,
            'candidates': [
              for (final (c, f) in w.options.indexed)
                {'c': c, 'name': f.name, 'unit': cleanUnit(f.unit), 'grams': ?f.grams},
            ],
          },
      ]),
    );
    final picks = firstJsonObject(text)?['picks'];
    if (picks is! List) return none;
    final out = [...none];
    for (final p in picks) {
      if (p is! Map || p['i'] is! num || p['c'] is! num) continue;
      final i = (p['i'] as num).toInt();
      if (i < 0 || i >= out.length) continue;
      out[i] = (
        choice: (p['c'] as num).toInt(),
        amount: p['amount'] is num && (p['amount'] as num) > 0
            ? (p['amount'] as num).toDouble()
            : null,
        grams: p['grams'] is num && (p['grams'] as num) > 0 ? (p['grams'] as num).toDouble() : null,
      );
    }
    return out;
  } catch (_) {
    return none;
  }
}

List<FoodItem> _find(
  FoodCatalog catalog,
  String search,
  String said,
  Map<String, int> usage,
  List<FoodItem> custom,
) {
  final found = <String, FoodItem>{};
  for (final q in [search, said, ...search.split(' ').where((w) => w.length > 3)]) {
    if (q.isEmpty) continue;
    for (final f in catalog.search(q, usage: usage, custom: custom, limit: _candidates)) {
      found.putIfAbsent(f.id, () => f);
    }
    if (found.length >= _candidates) break;
  }
  return found.values.take(_candidates).toList();
}

/// Without the AI's pick: grams and millilitres go by weight when the food
/// knows its weight; otherwise the quantity counts the food's own unit.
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
