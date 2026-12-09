import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';

import 'data/workout_store.dart';
import 'diet/diet_log.dart';
import 'diet/targets.dart';
import 'gym/activity.dart' show dayOf;
import 'gym/consistency.dart';
import 'gym/recovery.dart';
import 'gym/splits.dart';
import 'gym/suggestion.dart';
import 'theme/theme_mode.dart';

final _ymd = DateFormat('yyyy-MM-dd');

/// Writes today's numbers for the home-screen widget and asks it to redraw.
/// The widget works out the day itself, so it resets at the 4 AM diet
/// rollover and on Mondays without the app. Failures are ignored: the widget
/// is a nice-to-have.
Future<void> syncHomeWidget(WorkoutStore store) async {
  try {
    final now = DateTime.now();
    final day = dietToday();
    final (from, until) = dietDayRange(day);
    final eaten = Totals.of(await store.foodLog(since: from, until: until));
    final profile = dietProfile.value;
    final targets = profile == null ? null : DietTargets.of(profile);
    final events = trainingEvents(
      cameraSets: await store.sets(since: now.subtract(const Duration(days: 120)), limit: 5000),
      logEntries: await store.logEntries(since: now.subtract(const Duration(days: 120))),
    );
    final trainingDays = {for (final e in events) dayOf(e.at)};
    final c = Consistency.of(trainingDays, weeklyGoal.value, now);
    final weekStart = startOfWeek(now);
    var mask = 0;
    for (var i = 0; i < 7; i++) {
      if (trainingDays.contains(DateTime(weekStart.year, weekStart.month, weekStart.day + i))) {
        mask |= 1 << i;
      }
    }
    final suggestion = suggestTraining(
      recovery: RecoveryMap.compute(events, now),
      events: events,
      routines: await store.routines(),
      split: trainingSplit.value,
    );

    final data = <String, Object>{
      'w_dark': darkMode.value,
      'w_diet_day': _ymd.format(day),
      'w_protein': eaten.protein.round(),
      'w_protein_target': targets?.protein ?? 0,
      'w_kcal': eaten.kcal.round(),
      'w_kcal_target': targets?.calories ?? 0,
      'w_week_start': _ymd.format(weekStart),
      'w_trained': mask,
      'w_goal': c.goal,
      'w_streak': c.streak,
      'w_suggestion': suggestion.title,
      'w_reason': suggestion.isRest
          ? suggestion.reason
          : '${suggestion.title}: ${suggestion.split!.musclesText}.',
    };
    for (final MapEntry(:key, :value) in data.entries) {
      await HomeWidget.saveWidgetData(key, value);
    }
    await HomeWidget.updateWidget(qualifiedAndroidName: 'com.plumb.deep_vision.PlumbWidget');
  } catch (_) {}
}
