import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/workout_store.dart' show startOfWeek;

const _prefsKey = 'weekly_goal_days';

/// How many days a week you aim to train. Set in Settings.
final weeklyGoal = ValueNotifier<int>(4);

Future<void> loadWeeklyGoal() async {
  final prefs = await SharedPreferences.getInstance();
  weeklyGoal.value = prefs.getInt(_prefsKey) ?? 4;
}

Future<void> setWeeklyGoal(int days) async {
  weeklyGoal.value = days;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setInt(_prefsKey, days);
}

/// This week against the goal, and how many weeks in a row it was met.
class Consistency {
  const Consistency({required this.daysThisWeek, required this.goal, required this.streak});
  final int daysThisWeek;
  final int goal;

  /// Weeks in a row that met the goal, ending last week (plus this week once
  /// it is met). A week still in progress never breaks the streak.
  final int streak;

  bool get metThisWeek => daysThisWeek >= goal;

  static Consistency of(Set<DateTime> trainingDays, int goal, DateTime now) {
    int daysIn(DateTime weekStart) {
      final end = DateTime(weekStart.year, weekStart.month, weekStart.day + 7);
      return trainingDays.where((d) => !d.isBefore(weekStart) && d.isBefore(end)).length;
    }

    final thisWeek = startOfWeek(now);
    final current = daysIn(thisWeek);
    var streak = 0;
    for (var i = 1; i < 520; i++) {
      final w = DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 7 * i);
      if (daysIn(w) >= goal) {
        streak++;
      } else {
        break;
      }
    }
    if (current >= goal) streak++;
    return Consistency(daysThisWeek: current, goal: goal, streak: streak);
  }
}
