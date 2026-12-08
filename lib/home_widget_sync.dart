import 'package:home_widget/home_widget.dart';

import 'data/workout_store.dart';
import 'diet/diet_log.dart';
import 'diet/targets.dart';
import 'gym/activity.dart' show dayOf;
import 'gym/consistency.dart';
import 'gym/recovery.dart';

/// Writes today's numbers for the home-screen widget and asks it to redraw.
/// Failures are ignored: the widget is a nice-to-have.
Future<void> syncHomeWidget(WorkoutStore store) async {
  try {
    final now = DateTime.now();
    final (from, until) = dietDayRange(dietToday());
    final eaten = Totals.of(await store.foodLog(since: from, until: until));
    final profile = dietProfile.value;
    final targets = profile == null ? null : DietTargets.of(profile);
    final events = trainingEvents(
      cameraSets: await store.sets(since: now.subtract(const Duration(days: 60)), limit: 5000),
      logEntries: await store.logEntries(since: now.subtract(const Duration(days: 60))),
    );
    final c = Consistency.of({for (final e in events) dayOf(e.at)}, weeklyGoal.value, now);
    String of(double v, int? target, String unit) =>
        target == null ? '${v.round()}$unit' : '${v.round()} / $target$unit';
    await HomeWidget.saveWidgetData(
      'protein',
      'Protein ${of(eaten.protein, targets?.protein, ' g')}',
    );
    await HomeWidget.saveWidgetData('kcal', 'Calories ${of(eaten.kcal, targets?.calories, '')}');
    await HomeWidget.saveWidgetData(
      'week',
      'Trained ${c.daysThisWeek} of ${c.goal} days this week'
          '${c.streak > 0 ? ' · ${c.streak} wk streak' : ''}',
    );
    await HomeWidget.updateWidget(qualifiedAndroidName: 'com.plumb.deep_vision.PlumbWidget');
  } catch (_) {}
}
