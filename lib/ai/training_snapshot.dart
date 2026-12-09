import 'dart:convert';

import 'package:intl/intl.dart';

import '../data/workout_store.dart';
import '../engine/exercise.dart';
import '../engine/exercises.dart';
import '../gym/activity.dart';
import '../gym/gym_catalog.dart';
import '../diet/diet_log.dart';
import '../diet/targets.dart';
import '../gym/consistency.dart';
import '../gym/splits.dart';

/// Builds the training data the AI coach is allowed to talk about: the days
/// you trained and what you did on each (gym log and camera sets), your best
/// sets, and the camera's form checks. This is all the model sees about you.
///
/// Totals are worked out here, not by the model: small local models read
/// numbers reliably but add them up badly.
class TrainingSnapshot {
  TrainingSnapshot._(this.data);

  final Map<String, Object?> data;

  /// Stable JSON text, used in the prompt.
  late final String json = const JsonEncoder.withIndent(' ').convert(data);

  bool get isEmpty =>
      (data['training_days_most_recent_first'] as List).isEmpty &&
      (data['camera_exercises'] as List).isEmpty;

  /// How many training days to include, newest kept.
  static const maxDays = 20;

  /// Camera sets per exercise to include, newest kept.
  static const maxSetsPerExercise = 10;

  static Future<TrainingSnapshot> build(WorkoutStore store, {ExerciseSpec? only}) async {
    final dayFmt = DateFormat('yyyy-MM-dd');
    final allSets = await store.sets(limit: 5000);
    final entries = await store.logEntries();

    // Training days, newest first.
    final activity = buildActivity(cameraSets: allSets, logEntries: entries);
    final days = activity.keys.toList()..sort((a, b) => b.compareTo(a));
    final trainingDays = [
      for (final d in days.take(maxDays))
        {
          'date': dayFmt.format(d),
          'weekday': DateFormat('EEEE').format(d),
          'day_type': activity[d]!.focus.label,
          'exercises': [
            for (final item in activity[d]!.items)
              {
                'name': item.exercise.name,
                'what_was_done': item.detail,
                'source': item.fromCamera ? 'counted by camera' : 'gym log',
              },
          ],
        },
    ];

    // Best set per gym-logged exercise.
    final byExercise = <String, List<LogEntry>>{};
    for (final e in entries) {
      byExercise.putIfAbsent(e.exerciseId, () => []).add(e);
    }
    final gymHistory = [
      for (final MapEntry(key: id, value: list) in byExercise.entries)
        if (gymExerciseById(id) case final GymExercise ex)
          {
            'name': ex.name,
            'times_logged': list.length,
            'first_logged': dayFmt.format(list.first.loggedAt),
            'last_logged': dayFmt.format(list.last.loggedAt),
            'heaviest_set': _heaviest(list),
            'main_muscles': ex.primary.map((m) => m.label).toList(),
          },
    ];

    // Camera exercises with form data.
    final specs = only == null ? exercises : [only];
    final cameraDone = <Map<String, Object?>>[];
    final notTried = <String>[];
    for (final spec in specs) {
      final sets = allSets.where((s) => s.exerciseId == spec.id).toList()
        ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
      if (sets.isEmpty) {
        notTried.add(spec.name);
        continue;
      }
      final faultCounts = <String, int>{};
      final recent = <Map<String, Object?>>[];
      for (final s in sets.skip(
        sets.length > maxSetsPerExercise ? sets.length - maxSetsPerExercise : 0,
      )) {
        final reps = await store.repsFor(s.id!);
        for (final r in reps) {
          for (final f in r.faultIds) {
            faultCounts[f] = (faultCounts[f] ?? 0) + 1;
          }
        }
        final full = reps.where((r) => r.full).toList();
        recent.add({
          'date': DateFormat('yyyy-MM-dd HH:mm').format(s.startedAt),
          'full_reps': s.fullReps,
          'short_reps': s.shortReps,
          'form_score_out_of_100': s.formScore,
          '${spec.angleLabel}_angle_reached_avg': full.isEmpty
              ? null
              : (full.fold(0.0, (t, r) => t + r.deepestAngle) / full.length).round(),
        });
      }
      final problems = faultCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      final totalFull = sets.fold(0, (t, s) => t + s.fullReps);
      final best = sets.reduce((a, b) => b.fullReps > a.fullReps ? b : a);
      cameraDone.add({
        'name': spec.name,
        'how_reps_count': spec.countRule,
        'totals': {
          'sets': sets.length,
          'full_reps_all_sets': totalFull,
          'short_reps_all_sets': sets.fold(0, (t, s) => t + s.shortReps),
          'best_set_full_reps': best.fullReps,
          'best_set_date': dayFmt.format(best.startedAt),
          'first_set_full_reps': sets.first.fullReps,
          'latest_set_full_reps': sets.last.fullReps,
        },
        'recent_sets_oldest_first': recent,
        'form_problems_in_recent_sets_most_common_first': [
          for (final e in problems)
            if (spec.faultById(e.key) case final Fault f)
              {'problem': f.summary, 'times': e.value, 'fix': f.cue},
        ],
      });
    }

    // Diet: targets, the last 7 days' totals and bodyweight.
    final now = DateTime.now();
    final today = dietDayOf(now);
    final profile = dietProfile.value;
    final food = await store.foodLog(
      since: dietDayRange(today.subtract(const Duration(days: 6))).$1,
      until: dietDayRange(today).$2,
    );
    final weighIns = await store.bodyweights(since: today.subtract(const Duration(days: 30)));
    Map<String, Object?>? diet;
    if (profile != null || food.isNotEmpty || weighIns.isNotEmpty) {
      final targets = profile == null ? null : DietTargets.of(profile);
      final avgNow = averageWeight(weighIns, today);
      final avgBefore = averageWeight(weighIns, today.subtract(const Duration(days: 14)));
      diet = {
        if (profile != null) 'goal': profile.goal.label,
        if (targets != null)
          'daily_targets': {'calories_kcal': targets.calories, 'protein_g': targets.protein},
        'days_most_recent_first': [
          for (var i = 0; i < 7; i++)
            () {
              final d = today.subtract(Duration(days: i));
              final dayFood = [
                for (final e in food)
                  if (dietDayOf(e.at) == d) e,
              ];
              final t = Totals.of(dayFood);
              return {
                'date': dayFmt.format(d),
                'logged': dayFood.isNotEmpty,
                'calories_kcal': t.kcal.round(),
                'protein_g': t.protein.round(),
              };
            }(),
        ],
        if (avgNow != null) 'bodyweight_7_day_average_kg': (avgNow * 10).round() / 10,
        if (avgNow != null && avgBefore != null)
          'bodyweight_change_over_2_weeks_kg': ((avgNow - avgBefore) * 10).round() / 10,
      };
    }

    return TrainingSnapshot._({
      'today': '${dayFmt.format(DateTime.now())} (${DateFormat('EEEE').format(DateTime.now())})',
      'diet': ?diet,
      'weekly_goal_days': weeklyGoal.value,
      'training_split': trainingSplit.value == TrainingSplit.auto
          ? 'none (suggests whatever is most recovered)'
          : '${trainingSplit.value.label}: ${trainingSplit.value.description}',
      'training_days_most_recent_first': trainingDays,
      'gym_exercise_history': gymHistory,
      'camera_exercises': cameraDone,
      if (only == null) 'camera_exercises_not_tried_yet': notTried,
    });
  }

  /// "62.5 kg × 8 on 2026-12-03", or null when no weight was ever logged.
  static String? _heaviest(List<LogEntry> entries) {
    LogSet? best;
    DateTime? when;
    for (final e in entries) {
      for (final s in e.sets) {
        final w = s.weightKg;
        if (w == null) continue;
        if (best == null ||
            w > best.weightKg! ||
            (w == best.weightKg && (s.reps ?? 0) > (best.reps ?? 0))) {
          best = s;
          when = e.loggedAt;
        }
      }
    }
    if (best == null) return null;
    return '${best.text} on ${DateFormat('yyyy-MM-dd').format(when!)}';
  }
}
