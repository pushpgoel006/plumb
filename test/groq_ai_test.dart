import 'dart:convert';

import 'package:deep_vision/ai/ai_settings.dart';
import 'package:deep_vision/ai/coach_ai.dart';
import 'package:deep_vision/ai/meal_parser.dart';
import 'package:deep_vision/ai/voice.dart';
import 'package:deep_vision/diet/food_catalog.dart';
import 'package:deep_vision/gym/gym_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A fake Groq that answers every chat request with [content], and records
/// what was asked.
CoachAi fakeGroq(String content, {List<Map<String, dynamic>>? requests, int status = 200}) {
  return CoachAi(
    client: MockClient((r) async {
      requests?.add(jsonDecode(r.body) as Map<String, dynamic>);
      expect(r.url.toString(), '$groqBase/chat/completions');
      expect(r.headers['Authorization'], 'Bearer test-key');
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': content},
            },
          ],
        }),
        status,
      );
    }),
  );
}

void main() {
  setUp(() => groqKey.value = 'test-key');
  tearDown(() => groqKey.value = null);

  test('chat goes to Groq with the big model; quick jobs use the small one', () async {
    final asked = <Map<String, dynamic>>[];
    final ai = fakeGroq('ok', requests: asked);
    await ai.complete(system: 's', prompt: 'p');
    await ai.complete(system: 's', prompt: 'p', fast: true, json: true);
    expect(asked[0]['model'], groqSmartModel);
    expect(asked[1]['model'], groqFastModel);
    expect(asked[1]['response_format'], {'type': 'json_object'});
  });

  test('a rejected key and the rate limit read clearly', () async {
    expect(
      () => fakeGroq('', status: 401).complete(system: 's', prompt: 'p'),
      throwsA(isA<CoachUnavailable>().having((e) => e.message, 'message', contains('API key'))),
    );
    expect(
      () => fakeGroq('', status: 429).complete(system: 's', prompt: 'p'),
      throwsA(isA<CoachUnavailable>().having((e) => e.message, 'message', contains('limit'))),
    );
  });

  test('spoken sets become sets, with drops and pounds converted', () async {
    final ai = fakeGroq(
      'Here you go: {"sets":[{"weight":80,"unit":null,"reps":8,"drop":false},'
      '{"weight":110,"unit":"lb","reps":10,"drop":false},'
      '{"weight":50,"unit":"kg","reps":12,"drop":true}]}',
    );
    final sets = await parseSpokenSets('80 for 8…', gymExerciseById('bench_press')!, ai: ai);
    expect(sets, hasLength(3));
    expect(sets[0].weightKg, 80);
    expect(sets[1].weightKg, closeTo(49.9, 0.1));
    expect(sets[2].drop, isTrue);
  });

  test('a described meal is matched to the food list; numbers come from the list', () async {
    final catalog = FoodCatalog(const [
      FoodItem(
        id: 'ty:chapati',
        name: 'Chapati',
        unit: 'chapati',
        kcal: 120,
        protein: 3.5,
        grams: 40,
      ),
      FoodItem(id: 'ty:curd', name: 'Curd', unit: 'bowl', kcal: 100, protein: 6, grams: 150),
    ]);
    final ai = fakeGroq(
      '{"items":[{"said":"rotis","search":"chapati","quantity":2,"unit":"piece"},'
      '{"said":"curd","search":"curd","quantity":200,"unit":"g"},'
      '{"said":"unicorn steak","search":"unicorn steak","quantity":1,"unit":null}]}',
    );
    final parse = await parseMeal('2 rotis, 200 g curd and unicorn steak', catalog, ai: ai);
    expect(parse.items.map((i) => i.food.name), ['Chapati', 'Curd']);
    expect(parse.items[0].kcal, 240);
    expect(parse.items[1].grams, isTrue);
    expect(parse.items[1].protein, closeTo(8, 0.01));
    expect(parse.notFound, ['unicorn steak']);
  });

  test('JSON is found even when wrapped in prose', () {
    expect(firstJsonObject('Sure! {"a":1} done'), {'a': 1});
    expect(firstJsonObject('no json here'), isNull);
  });

  test('the key is shown masked', () {
    expect(maskedKey('gsk_abcdefghijklmnop1234'), 'gsk_…1234');
  });

  test('markdown from the model reads as plain text', () {
    expect(
      plainText('This week:\n* **Monday – Chest** – bench\n- *Tuesday*\n## Next'),
      'This week:\n• Monday – Chest – bench\n• Tuesday\nNext',
    );
  });

  test('markdown tables survive the plain-text cleanup', () {
    const table = '| Day | Workout |\n|---|---|\n| Mon | Chest |';
    expect(plainText('**Week**\n$table'), 'Week\n$table');
  });
}
