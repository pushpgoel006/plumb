import 'package:flutter_test/flutter_test.dart';
import 'package:deep_vision/diet/open_food_facts.dart';

void main() {
  test('parses a product with serving size', () {
    final f = ScannedFood.fromJson({
      'status': 1,
      'product': {
        'product_name': 'High Protein Lassi',
        'brands': 'Amul, Gujarat',
        'serving_size': '200 ml',
        'serving_quantity': 200,
        'nutriments': {'energy-kcal_100g': 60, 'proteins_100g': 7.5},
      },
    })!;
    expect(f.name, 'Amul High Protein Lassi');
    expect(f.kcal100, 60);
    expect(f.protein100, 7.5);
    expect(f.servingGrams, 200);
  });

  test('falls back to kJ and rejects missing products', () {
    final f = ScannedFood.fromJson({
      'status': 1,
      'product': {
        'product_name': 'Oats',
        'nutriments': {'energy_100g': 1569, 'proteins_100g': '13'},
      },
    })!;
    expect(f.kcal100, closeTo(375, 1));
    expect(f.protein100, 13);
    expect(f.servingGrams, isNull);
    expect(ScannedFood.fromJson({'status': 0}), isNull);
  });

  test('a brand already in the name is not repeated', () {
    final f = ScannedFood.fromJson({
      'status': 1,
      'product': {
        'product_name': 'RiteBite Max Protein Bar',
        'brands': 'RiteBite',
        'nutriments': {'energy-kcal_100g': 430, 'proteins_100g': 30},
      },
    })!;
    expect(f.name, 'RiteBite Max Protein Bar');
  });
}
