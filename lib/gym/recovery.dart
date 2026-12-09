import 'dart:math' as math;

import '../data/workout_store.dart';
import 'gym_catalog.dart';
import 'muscles.dart';

/// One exercise done at one time, with how many working sets it was.
///
/// Gym entries logged without sets count as three sets; a camera-counted set
/// is one set.
class TrainingEvent {
  const TrainingEvent(this.exercise, this.at, this.sets);
  final GymExercise exercise;
  final DateTime at;
  final int sets;

  /// Sets that count toward [m]: all of them when it is a main muscle, half
  /// when it only helped, none otherwise.
  double setsFor(MuscleGroup m) {
    if (exercise.primary.contains(m)) return sets.toDouble();
    if (exercise.secondary.contains(m)) return sets / 2;
    return 0;
  }
}

/// Sets assumed for an exercise logged without any.
const defaultLoggedSets = 3;

/// Every gym entry and camera set as training events, oldest first.
List<TrainingEvent> trainingEvents({
  required List<SavedSet> cameraSets,
  required List<LogEntry> logEntries,
}) {
  final events = <TrainingEvent>[
    for (final s in cameraSets)
      // Camera sets saved into a log entry are counted through that entry.
      if (gymExerciseById(s.exerciseId) case final ex? when s.fullReps > 0 && s.entryId == null)
        TrainingEvent(ex, s.startedAt, 1),
    for (final e in logEntries)
      if (gymExerciseById(e.exerciseId) case final ex?)
        TrainingEvent(ex, e.loggedAt, e.sets.isEmpty ? defaultLoggedSets : e.sets.length),
  ];
  events.sort((a, b) => a.at.compareTo(b.at));
  return events;
}

enum RecoveryStatus {
  fresh('Fresh'),
  recovering('Recovering'),
  sore('Sore');

  const RecoveryStatus(this.label);
  final String label;
}

/// How recovered one muscle is.
class MuscleRecovery {
  const MuscleRecovery({
    required this.muscle,
    required this.status,
    required this.load,
    required this.hoursToFresh,
    required this.lastTrained,
  });

  final MuscleGroup muscle;
  final RecoveryStatus status;

  /// Fatigue left from recent training, in "sets' worth".
  final double load;

  /// Estimated hours until the muscle is fresh again; 0 when it already is.
  final double hoursToFresh;

  /// When it last did work (main or helping), or null if never.
  final DateTime? lastTrained;
}

/// Recovery for every muscle group.
///
/// Each set leaves fatigue on the muscles it worked (a full set on main
/// muscles, half a set on helpers) that fades exponentially. Big muscles fade
/// more slowly than small ones. A muscle is sore while the fatigue left is
/// above [soreAt] sets' worth, recovering above [freshBelow], fresh below that.
/// With these numbers a typical 9-set chest day reads sore the next day,
/// recovering on day two and three, and fresh after about three and a half days.
class RecoveryMap {
  RecoveryMap._(this.muscles, this.now);

  final Map<MuscleGroup, MuscleRecovery> muscles;
  final DateTime now;

  static const soreAt = 2.5;
  static const freshBelow = 1.0;

  /// Only training this recent can still matter.
  static const window = Duration(days: 10);

  /// Hours for fatigue to fall to about a third (time constant).
  ///
  /// Legs get the longest: heavy squats and hinges take three to four days to
  /// recover from, even when only a few hard sets are logged.
  static double hoursConstant(MuscleGroup m) => switch (m) {
    MuscleGroup.glutes || MuscleGroup.quads || MuscleGroup.hamstrings => 48,
    MuscleGroup.chest || MuscleGroup.lats || MuscleGroup.lowerBack => 34,
    MuscleGroup.shoulders || MuscleGroup.traps => 28,
    _ => 22,
  };

  static RecoveryMap compute(List<TrainingEvent> events, DateTime now) {
    final load = <MuscleGroup, double>{};
    final last = <MuscleGroup, DateTime>{};
    for (final e in events) {
      if (e.at.isAfter(now)) continue;
      for (final m in [...e.exercise.primary, ...e.exercise.secondary]) {
        final prev = last[m];
        if (prev == null || e.at.isAfter(prev)) last[m] = e.at;
      }
      if (now.difference(e.at) > window) continue;
      final hours = now.difference(e.at).inMinutes / 60;
      for (final m in MuscleGroup.values) {
        final s = e.setsFor(m);
        if (s == 0) continue;
        load[m] = (load[m] ?? 0) + s * math.exp(-hours / hoursConstant(m));
      }
    }
    return RecoveryMap._({
      for (final m in MuscleGroup.values) m: _recovery(m, load[m] ?? 0, last[m]),
    }, now);
  }

  static MuscleRecovery _recovery(MuscleGroup m, double load, DateTime? last) {
    final status = load >= soreAt
        ? RecoveryStatus.sore
        : load >= freshBelow
        ? RecoveryStatus.recovering
        : RecoveryStatus.fresh;
    final hours = load < freshBelow ? 0.0 : hoursConstant(m) * math.log(load / freshBelow);
    return MuscleRecovery(
      muscle: m,
      status: status,
      load: load,
      hoursToFresh: hours,
      lastTrained: last,
    );
  }

  RecoveryStatus status(MuscleGroup m) => muscles[m]!.status;

  List<MuscleGroup> withStatus(RecoveryStatus s) => [
    for (final r in muscles.values)
      if (r.status == s) r.muscle,
  ];
}

/// "about 20 hours", "about 2 days".
String recoveryTimeText(double hours) {
  if (hours < 1) return 'under an hour';
  if (hours < 36) return 'about ${hours.round()} ${hours.round() == 1 ? 'hour' : 'hours'}';
  final days = (hours / 24).round();
  return 'about $days days';
}

/// Sets per muscle for one week (Monday to Sunday) starting at [weekStart].
Map<MuscleGroup, double> weeklySets(List<TrainingEvent> events, DateTime weekStart) {
  final end = DateTime(weekStart.year, weekStart.month, weekStart.day + 7);
  final out = <MuscleGroup, double>{};
  for (final e in events) {
    if (e.at.isBefore(weekStart) || !e.at.isBefore(end)) continue;
    for (final m in MuscleGroup.values) {
      final s = e.setsFor(m);
      if (s > 0) out[m] = (out[m] ?? 0) + s;
    }
  }
  return out;
}

/// One week's sets per muscle.
class WeekVolume {
  const WeekVolume(this.weekStart, this.sets);
  final DateTime weekStart;
  final Map<MuscleGroup, double> sets;
}

/// The last [weeks] weeks (oldest first, ending with the week of [now]).
List<WeekVolume> volumeByWeek(List<TrainingEvent> events, DateTime now, {int weeks = 8}) {
  final thisWeek = startOfWeek(now);
  return [
    for (var i = weeks - 1; i >= 0; i--)
      () {
        final start = DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 7 * i);
        return WeekVolume(start, weeklySets(events, start));
      }(),
  ];
}

/// Weekly sets per muscle that research suggests grows muscle for most people.
const weeklySetTarget = (low: 10, high: 20);
