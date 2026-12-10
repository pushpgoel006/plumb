import 'dart:convert';

import 'package:intl/intl.dart';

import '../data/workout_store.dart';
import '../diet/diet_log.dart';
import '../gym/activity.dart';
import '../gym/muscles.dart';
import '../gym/recovery.dart';
import '../gym/strength.dart';
import '../gym/gym_catalog.dart';
import 'coach_ai.dart';

/// The numbers behind a weekly report, all worked out here so the model only
/// has to put them into words.
class WeekStats {
  const WeekStats({
    required this.weekStart,
    required this.dayTypes,
    this.dayDates = const [],
    required this.totalSets,
    required this.previousTotalSets,
    required this.setsByMuscle,
    required this.exercises,
    required this.records,
    required this.missedRegions,
    required this.cameraReps,
    required this.averageForm,
    required this.fatigueSets,
    this.foodDays = 0,
    this.proteinDaysHit = 0,
    this.averageKcal,
    this.proteinTarget,
  });

  final DateTime weekStart;

  /// One per training day, in order: "Chest and triceps day".
  final List<String> dayTypes;

  /// The dates of [dayTypes], in the same order.
  final List<DateTime> dayDates;
  final int totalSets;
  final int previousTotalSets;
  final Map<MuscleGroup, double> setsByMuscle;

  /// Distinct exercises done, most sets first.
  final List<String> exercises;

  /// "Bench press: heaviest set 80 kg"...
  final List<String> records;
  final List<BodyRegion> missedRegions;
  final int cameraReps;
  final int? averageForm;
  final int fatigueSets;

  /// Days with food logged, days that reached the protein target, and the
  /// average calories on logged days (diet, when tracked).
  final int foodDays;
  final int proteinDaysHit;
  final int? averageKcal;
  final int? proteinTarget;

  int get days => dayTypes.length;
  bool get isEmpty => days == 0;

  DateTime get weekEnd => DateTime(weekStart.year, weekStart.month, weekStart.day + 7);

  /// "30 November to 6 December".
  String get rangeText {
    final last = DateTime(weekStart.year, weekStart.month, weekStart.day + 6);
    return weekStart.month == last.month
        ? '${weekStart.day} to ${DateFormat('d MMMM').format(last)}'
        : '${DateFormat('d MMMM').format(weekStart)} to ${DateFormat('d MMMM').format(last)}';
  }

  /// Muscles under 10 sets that did get some work, lowest first.
  List<MuscleGroup> get lowVolume {
    final low = [
      for (final m in MuscleGroup.values)
        if ((setsByMuscle[m] ?? 0) > 0 && setsByMuscle[m]! < weeklySetTarget.low) m,
    ]..sort((a, b) => setsByMuscle[a]!.compareTo(setsByMuscle[b]!));
    return low;
  }

  static WeekStats compute({
    required List<TrainingEvent> events,
    required List<LogEntry> entries,
    required List<SavedSet> cameraSets,
    required DateTime weekStart,
    List<FoodLogEntry> food = const [],
    int? proteinTarget,
  }) {
    final end = DateTime(weekStart.year, weekStart.month, weekStart.day + 7);
    final prevStart = DateTime(weekStart.year, weekStart.month, weekStart.day - 7);
    bool inWeek(DateTime t) => !t.isBefore(weekStart) && t.isBefore(end);

    final weekEntries = [
      for (final e in entries)
        if (inWeek(e.loggedAt)) e,
    ];
    final weekCamera = [
      for (final s in cameraSets)
        if (inWeek(s.startedAt)) s,
    ];
    final activity = buildActivity(cameraSets: weekCamera, logEntries: weekEntries);
    final days = activity.keys.toList()..sort();

    final weekEvents = [
      for (final e in events)
        if (inWeek(e.at)) e,
    ];
    final prevEvents = [
      for (final e in events)
        if (!e.at.isBefore(prevStart) && e.at.isBefore(weekStart)) e,
    ];
    final setsPerExercise = <String, int>{};
    for (final e in weekEvents) {
      setsPerExercise[e.exercise.name] = (setsPerExercise[e.exercise.name] ?? 0) + e.sets;
    }
    final exercises = setsPerExercise.keys.toList()
      ..sort((a, b) => setsPerExercise[b]!.compareTo(setsPerExercise[a]!));

    // Records set this week, against everything logged before.
    final records = <String>[];
    final byExercise = <String, List<LogEntry>>{};
    for (final e in entries) {
      if (e.loggedAt.isBefore(end)) byExercise.putIfAbsent(e.exerciseId, () => []).add(e);
    }
    // One record per exercise: the most telling kind it beat this week
    // (heaviest weight, then estimated 1RM, then reps, then volume).
    for (final MapEntry(key: id, value: list) in byExercise.entries) {
      final sessions = sessionsFrom(list);
      PersonalRecord? best;
      for (var i = 1; i < sessions.length; i++) {
        if (!inWeek(sessions[i].day)) continue;
        for (final r in newRecords(sessions.sublist(0, i), sessions[i])) {
          if (best == null || r.kind.index <= best.kind.index) best = r;
        }
      }
      if (best != null) {
        final label = best.kind.label;
        records.add(
          '${gymExerciseById(id)?.name ?? id}: '
          '${label[0].toLowerCase()}${label.substring(1)}, ${best.text}',
        );
      }
    }

    final sets = weeklySets(events, weekStart);
    final period = PeriodSummary.of(activity, ActivityRange.week, weekStart);
    final scored = [for (final s in weekCamera) ?s.formScore];
    final foodByDay = <DateTime, List<FoodLogEntry>>{};
    for (final e in food) {
      final d = dietDayOf(e.at);
      if (inWeek(d)) foodByDay.putIfAbsent(d, () => []).add(e);
    }

    return WeekStats(
      weekStart: weekStart,
      dayTypes: [for (final d in days) activity[d]!.focus.label],
      dayDates: [...days],
      totalSets: weekEvents.fold(0, (t, e) => t + e.sets),
      previousTotalSets: prevEvents.fold(0, (t, e) => t + e.sets),
      setsByMuscle: sets,
      exercises: exercises,
      records: records,
      missedRegions: days.isEmpty ? const [] : period.regionsMissed,
      cameraReps: weekCamera.fold(0, (t, s) => t + s.fullReps),
      averageForm: scored.isEmpty ? null : (scored.reduce((a, b) => a + b) / scored.length).round(),
      fatigueSets: weekCamera.where((s) => s.fatigueWarned).length,
      foodDays: foodByDay.length,
      proteinDaysHit: proteinTarget == null
          ? 0
          : foodByDay.values.where((d) => Totals.of(d).protein >= proteinTarget).length,
      averageKcal: foodByDay.isEmpty
          ? null
          : (foodByDay.values.fold(0.0, (t, d) => t + Totals.of(d).kcal) / foodByDay.length)
                .round(),
      proteinTarget: proteinTarget,
    );
  }

  Map<String, Object?> toJson() => {
    'week': rangeText,
    'training_days': days,
    'day_types_in_order': dayTypes,
    'total_sets': totalSets,
    'total_sets_previous_week': previousTotalSets,
    'sets_change_vs_previous_week': previousTotalSets == 0
        ? null
        : '${totalSets >= previousTotalSets ? '+' : ''}${totalSets - previousTotalSets}',
    'sets_per_muscle': {
      for (final e in setsByMuscle.entries) e.key.label: (e.value * 10).round() / 10,
    },
    'trained_but_fewer_than_10_sets': [for (final m in lowVolume) m.label],
    'body_parts_not_trained': [for (final r in missedRegions) r.word],
    'exercises': exercises,
    'personal_records': records,
    'camera_reps': cameraReps,
    'camera_average_form_score': averageForm,
    'camera_sets_with_fatigue_warning': fatigueSets,
  };

  /// Up to three muscles to work on next week: untrained ones first, then the
  /// most lightly trained. Each with the reason, in words.
  List<String> get focusNextWeek {
    const minor = {MuscleGroup.forearms, MuscleGroup.obliques};
    final untrained = [
      for (final m in MuscleGroup.values)
        if (!minor.contains(m) && (setsByMuscle[m] ?? 0) == 0)
          '${m.label.toLowerCase()} (not trained)',
    ];
    final light = [
      for (final m in lowVolume)
        if (!minor.contains(m)) '${m.label.toLowerCase()} (needs more sets)',
    ];
    return [...untrained, ...light].take(3).toList();
  }

  /// The "Missed" point, worked out here rather than by the model so it is
  /// always complete: every main muscle that got no work, or the lightest
  /// ones when everything was trained.
  String get missedLine {
    const minor = {MuscleGroup.forearms, MuscleGroup.obliques};
    final untrained = [
      for (final m in MuscleGroup.values)
        if (!minor.contains(m) && (setsByMuscle[m] ?? 0) == 0) m.label.toLowerCase(),
    ];
    String list(List<String> xs) =>
        xs.length == 1 ? xs.first : '${xs.take(xs.length - 1).join(', ')} and ${xs.last}';
    if (untrained.isNotEmpty) return 'Not trained: ${list(untrained)}.';
    final light = [
      for (final m in lowVolume)
        if (!minor.contains(m)) m.label.toLowerCase(),
    ];
    if (light.isNotEmpty)
      return 'Every muscle trained; lightest on ${list(light.take(3).toList())}.';
    return 'Every muscle group got plenty of work.';
  }

  /// The few facts the model writes the report from. Small local models mix
  /// numbers up when given more, so this is only what the report should say.
  Map<String, Object?> promptFacts() => {
    'days_trained': days,
    'day_types': dayTypes,
    'total_sets': totalSets,
    if (previousTotalSets > 0)
      'change_from_week_before':
          '${totalSets >= previousTotalSets ? '+' : ''}${totalSets - previousTotalSets} sets',
    if (records.isNotEmpty) 'records': records.take(3).toList(),
    'camera_form_score': ?averageForm,
    'focus_next_week': focusNextWeek,
    if (foodDays > 0 && proteinTarget != null)
      'diet':
          'protein target ($proteinTarget g) reached on $proteinDaysHit of $foodDays days '
          'with food logged; average $averageKcal kcal on those days',
  };

  /// A plain report, used when the coach on the PC can't be reached.
  String plainSummary() {
    if (isEmpty) return 'No training logged this week.';
    final b = StringBuffer(
      'You trained $days ${days == 1 ? 'day' : 'days'} (${dayTypes.join(', ')}) '
      'for $totalSets sets',
    );
    if (previousTotalSets > 0) {
      final diff = totalSets - previousTotalSets;
      b.write(
        diff == 0
            ? ', the same as the week before.'
            : ', ${diff.abs()} ${diff > 0 ? 'more' : 'fewer'} than the week before.',
      );
    } else {
      b.write('.');
    }
    if (records.isNotEmpty) {
      b.write(' New records: ${records.take(3).join('; ')}.');
    }
    if (missedRegions.isNotEmpty) {
      b.write(' Not trained: ${missedRegions.map((r) => r.word).join(', ')}.');
    } else if (lowVolume.isNotEmpty) {
      b.write(
        ' Lowest volume: ${lowVolume.take(2).map((m) => m.label.toLowerCase()).join(' and ')}.',
      );
    }
    if (averageForm != null) b.write(' Camera form average: $averageForm.');
    return b.toString();
  }
}

/// A stored weekly report.
class WeeklyReport {
  const WeeklyReport({
    required this.weekStart,
    required this.stats,
    required this.text,
    required this.byCoach,
  });

  final DateTime weekStart;
  final Map<String, Object?> stats;
  final String text;

  /// False when the plain fallback was used.
  final bool byCoach;
}

/// Writes the report for a week with the local model, or a plain one when it
/// can't be reached.
Future<WeeklyReport> writeWeeklyReport(WeekStats stats, {CoachAi? ai}) async {
  final coach = ai ?? CoachAi();
  if (stats.isEmpty) {
    return WeeklyReport(
      weekStart: stats.weekStart,
      stats: stats.toJson(),
      text: stats.plainSummary(),
      byCoach: false,
    );
  }
  // A finished week is "that week"; the current one is "so far this week".
  final finished = !DateTime.now().isBefore(stats.weekEnd);
  final period = finished
      ? 'This is a finished past week: call it "that week" and the one before it '
            '"the week before". Never say "this week" or "last week".'
      : 'This week is still going: call it "so far this week" and the one before it '
            '"last week".';
  try {
    final raw = await coach.complete(
      json: true,
      system:
          'You are the coach in Plumb, a workout app. From the FACTS write two short points. '
          'Reply with JSON only: {"win": string, "next": string}. Each is ONE plain sentence '
          'under 16 words, speaking to the user as "you". $period '
          'win: the single best thing that is in the FACTS: a record, more sets than the week '
          'before, the camera form score, or the diet line. If days_trained is 1 or 2, say '
          'honestly that it was a light week and name what was done. '
          'next: one concrete focus for the coming week from focus_next_week (or protein, if '
          'the diet line shows it was missed on most days); do not start with "Next week". '
          'Use only the FACTS: no other numbers, exercises or muscles, and no set counts.',
      prompt: 'FACTS:\n${const JsonEncoder.withIndent(' ').convert(stats.promptFacts())}',
      temperature: 0.1,
    );
    final points = firstJsonObject(raw);
    final text = points == null
        ? raw
        : [
            if (points['win'] case final String w when w.trim().isNotEmpty) '• Win: ${w.trim()}',
            '• Missed: ${stats.missedLine}',
            if (points['next'] case final String n when n.trim().isNotEmpty)
              '• Next week: ${_withoutLead(n, 'next week')}',
          ].join('\n');
    return WeeklyReport(
      weekStart: stats.weekStart,
      stats: stats.toJson(),
      text: text,
      byCoach: true,
    );
  } on CoachUnavailable {
    return WeeklyReport(
      weekStart: stats.weekStart,
      stats: stats.toJson(),
      text: stats.plainSummary(),
      byCoach: false,
    );
  }
}

/// [text] without a leading [lead] the label already says ("Next week, train
/// chest" → "Train chest").
String _withoutLead(String text, String lead) {
  final t = text.trim();
  final m = RegExp(
    '^${RegExp.escape(lead)}'
    r'[,:]?\s+',
    caseSensitive: false,
  ).firstMatch(t);
  if (m == null) return t;
  final rest = t.substring(m.end);
  return rest.isEmpty ? t : '${rest[0].toUpperCase()}${rest.substring(1)}';
}
