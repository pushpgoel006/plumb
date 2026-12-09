import '../data/routines.dart';
import 'gym_catalog.dart';
import 'muscles.dart';
import 'recovery.dart';
import 'splits.dart';

export 'splits.dart' show TrainingSplit;

/// A kind of training day the app can suggest.
enum DaySplit {
  push('Push day', 'chest, shoulders and triceps', [
    MuscleGroup.chest,
    MuscleGroup.shoulders,
    MuscleGroup.triceps,
  ]),
  pull('Pull day', 'back and biceps', [MuscleGroup.lats, MuscleGroup.traps, MuscleGroup.biceps]),
  legs('Leg day', 'quads, hamstrings, glutes and calves', [
    MuscleGroup.quads,
    MuscleGroup.hamstrings,
    MuscleGroup.glutes,
    MuscleGroup.calves,
  ]),
  arms('Arm day', 'biceps, triceps and forearms', [
    MuscleGroup.biceps,
    MuscleGroup.triceps,
    MuscleGroup.forearms,
  ]),
  core('Core day', 'abs, obliques and lower back', [
    MuscleGroup.abs,
    MuscleGroup.obliques,
    MuscleGroup.lowerBack,
  ]),

  // Only used by the fixed splits (see splits.dart).
  upper('Upper body day', 'chest, back, shoulders and arms', [
    MuscleGroup.chest,
    MuscleGroup.lats,
    MuscleGroup.traps,
    MuscleGroup.shoulders,
    MuscleGroup.biceps,
    MuscleGroup.triceps,
  ]),
  lower('Lower body day', 'quads, hamstrings, glutes and calves', [
    MuscleGroup.quads,
    MuscleGroup.hamstrings,
    MuscleGroup.glutes,
    MuscleGroup.calves,
  ]),
  chest('Chest day', 'chest', [MuscleGroup.chest]),
  back('Back day', 'back', [MuscleGroup.lats, MuscleGroup.traps]),
  shoulders('Shoulder day', 'shoulders', [MuscleGroup.shoulders]),
  chestTriceps('Chest and triceps', 'chest and triceps', [MuscleGroup.chest, MuscleGroup.triceps]),
  backBiceps('Back and biceps', 'back and biceps', [
    MuscleGroup.lats,
    MuscleGroup.traps,
    MuscleGroup.biceps,
  ]),
  shouldersAbs('Shoulders and abs', 'shoulders and abs', [
    MuscleGroup.shoulders,
    MuscleGroup.abs,
    MuscleGroup.obliques,
  ]),
  legsAbs('Legs and abs', 'legs and abs', [
    MuscleGroup.quads,
    MuscleGroup.hamstrings,
    MuscleGroup.glutes,
    MuscleGroup.calves,
    MuscleGroup.abs,
  ]);

  /// The days Auto chooses between.
  static const auto = [push, pull, legs, arms, core];

  const DaySplit(this.title, this.musclesText, this.muscles);
  final String title;
  final String musclesText;
  final List<MuscleGroup> muscles;
}

/// What the app suggests training today.
class TrainSuggestion {
  const TrainSuggestion({
    required this.title,
    required this.reason,
    required this.split,
    required this.exercises,
    this.routine,
  });

  /// "Pull day", or "Rest day".
  final String title;
  final String reason;

  /// Null for a rest day.
  final DaySplit? split;
  final List<GymExercise> exercises;

  /// One of your routines that fits, when there is one.
  final Routine? routine;

  bool get isRest => split == null;

  /// The suggested exercises as a routine to run (or the matching routine).
  Routine toRoutine() =>
      routine ??
      Routine(
        name: title,
        items: [for (final e in exercises) RoutineItem(exerciseId: e.id, targetSets: 3)],
      );
}

/// A muscle worked as a main target this many calendar days ago or less
/// counts against its day (legs on Sunday hold back legs until Thursday).
/// Calendar days, because entries added for an earlier day are saved at noon.
const recentlyTrainedDays = 3;

/// Picks today's training from recovery, what you haven't trained lately,
/// and the exercises you usually do.
///
/// Every day type scores +1 for each of its muscles that is fresh, -0.5 for
/// each recovering one and -3 for each sore one, plus a little for every day
/// since those muscles were last trained, and -1 for each one that was a
/// main target in the last [recentlyTrainedDays] days. Arm and core days are only picked
/// when they clearly beat the big three, so a normal week rotates push, pull
/// and legs.
TrainSuggestion suggestTraining({
  required RecoveryMap recovery,
  required List<TrainingEvent> events,
  List<Routine> routines = const [],
  TrainingSplit split = TrainingSplit.auto,
}) {
  if (split == TrainingSplit.routines && routines.isNotEmpty) {
    return _nextRoutine(recovery, events, routines);
  }
  if (split.days.isNotEmpty) return _nextInSplit(split, recovery, events, routines);
  final now = recovery.now;

  // When each muscle was last a main target. A day whose muscles were worked
  // hard in the last three days is held back even once they read fresh, so a
  // leg day isn't suggested again two days after the last one.
  final lastMain = <MuscleGroup, DateTime>{};
  for (final e in events) {
    if (e.at.isAfter(now)) continue;
    for (final m in e.exercise.primary) {
      final prev = lastMain[m];
      if (prev == null || e.at.isAfter(prev)) lastMain[m] = e.at;
    }
  }

  double score(DaySplit s) {
    var total = 0.0;
    for (final m in s.muscles) {
      total += switch (recovery.status(m)) {
        RecoveryStatus.fresh => 1,
        RecoveryStatus.recovering => -0.5,
        RecoveryStatus.sore => -3,
      };
      final last = recovery.muscles[m]!.lastTrained;
      final days = last == null ? 7 : now.difference(last).inHours / 24;
      total += 0.15 * days.clamp(0, 7);
      final main = lastMain[m];
      if (main != null && _daysBetween(main, now) <= recentlyTrainedDays) total -= 1;
    }
    total /= s.muscles.length;
    if (s == DaySplit.arms || s == DaySplit.core) total -= 0.6;
    return total;
  }

  final ranked = DaySplit.auto.toList()..sort((a, b) => score(b).compareTo(score(a)));
  final best = ranked.first;
  final sore = recovery.withStatus(RecoveryStatus.sore);
  final recovering = recovery.withStatus(RecoveryStatus.recovering);

  if (score(best) <= 0.2) {
    final hardest = recovery.muscles.values.toList()
      ..sort((a, b) => b.hoursToFresh.compareTo(a.hoursToFresh));
    return TrainSuggestion(
      title: 'Rest day',
      reason:
          'Most of your muscles are still recovering. ${_cap(_list(sore.isEmpty ? recovering : sore))} '
          'need ${recoveryTimeText(hardest.first.hoursToFresh)}. A walk or light cardio is fine.',
      split: null,
      exercises: const [],
    );
  }

  final exercises = _pickExercises(best, recovery, events);

  // Prefer one of the user's own routines when it trains the same muscles.
  Routine? match;
  for (final r in routines) {
    final items = [for (final i in r.items) ?gymExerciseById(i.exerciseId)];
    if (items.length < 2) continue;
    final fits = items.where((e) => e.primary.every(best.muscles.contains)).length;
    final hitsSore = items.any(
      (e) => e.primary.any((m) => recovery.status(m) == RecoveryStatus.sore),
    );
    if (!hitsSore && fits / items.length >= 0.7) {
      match = r;
      break;
    }
  }

  final fresh = [
    for (final m in best.muscles)
      if (recovery.status(m) == RecoveryStatus.fresh) m,
  ];
  final notReady = [...sore, ...recovering.where((m) => !best.muscles.contains(m))];
  final buffer = StringBuffer(
    fresh.length == best.muscles.length
        ? 'Your ${best.musclesText} are fresh.'
        : '${_cap(_list(fresh))} ${fresh.length == 1 ? 'is' : 'are'} fresh.',
  );
  if (notReady.isNotEmpty) {
    final worst = notReady.toList()
      ..sort(
        (a, b) => recovery.muscles[b]!.hoursToFresh.compareTo(recovery.muscles[a]!.hoursToFresh),
      );
    final shown = worst.take(2).toList();
    buffer.write(
      ' ${_cap(_list(shown))} ${shown.length == 1 ? 'needs' : 'need'} '
      '${recoveryTimeText(recovery.muscles[shown.first]!.hoursToFresh)} more.',
    );
  }

  return TrainSuggestion(
    title: best.title,
    reason: buffer.toString(),
    split: best,
    exercises: exercises,
    routine: match,
  );
}

/// Up to five exercises for [split]: one for each of its muscles first, then
/// more of what you do most. Never anything that works a sore muscle hard.
List<GymExercise> _pickExercises(DaySplit split, RecoveryMap recovery, List<TrainingEvent> events) {
  final since = recovery.now.subtract(const Duration(days: 90));
  final used = <String, int>{};
  for (final e in events) {
    if (e.at.isAfter(since)) used[e.exercise.id] = (used[e.exercise.id] ?? 0) + 1;
  }
  final order = {for (var i = 0; i < gymExercises.length; i++) gymExercises[i].id: i};
  final candidates =
      [
        for (final e in gymExercises)
          if (e.category != GymCategory.cardio &&
              e.category != GymCategory.fullBody &&
              e.primary.every(split.muscles.contains) &&
              !e.primary.any((m) => recovery.status(m) == RecoveryStatus.sore))
            e,
      ]..sort((a, b) {
        // What you do most, then what coaches prescribe most, then the rest.
        final byUse = (used[b.id] ?? 0).compareTo(used[a.id] ?? 0);
        if (byUse != 0) return byUse;
        final byRec = _recommendedRank(a).compareTo(_recommendedRank(b));
        return byRec != 0 ? byRec : order[a.id]!.compareTo(order[b.id]!);
      });

  final picked = <GymExercise>[];
  // Chest day can have four chest exercises; a push day only two.
  final perMuscle = (5 / split.muscles.length).ceil().clamp(2, 4);
  // A few exercises at most aimed mainly at the same muscle, so a pull day
  // isn't four kinds of pull-up.
  // Only one version of each movement, so not barbell and dumbbell shrugs.
  bool roomFor(GymExercise e) =>
      !picked.contains(e) &&
      picked.where((p) => p.primary.first == e.primary.first).length < perMuscle &&
      !picked.any((p) => movementOf(p) == movementOf(e));
  for (final m in split.muscles) {
    if (recovery.status(m) == RecoveryStatus.sore) continue;
    final e =
        candidates.where((e) => e.primary.first == m && roomFor(e)).firstOrNull ??
        candidates.where((e) => e.primary.contains(m) && roomFor(e)).firstOrNull;
    if (e != null) picked.add(e);
  }
  for (final e in candidates) {
    if (picked.length >= 5) break;
    if (roomFor(e)) picked.add(e);
  }
  return picked;
}

/// The kind of movement, from the last word of the name: "Barbell shrug" and
/// "Dumbbell shrug" are both "shrug"; "Pull-up" and "Chin-up" differ.
String movementOf(GymExercise e) => e.name.toLowerCase().split(' ').last;

/// Position in its group's recommended list; anything not listed sorts after.
int _recommendedRank(GymExercise e) {
  final i = recommendedIds[e.category]?.indexOf(e.id) ?? -1;
  return i < 0 ? 999 : i;
}

String _list(List<MuscleGroup> muscles) {
  final words = [for (final m in muscles) m.label.toLowerCase()];
  if (words.isEmpty) return '';
  if (words.length == 1) return words.single;
  return '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}';
}

String _cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Whole calendar days from [a] to [b].
int _daysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// Calendar days that had training, newest first, each with the sets each
/// muscle got (a full set for main muscles, half for helpers).
List<(DateTime, Map<MuscleGroup, double>, Set<String>)> _trainingDays(
  List<TrainingEvent> events,
  DateTime now,
) {
  final byDay = <DateTime, (Map<MuscleGroup, double>, Set<String>)>{};
  for (final e in events) {
    if (e.at.isAfter(now) || now.difference(e.at) > const Duration(days: 21)) continue;
    final day = DateTime(e.at.year, e.at.month, e.at.day);
    final (sets, ids) = byDay.putIfAbsent(day, () => (<MuscleGroup, double>{}, <String>{}));
    ids.add(e.exercise.id);
    for (final m in MuscleGroup.values) {
      final n = e.setsFor(m);
      if (n > 0) sets[m] = (sets[m] ?? 0) + n;
    }
  }
  final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
  return [for (final d in days) (d, byDay[d]!.$1, byDay[d]!.$2)];
}

/// Which of [options] a day's training was: the one holding the biggest
/// share of its sets, when that is at least half.
DaySplit? _classify(Map<MuscleGroup, double> sets, List<DaySplit> options) {
  final total = sets.values.fold(0.0, (a, b) => a + b);
  if (total == 0) return null;
  DaySplit? best;
  var bestShare = 0.0;
  for (final o in options) {
    final share = o.muscles.fold(0.0, (a, m) => a + (sets[m] ?? 0)) / total;
    if (share > bestShare) (best, bestShare) = (o, share);
  }
  return bestShare >= 0.5 ? best : null;
}

String _dayName(DateTime day, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final ago = today.difference(day).inDays;
  if (ago == 0) return 'today';
  if (ago == 1) return 'yesterday';
  const names = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  return ago < 7 ? names[day.weekday - 1] : '$ago days ago';
}

/// Sore muscles among [muscles].
List<MuscleGroup> _soreIn(RecoveryMap recovery, Iterable<MuscleGroup> muscles) => [
  for (final m in muscles.toSet())
    if (recovery.status(m) == RecoveryStatus.sore) m,
];

TrainSuggestion _rest(RecoveryMap recovery, String why) {
  final hardest = recovery.muscles.values.toList()
    ..sort((a, b) => b.hoursToFresh.compareTo(a.hoursToFresh));
  return TrainSuggestion(
    title: 'Rest day',
    reason:
        '$why ${_cap(hardest.first.muscle.label)} needs '
        '${recoveryTimeText(hardest.first.hoursToFresh)}. A walk or light cardio is fine.',
    split: null,
    exercises: const [],
  );
}

/// The next day of a fixed split, after the last one you did. If its
/// muscles are still sore, the next day in order that isn't.
TrainSuggestion _nextInSplit(
  TrainingSplit split,
  RecoveryMap recovery,
  List<TrainingEvent> events,
  List<Routine> routines,
) {
  final now = recovery.now;
  final order = split.days;
  (DateTime, DaySplit)? last;
  for (final (day, sets, _) in _trainingDays(events, now)) {
    final kind = _classify(sets, order);
    if (kind != null) {
      last = (day, kind);
      break;
    }
  }
  final start = last == null ? 0 : (order.indexOf(last.$2) + 1) % order.length;
  final due = order[start];
  final lastText = last == null
      ? 'First day of your ${split.label.toLowerCase()} split.'
      : 'You did ${last.$2.title.toLowerCase()} ${_dayName(last.$1, now)}.';

  for (var i = 0; i < order.length; i++) {
    final day = order[(start + i) % order.length];
    final sore = _soreIn(recovery, day.muscles);
    if (sore.isNotEmpty) continue;
    final reason = day == due
        ? '$lastText Next in your split: ${day.title.toLowerCase()}.'
        : '$lastText ${due.title} is next, but ${_list(_soreIn(recovery, due.muscles))} '
              '${_soreIn(recovery, due.muscles).length == 1 ? 'is' : 'are'} still sore, '
              'so ${day.title.toLowerCase()} today and ${due.title.toLowerCase()} after.';
    return TrainSuggestion(
      title: day.title,
      reason: reason,
      split: day,
      exercises: _pickExercises(day, recovery, events),
      routine: _matchingRoutine(day, recovery, routines),
    );
  }
  return _rest(recovery, '$lastText Every day of your split hits a sore muscle.');
}

/// One of your routines that trains [day]'s muscles without a sore one.
Routine? _matchingRoutine(DaySplit day, RecoveryMap recovery, List<Routine> routines) {
  for (final r in routines) {
    final items = [for (final i in r.items) ?gymExerciseById(i.exerciseId)];
    if (items.length < 2) continue;
    final fits = items.where((e) => e.primary.every(day.muscles.contains)).length;
    final hitsSore = items.any(
      (e) => e.primary.any((m) => recovery.status(m) == RecoveryStatus.sore),
    );
    if (!hitsSore && fits / items.length >= 0.7) return r;
  }
  return null;
}

/// Your saved routines in order: the one after the last you did, or the
/// next that doesn't hit a sore muscle.
TrainSuggestion _nextRoutine(
  RecoveryMap recovery,
  List<TrainingEvent> events,
  List<Routine> routines,
) {
  final now = recovery.now;
  List<GymExercise> exercisesOf(Routine r) => [
    for (final i in r.items) ?gymExerciseById(i.exerciseId),
  ];
  // A day matches a routine when it has at least half its exercises.
  (DateTime, int)? last;
  for (final (day, _, ids) in _trainingDays(events, now)) {
    var best = -1;
    var bestShare = 0.0;
    for (var i = 0; i < routines.length; i++) {
      final want = exercisesOf(routines[i]).map((e) => e.id).toSet();
      if (want.isEmpty) continue;
      final share = want.where(ids.contains).length / want.length;
      if (share > bestShare) (best, bestShare) = (i, share);
    }
    if (bestShare >= 0.5) {
      last = (day, best);
      break;
    }
  }
  final start = last == null ? 0 : (last.$2 + 1) % routines.length;
  final due = routines[start];
  final lastText = last == null
      ? 'Starting your routines from the top.'
      : 'You did ${routines[last.$2].name} ${_dayName(last.$1, now)}.';
  for (var i = 0; i < routines.length; i++) {
    final r = routines[(start + i) % routines.length];
    final exercises = exercisesOf(r);
    if (exercises.isEmpty) continue;
    final sore = _soreIn(recovery, exercises.expand((e) => e.primary));
    if (sore.isNotEmpty) continue;
    // The day type it is closest to, for the muscles text and the widget.
    final sets = <MuscleGroup, double>{
      for (final e in exercises)
        for (final m in e.primary) m: 1,
    };
    final kind = _classify(sets, DaySplit.values) ?? DaySplit.push;
    return TrainSuggestion(
      title: r.name,
      reason: r == due
          ? '$lastText Next in your routines: ${r.name}.'
          : '$lastText ${due.name} is next, but it works sore muscles, so ${r.name} today.',
      split: kind,
      exercises: exercises,
      routine: r,
    );
  }
  return _rest(recovery, '$lastText Every routine works a sore muscle.');
}
