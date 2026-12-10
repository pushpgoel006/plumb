import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// A packaged food found by barcode on Open Food Facts (openfoodfacts.org,
/// a free, open database). Values per 100 g and, when the pack says, per
/// serving.
class ScannedFood {
  const ScannedFood({
    required this.name,
    required this.kcal100,
    required this.protein100,
    this.fat100,
    this.carbs100,
    this.servingGrams,
    this.servingText,
  });

  final String name;
  final double kcal100;
  final double protein100;
  final double? fat100;
  final double? carbs100;
  final double? servingGrams;
  final String? servingText;

  /// Parses an Open Food Facts product response; null when the product is
  /// missing or has no calories.
  static ScannedFood? fromJson(Map<String, Object?> json) {
    if (json['status'] != 1 || json['product'] is! Map) return null;
    final p = Map<String, Object?>.from(json['product']! as Map);
    final n = p['nutriments'] is Map
        ? Map<String, Object?>.from(p['nutriments']! as Map)
        : const {};
    double? num_(Object? v) => v is num ? v.toDouble() : double.tryParse('$v');
    var kcal = num_(n['energy-kcal_100g']);
    final kj = num_(n['energy_100g']);
    if (kcal == null && kj != null) kcal = kj / 4.184;
    final protein = num_(n['proteins_100g']) ?? 0;
    if (kcal == null || kcal <= 0) return null;
    final product = p['product_name'] is String ? (p['product_name']! as String).trim() : '';
    final brand = p['brands'] is String ? (p['brands']! as String).split(',').first.trim() : '';
    // Many names already start with the brand ("RiteBite Max Protein…").
    final name = brand.isEmpty || product.toLowerCase().startsWith(brand.toLowerCase())
        ? product
        : product.isEmpty
        ? brand
        : '$brand $product';
    final serving = num_(p['serving_quantity']);
    return ScannedFood(
      name: name.isEmpty ? 'Scanned food' : name,
      kcal100: kcal,
      protein100: protein,
      fat100: num_(n['fat_100g']),
      carbs100: num_(n['carbohydrates_100g']),
      servingGrams: serving != null && serving > 0 ? serving : null,
      servingText: p['serving_size'] is String && (p['serving_size']! as String).trim().isNotEmpty
          ? (p['serving_size']! as String).trim()
          : null,
    );
  }
}

class FoodLookupFailed implements Exception {
  const FoodLookupFailed(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Looks a barcode up on Open Food Facts. Only the barcode is sent. Returns
/// null when the product isn't in the database.
Future<ScannedFood?> lookUpBarcode(String code, {http.Client? client}) async {
  final c = client ?? http.Client();
  final uri = Uri.https('world.openfoodfacts.org', '/api/v2/product/$code.json', {
    'fields': 'product_name,brands,nutriments,serving_size,serving_quantity',
  });
  final http.Response r;
  try {
    r = await c
        .get(uri, headers: {'User-Agent': 'Plumb/1.0 (personal fitness app)'})
        .timeout(const Duration(seconds: 12));
  } on TimeoutException {
    throw const FoodLookupFailed('Open Food Facts took too long. Check your internet.');
  } catch (_) {
    throw const FoodLookupFailed('Could not reach Open Food Facts. Check your internet.');
  }
  if (r.statusCode == 404) return null;
  if (r.statusCode != 200) {
    throw FoodLookupFailed('Open Food Facts answered with error ${r.statusCode}.');
  }
  return ScannedFood.fromJson(jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, Object?>);
}

/// Packaged foods matching [query] on Open Food Facts, for brands the food
/// list doesn't have (Amul, Haldiram's, MTR…). Only the search words are sent.
Future<List<ScannedFood>> searchOpenFoodFacts(String query, {http.Client? client}) async {
  final c = client ?? http.Client();
  final uri = Uri.https('world.openfoodfacts.org', '/cgi/search.pl', {
    'search_terms': query,
    'search_simple': '1',
    'action': 'process',
    'json': '1',
    'page_size': '15',
    'fields': 'product_name,brands,nutriments,serving_size,serving_quantity',
  });
  final http.Response r;
  try {
    r = await c
        .get(uri, headers: {'User-Agent': 'Plumb/1.0 (personal fitness app)'})
        .timeout(const Duration(seconds: 15));
  } on TimeoutException {
    throw const FoodLookupFailed('Open Food Facts took too long. Check your internet.');
  } catch (_) {
    throw const FoodLookupFailed('Could not reach Open Food Facts. Check your internet.');
  }
  if (r.statusCode != 200) {
    throw FoodLookupFailed('Open Food Facts answered with error ${r.statusCode}.');
  }
  final products = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['products'];
  if (products is! List) return const [];
  return [
    for (final p in products)
      if (p is Map) ?ScannedFood.fromJson({'status': 1, 'product': p}),
  ];
}
