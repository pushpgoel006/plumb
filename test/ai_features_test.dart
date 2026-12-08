import 'dart:convert';

import 'package:deep_vision/ai/coach_ai.dart';
import 'package:deep_vision/ai/plan_generator.dart';
import 'package:deep_vision/ai/weekly_report.dart';
import 'package:deep_vision/data/workout_store.dart';
import 'package:deep_vision/gym/gym_catalog.dart';
import 'package:deep_vision/gym/muscles.dart';
import 'package:deep_vision/gym/recovery.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final monday = DateTime(2026, 11, 30);

LogEntry entry(int id, String ex, DateTime at, List<LogSet> sets) =>
    LogEntry(id: id, exerciseId: ex, loggedAt: at, sets: sets);

const allEquipment = {
  Equipment.barbell,
  Equipment.dumbbell,
  Equipment.cable,
  Equipment.machine,
  Equipment.bodyweight,
  Equipment.ezBar,
};

void main() {
  group('weekly stats', () {
    final entries = [
      // The week before: 2 sets of bench at 60.
      entry(1, 'bench_press', DateTime(2026, 11, 24, 18), const [
        LogSet(weightKg: 60, reps: 8),
        LogSet(weightKg: 60, reps: 8),
      ]),
      // This week: bench at 70 (a record) and squats without sets.
      entry(2, 'bench_press', DateTime(2026, 12, 1, 18), const [
        LogSet(weightKg: 70, reps: 8),
        LogSet(weightKg: 70, reps: 8),
        LogSet(weightKg: 70, reps: 6),
      ]),
      entry(3, 'squat', DateTime(2026, 12, 3, 18), const []),
    ];
    final stats = WeekStats.compute(
      events: trainingEvents(cameraSets: const [], logEntries: entries),
      entries: entries,
      cameraSets: const [],
      weekStart: monday,
    );

    test('counts days, sets and the week before', () {
      expect(stats.days, 2);
      expect(stats.totalSets, 6);
      expect(stats.previousTotalSets, 2);
      expect(stats.setsByMuscle[MuscleGroup.chest], 3);
      expect(stats.rangeText, '30 November to 6 December');
    });

    test('finds this week\'s records', () {
      // One record per lift, the most telling kind, with its label.
      expect(stats.records, ['Bench press: heaviest weight, 70 kg × 8']);
    });

    test('plain summary covers the essentials', () {
      final text = stats.plainSummary();
      expect(text, contains('2 days'));
      expect(text, contains('6 sets'));
      expect(text, contains('4 more than the week before'));
    });

    test('falls back to the plain summary when the PC is unreachable', () async {
      final ai = CoachAi(client: MockClient((_) async => throw Exception('offline')));
      final report = await writeWeeklyReport(stats, ai: ai);
      expect(report.byCoach, isFalse);
      expect(report.text, stats.plainSummary());
    });

    test('uses the coach\'s text when it answers', () async {
      final ai = CoachAi(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'message': {'content': 'Good week.'},
            }),
            200,
          ),
        ),
      );
      final report = await writeWeeklyReport(stats, ai: ai);
      expect(report.byCoach, isTrue);
      expect(report.text, 'Good week.');
    });
  });

  group('plan generator', () {
    test('the template makes one routine per day with allowed equipment only', () {
      for (var days = 2; days <= 6; days++) {
        final req = PlanRequest(days: days, goal: PlanGoal.muscle, equipment: allEquipment);
        final plan = templatePlan(req);
        expect(plan.length, days);
        for (final r in plan) {
          expect(r.items.length, greaterThanOrEqualTo(4), reason: r.name);
          expect(r.source, 'ai');
          for (final it in r.items) {
            expect(allEquipment.contains(gymExerciseById(it.exerciseId)!.equipment), isTrue);
            expect(it.targetReps, 10);
          }
        }
      }
    });

    test('the template prefers your exercises and names repeated days A and B', () {
      final req = PlanRequest(days: 4, goal: PlanGoal.strength, equipment: allEquipment);
      final plan = templatePlan(
        req,
        usage: {'dumbbell_bench_press': 9},
        lastWeights: {'dumbbell_bench_press': 30},
      );
      expect(plan.map((r) => r.name), ['Upper A', 'Lower A', 'Upper B', 'Lower B']);
      final first = plan.first.items.first;
      expect(first.exerciseId, 'dumbbell_bench_press');
      expect(first.targetWeightKg, 30);
      expect(first.targetSets, 4);
    });

    test('bodyweight only still makes a plan', () {
      final req = PlanRequest(days: 3, goal: PlanGoal.fitness, equipment: {Equipment.bodyweight});
      final plan = templatePlan(req);
      expect(plan.length, 3);
      expect(plan.every((r) => r.items.isNotEmpty), isTrue);
    });

    test('every day of the split only offers exercises that fit it', () {
      final req = PlanRequest(days: 3, goal: PlanGoal.muscle, equipment: allEquipment);
      final choices = dayChoices(req);
      expect(choices.length, 3);
      final ids = choices.map((d) => {for (final e in d) e.id}).toList();
      expect(ids[0], contains('bench_press'));
      expect(ids[0], isNot(contains('deadlift')));
      expect(ids[1], isNot(contains('cable_crossover')));
      expect(ids[2], isNot(contains('cable_pushdown')));
    });

    test('parseDay keeps valid exercises and rejects thin answers', () {
      final req = PlanRequest(days: 2, goal: PlanGoal.muscle, equipment: allEquipment);
      final choices = dayChoices(req).first;
      final text = jsonEncode({
        'exercises': [
          {'id': 'bench_press', 'sets': 3, 'reps': 10},
          {'id': 'made_up_lift', 'sets': 3, 'reps': 10},
          {'id': 'overhead_press', 'sets': 40, 'reps': 8},
          {'id': 'back_squat'},
          {'id': 'bench_press'},
        ],
      });
      final items = parseDay(text, choices, req.goal)!;
      expect(items.map((i) => i.exerciseId), ['bench_press', 'overhead_press', 'back_squat']);
      expect(items[1].targetSets, 6);
      expect(items[2].targetReps, 10);
      expect(
        parseDay(
          jsonEncode({
            'exercises': [
              {'id': 'bench_press'},
            ],
          }),
          choices,
          req.goal,
        ),
        isNull,
      );
      expect(parseDay('not json', choices, req.goal), isNull);
    });

    test('uses the model\'s picks, fills gaps and bad days from the template', () async {
      var call = 0;
      final ai = CoachAi(
        client: MockClient((_) async {
          call++;
          final day = call == 1
              ? {
                  'exercises': [
                    {'id': 'dumbbell_bench_press', 'sets': 4, 'reps': 8},
                    {'id': 'lateral_raise', 'sets': 3, 'reps': 15},
                    {'id': 'pec_fly', 'sets': 3, 'reps': 12},
                  ],
                }
              : {'exercises': []};
          return http.Response(
            jsonEncode({
              'message': {'content': jsonEncode(day)},
            }),
            200,
          );
        }),
      );
      final req = PlanRequest(days: 3, goal: PlanGoal.muscle, equipment: allEquipment);
      final plan = await generatePlan(req, ai: ai);
      expect(call, 3);
      expect(plan.byCoach, isTrue);
      expect(plan.routines.map((r) => r.name), ['Push', 'Pull', 'Legs']);
      final push = plan.routines[0].items.map((i) => i.exerciseId).toList();
      expect(push.first, 'dumbbell_bench_press');
      // Triceps were missing from the model's picks, so the template's were added.
      expect(push.any((id) => gymExerciseById(id)!.primary.contains(MuscleGroup.triceps)), isTrue);
      expect(
        plan.routines[1].items.map((i) => i.exerciseId),
        templatePlan(req)[1].items.map((i) => i.exerciseId),
      );
      expect(plan.note, isNotNull);
    });

    test('falls back to the template when the PC is unreachable', () async {
      final ai = CoachAi(client: MockClient((_) async => throw Exception('offline')));
      final req = PlanRequest(days: 3, goal: PlanGoal.muscle, equipment: allEquipment);
      final plan = await generatePlan(req, ai: ai);
      expect(plan.byCoach, isFalse);
      expect(plan.routines.map((r) => r.name), ['Push', 'Pull', 'Legs']);
      expect(plan.note, isNotNull);
    });
  });
}
