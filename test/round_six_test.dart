import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:deep_vision/ai/ai_settings.dart';
import 'package:deep_vision/ai/coach_ai.dart';
import 'package:deep_vision/ai/meal_parser.dart';
import 'package:deep_vision/ai/weekly_report.dart';
import 'package:deep_vision/data/workout_store.dart';
import 'package:deep_vision/diet/food_catalog.dart';
import 'package:deep_vision/engine/rep_counter.dart';
import 'package:deep_vision/gym/form_coach.dart';
import 'package:deep_vision/gym/gym_catalog.dart';
import 'package:deep_vision/gym/muscles.dart';
import 'package:deep_vision/reminders/bob_lines.dart';
import 'package:deep_vision/reminders/reminders.dart';
import 'package:deep_vision/ui/screens/progress_screen.dart' show groupLifts;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A fake Groq answering each chat request with the next of [answers].
CoachAi queuedGroq(List<String> answers) {
  var n = 0;
  return CoachAi(
    client: MockClient(
      (r) async => http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': answers[n++ % answers.length]},
            },
          ],
        }),
        200,
      ),
    ),
  );
}

RepRow rep(int setId, DateTime at, int index, {bool full = true, List<String> faults = const []}) =>
    RepRow(
      setId: setId,
      exerciseId: 'push_up',
      setStartedAt: at,
      rep: RepRecord(
        index: index,
        full: full,
        deepestAngle: 90,
        duration: const Duration(milliseconds: 1500),
        faultIds: faults,
      ),
    );

void main() {
  group('strength groups', () {
    test('lifts group by muscle group, most recent group first', () {
      final chest = gymExerciseById('bench_press')!;
      final legs = gymExerciseById('back_squat')!;
      final items = [
        (chest, DateTime(2026, 12, 1)),
        (legs, DateTime(2026, 12, 6)),
        (gymExerciseById('incline_bench_press')!, DateTime(2026, 12, 3)),
      ];
      final groups = groupLifts(items, (i) => i.$1.category, (i) => i.$2);
      expect(groups.map((g) => g.category), [GymCategory.legs, GymCategory.chest]);
      expect(groups[1].items.first.$1.id, 'incline_bench_press');
    });
  });

  group('camera form coach', () {
    test('finds the top fault, where form slips, and the last session', () {
      final d1 = DateTime(2026, 12, 1, 10);
      final d2 = DateTime(2026, 12, 8, 10);
      final sets = [
        SavedSet(
          id: 1,
          exerciseId: 'push_up',
          startedAt: d1,
          duration: const Duration(seconds: 30),
          fullReps: 6,
          shortReps: 0,
          formScore: 70,
        ),
        SavedSet(
          id: 2,
          exerciseId: 'push_up',
          startedAt: d2,
          duration: const Duration(seconds: 30),
          fullReps: 6,
          shortReps: 1,
          formScore: 80,
        ),
      ];
      final reps = [
        for (var i = 1; i <= 6; i++)
          rep(1, d1, i, faults: i >= 5 ? const ['push_up.sag'] : const []),
        for (var i = 1; i <= 6; i++)
          rep(2, d2, i, faults: i >= 5 ? const ['push_up.sag'] : const []),
        rep(2, d2, 7, full: false),
      ];
      final r = FormReport.build(sets, reps, DateTime(2026, 12, 9)).single;
      expect(r.latestScore, 80);
      expect(r.scoreChange, 10);
      expect(r.topFault?.id, 'push_up.sag');
      expect(r.topFaultShare, closeTo(4 / 13, 0.01));
      expect(r.breakdownRep, 5);
      expect(r.lastSession.single.fullReps, 6);
      expect(r.averageRep, const Duration(milliseconds: 1500));
    });
  });

  group('food text', () {
    test('units lose database leftovers', () {
      expect(cleanUnit('medium (7" to 7-7/8" long)'), 'medium');
      expect(cleanUnit('oz (23 whole kernels)'), 'oz');
      expect(cleanUnit('1 scoop (30 g)'), '1 scoop (30 g)');
      expect(cleanUnit('bowl'), 'bowl');
    });

    test('macros read P, C and F', () {
      expect(macros(21, 40, 9.4), 'P 21 · C 40 · F 9.4');
      expect(macros(5, null, null), '5 g protein');
    });

    test('the food list is big, unique and complete', () {
      final foods =
          (jsonDecode(File('assets/food/foods.json').readAsStringSync()) as Map)['foods'] as List;
      expect(foods.length, greaterThan(5000));
      final names = {for (final f in foods) (f as Map)['n'].toString().toLowerCase()};
      expect(names.length, foods.length);
      for (final f in foods.cast<Map>()) {
        expect(
          f.containsKey('k') && f.containsKey('p') && f.containsKey('f') && f.containsKey('cb'),
          isTrue,
          reason: '${f['n']}',
        );
      }
      for (final dish in ['naan', 'idli', 'chicken curry', 'biryani with chicken']) {
        expect(names.any((n) => n.contains(dish)), isTrue, reason: dish);
      }
    });
  });

  group('describe a meal', () {
    setUp(() => groqKey.value = 'test-key');
    tearDown(() => groqKey.value = null);

    final catalog = FoodCatalog(const [
      FoodItem(
        id: 'ty:rice',
        name: 'Rice, white, cooked',
        unit: 'cup',
        kcal: 205,
        protein: 4.3,
        grams: 158,
        carbs: 45,
        fat: 0.4,
      ),
      FoodItem(
        id: 'ty:rice2',
        name: 'Rice, brown, cooked',
        unit: 'cup',
        kcal: 218,
        protein: 4.5,
        grams: 195,
        carbs: 46,
        fat: 1.6,
      ),
      FoodItem(id: 'ty:dal', name: 'Dal', unit: 'bowl', kcal: 180, protein: 9, carbs: 25, fat: 5),
    ]);

    test('the AI picks among found foods and converts the amount', () async {
      final ai = queuedGroq([
        '{"items":[{"said":"rice","search":"rice","quantity":2,"unit":"cup"},'
            '{"said":"dal","search":"dal","quantity":1,"unit":"bowl"}]}',
        // Candidates for "rice" come brown first (alphabetical), so white is 1.
        '{"picks":[{"i":0,"c":1,"amount":null,"grams":320},{"i":1,"c":0,"amount":1}]}',
      ]);
      final parse = await parseMeal('2 cups rice and a bowl of dal', catalog, ai: ai);
      expect(parse.items.map((g) => g.food.name), ['Rice, white, cooked', 'Dal']);
      expect(parse.items[0].grams, isTrue);
      expect(parse.items[0].amount, 320);
      expect(parse.items[0].kcal, closeTo(205 * 320 / 158, 0.1));
      expect(parse.items[0].candidates.length, 2);
    });

    test('a food can be swapped, keeping the weight', () {
      final g = MealGuess(
        said: 'rice',
        food: catalog.builtIn[0],
        amount: 1,
        candidates: catalog.builtIn.take(2).toList(),
      );
      g.swapTo(catalog.builtIn[1]);
      expect(g.food.name, 'Rice, brown, cooked');
      expect(g.grams, isTrue);
      expect(g.amount, 158);
    });

    test('a failed pick falls back to the first match', () async {
      final ai = queuedGroq(['{"items":[{"said":"dal","search":"dal","quantity":2}]}', 'oops']);
      final parse = await parseMeal('2 dal', catalog, ai: ai);
      expect(parse.items.single.food.name, 'Dal');
      expect(parse.items.single.amount, 2);
    });
  });

  group('weekly report', () {
    WeekStats stats(Map<MuscleGroup, double> sets) => WeekStats(
      weekStart: DateTime(2026, 11, 30),
      dayTypes: const ['Leg day'],
      totalSets: 7,
      previousTotalSets: 2,
      setsByMuscle: sets,
      exercises: const [],
      records: const [],
      missedRegions: const [],
      cameraReps: 0,
      averageForm: null,
      fatigueSets: 0,
    );

    test('missed lists every untrained main muscle', () {
      final line = stats({MuscleGroup.quads: 6, MuscleGroup.glutes: 3}).missedLine;
      for (final m in ['chest', 'shoulders', 'biceps', 'calves', 'hamstrings']) {
        expect(line.toLowerCase(), contains(m));
      }
      expect(line, isNot(contains('forearms')));
    });

    test('a past week is "that week" and the AI writes only win and next', () async {
      groqKey.value = 'k';
      final asked = <String>[];
      final ai = CoachAi(
        client: MockClient((r) async {
          asked.add(r.body);
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': '{"win":"You trained legs.","next":"Next week, train chest."}',
                  },
                },
              ],
            }),
            200,
          );
        }),
      );
      final r = await writeWeeklyReport(stats({MuscleGroup.quads: 6}), ai: ai);
      groqKey.value = null;
      expect(asked.single, contains('that week'));
      expect(r.text, contains('• Win: You trained legs.'));
      expect(r.text, contains('• Missed: Not trained:'));
      expect(r.text, contains('• Next week: Train chest.'));
    });
  });

  group('gym reminders', () {
    const r = GymReminder(enabled: true, minutes: 18 * 60, days: {1, 3, 5}, nudges: true);

    test('reminders come 30 minutes before, on the chosen days only', () {
      final notes = planReminders(
        r,
        now: DateTime(2026, 12, 7, 9), // Monday
        trainingDays: {DateTime(2026, 12, 4)},
        goal: 3,
        streak: 2,
        workout: 'Chest and triceps',
      );
      final main = notes.where((n) => n.id < 200).toList();
      expect(main.map((n) => n.at.weekday).toSet(), {1, 3, 5});
      expect(main.first.at, DateTime(2026, 12, 7, 17, 30));
      expect(main.first.mood, BobMood.onTheLine); // needs 3 of 3 planned days
      expect(
        notes.any((n) => n.mood == BobMood.stillOn && n.at == DateTime(2026, 12, 7, 20)),
        isTrue,
      );
    });

    test('nothing for a day you already trained', () {
      final notes = planReminders(
        r,
        now: DateTime(2026, 12, 7, 9),
        trainingDays: {DateTime(2026, 12, 7)},
        goal: 3,
        streak: 0,
      );
      expect(notes.where((n) => n.at.day == 7), isEmpty);
    });

    test('a met goal is a bonus round; a long break is a comeback', () {
      final met = planReminders(
        r,
        now: DateTime(2026, 12, 9, 9), // Wednesday
        trainingDays: {DateTime(2026, 12, 7), DateTime(2026, 12, 8)},
        goal: 2,
        streak: 1,
      );
      expect(met.firstWhere((n) => n.id < 200).mood, BobMood.goalMet);
      final back = planReminders(
        const GymReminder(enabled: true, days: {1, 2, 3, 4, 5, 6, 7}),
        now: DateTime(2026, 12, 9, 9),
        trainingDays: {DateTime(2026, 11, 20), DateTime(2026, 12, 1)},
        goal: 2,
        streak: 0,
      );
      expect(back.firstWhere((n) => n.id < 200).mood, BobMood.comeback);
    });

    test('lines rotate without repeats and fill their blanks', () {
      final values = {
        'workout': 'Leg day',
        'streak': '0',
        'done': '1',
        'goal': '4',
        'left': '3',
        'gap': '2',
      };
      final fitting = bobLines[BobMood.normal]!.where((l) => lineFits(l, values)).length;
      final used = <int>{};
      final random = Random(1);
      for (var i = 0; i < fitting; i++) {
        final (text, index) = pickLine(BobMood.normal, values, used, random);
        expect(used.contains(index), isFalse);
        expect(text, isNot(contains('{')));
        expect(text, isNot(contains('0-week')));
        used.add(index);
      }
      expect(fillLine('{done}+1 days', {'done': '2'}), '3 days');
    });
  });
}
