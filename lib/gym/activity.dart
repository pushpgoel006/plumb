import '../data/workout_store.dart';
import 'day_classifier.dart';
import 'gym_catalog.dart';
import 'muscles.dart';

/// One thing done on a day: a gym log entry or a camera-counted set.
class ActivityItem {
  const ActivityItem({
    required this.exercise,
    required this.at,
    required this.detail,
    this.logEntryId,
  });

  final GymExercise exercise;
  final DateTime at;

  /// "3 sets: 60 kg × 10, ..." or "6 reps counted by camera, form 96".
  final String detail;

  /// Set for gym log entries, so they can be deleted.
  final int? logEntryId;

  bool get fromCamera => logEntryId == null;
}

/// Everything done on one calendar day.
class DayActivity {
  DayActivity(this.day, List<ActivityItem> items)
    : items = List.unmodifiable(items..sort((a, b) => a.at.compareTo(b.at))),
      focus = classifyDay({for (final i in items) i.exercise.id: i.exercise}.values);

  /// Midnight, local time.
  final DateTime day;
  final List<ActivityItem> items;
  final DayFocus focus;
}

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

/// How much of the calendar the body model covers.
enum ActivityRange {
  day('Day'),
  week('Week'),
  month('Month');

  const ActivityRange(this.label);
  final String label;
}

/// Muscles worked across a day, a week (Monday to Sunday) or a month.
class PeriodSummary {
  PeriodSummary._({
    required this.range,
    required this.start,
    required this.end,
    required this.days,
    required this.intensity,
    required this.daysPerMuscle,
  });

  final ActivityRange range;

  /// First day of the period (midnight) and the day after its last day.
  final DateTime start;
  final DateTime end;

  /// Training days in the period, oldest first.
  final List<DayActivity> days;

  /// 1.0 when a muscle was a main target on any day, 0.5 when it only helped.
  final Map<MuscleGroup, double> intensity;

  /// On how many days each muscle was a main target.
  final Map<MuscleGroup, int> daysPerMuscle;

  bool get isEmpty => days.isEmpty;

  /// Body regions nothing in the period worked as a main target.
  List<BodyRegion> get regionsMissed {
    final hit = {for (final m in daysPerMuscle.keys) m.region};
    return [
      for (final r in [
        BodyRegion.chest,
        BodyRegion.back,
        BodyRegion.shoulders,
        BodyRegion.biceps,
        BodyRegion.triceps,
        BodyRegion.core,
        BodyRegion.legs,
      ])
        if (!hit.contains(r)) r,
    ];
  }

  static PeriodSummary of(
    Map<DateTime, DayActivity> activity,
    ActivityRange range,
    DateTime anchor,
  ) {
    final day = dayOf(anchor);
    final (start, end) = switch (range) {
      ActivityRange.day => (day, DateTime(day.year, day.month, day.day + 1)),
      ActivityRange.week => (
        DateTime(day.year, day.month, day.day - (day.weekday - DateTime.monday)),
        DateTime(day.year, day.month, day.day - (day.weekday - DateTime.monday) + 7),
      ),
      ActivityRange.month => (DateTime(day.year, day.month), DateTime(day.year, day.month + 1)),
    };
    final days = [
      for (final e in activity.entries)
        if (!e.key.isBefore(start) && e.key.isBefore(end)) e.value,
    ]..sort((a, b) => a.day.compareTo(b.day));

    final intensity = <MuscleGroup, double>{};
    final count = <MuscleGroup, int>{};
    for (final d in days) {
      for (final e in d.focus.intensity.entries) {
        if ((intensity[e.key] ?? 0) < e.value) intensity[e.key] = e.value;
        if (e.value >= 1) count[e.key] = (count[e.key] ?? 0) + 1;
      }
    }
    return PeriodSummary._(
      range: range,
      start: start,
      end: end,
      days: days,
      intensity: intensity,
      daysPerMuscle: count,
    );
  }
}

/// Groups camera sets and gym log entries by day.
Map<DateTime, DayActivity> buildActivity({
  required List<SavedSet> cameraSets,
  required List<LogEntry> logEntries,
}) {
  final byDay = <DateTime, List<ActivityItem>>{};

  // Camera sets saved into a log entry show as part of that entry.
  final linked = <int, List<SavedSet>>{};
  for (final s in cameraSets) {
    if (s.entryId case final id?) linked.putIfAbsent(id, () => []).add(s);
  }

  for (final s in cameraSets) {
    if (s.entryId != null) continue;
    final ex = gymExerciseById(s.exerciseId);
    if (ex == null) continue;
    final short = s.shortReps > 0 ? ', ${s.shortReps} short' : '';
    final form = s.formScore == null ? '' : ', form ${s.formScore}';
    byDay
        .putIfAbsent(dayOf(s.startedAt), () => [])
        .add(
          ActivityItem(
            exercise: ex,
            at: s.startedAt,
            detail: '${s.fullReps} reps counted by camera$short$form',
          ),
        );
  }

  for (final e in logEntries) {
    final ex = gymExerciseById(e.exerciseId);
    if (ex == null) continue;
    final camera = linked[e.id] ?? const <SavedSet>[];
    final forms = [for (final s in camera) ?s.formScore];
    final detail = camera.isEmpty
        ? e.summary
        : '${e.summary}. Counted by camera'
              '${forms.isEmpty ? '' : ', form ${(forms.reduce((a, b) => a + b) / forms.length).round()}'}';
    byDay
        .putIfAbsent(dayOf(e.loggedAt), () => [])
        .add(ActivityItem(exercise: ex, at: e.loggedAt, detail: detail, logEntryId: e.id));
  }

  return {for (final e in byDay.entries) e.key: DayActivity(e.key, e.value)};
}
