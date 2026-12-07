import 'dart:math' as math;

import '../data/units.dart';
import '../data/workout_store.dart';
import 'activity.dart' show dayOf;
import 'gym_catalog.dart';

/// Estimated one-rep max (Epley): weight × (1 + reps / 30). A single rep is
/// its own max. Null unless both weight and reps were logged.
double? estimatedOneRepMax(LogSet s) {
  final w = s.weightKg, r = s.reps;
  if (w == null || r == null || r <= 0 || w <= 0) return null;
  if (r == 1) return w;
  return w * (1 + r / 30);
}

/// Everything logged for one exercise on one calendar day.
class StrengthSession {
  StrengthSession(this.day, this.sets, {this.hands = 1});

  final DateTime day;
  final List<LogSet> sets;

  /// 2 for dumbbell work logged per hand, so volume counts both dumbbells.
  final int hands;

  Iterable<LogSet> get _weighted => sets.where((s) => s.weightKg != null);

  /// Heaviest set by weight (most reps breaks ties). Null with no weights.
  LogSet? get topSet {
    LogSet? best;
    for (final s in _weighted) {
      if (best == null ||
          s.weightKg! > best.weightKg! ||
          (s.weightKg == best.weightKg && (s.reps ?? 0) > (best.reps ?? 0))) {
        best = s;
      }
    }
    return best;
  }

  double? get bestOneRepMax {
    double? best;
    for (final s in sets) {
      final e = estimatedOneRepMax(s);
      if (e != null && (best == null || e > best)) best = e;
    }
    return best;
  }

  /// Weight × reps summed over sets that have both (both hands for dumbbells).
  double get volume => hands * sets.fold(0.0, (t, s) => t + ((s.weightKg ?? 0) * (s.reps ?? 0)));

  int get totalReps => sets.fold(0, (t, s) => t + (s.reps ?? 0));

  bool get hasWeights => _weighted.isNotEmpty;
}

/// Groups one exercise's log entries into sessions by day, oldest first.
List<StrengthSession> sessionsFrom(Iterable<LogEntry> entries) {
  final byDay = <DateTime, List<LogSet>>{};
  for (final e in entries) {
    byDay.putIfAbsent(dayOf(e.loggedAt), () => []).addAll(e.sets);
  }
  final days = byDay.keys.toList()..sort();
  final ex = entries.isEmpty ? null : gymExerciseById(entries.first.exerciseId);
  final hands = ex != null && ex.perHand && !ex.oneSided ? 2 : 1;
  return [for (final d in days) StrengthSession(d, byDay[d]!, hands: hands)];
}

enum OverloadStatus {
  /// Fewer than two weighted sessions: nothing to compare yet.
  starting,
  progressing,
  holding,
  stalled,
  dropping,
}

/// Whether the load is going up over time, and by how much.
class OverloadTrend {
  const OverloadTrend({
    required this.status,
    required this.message,
    this.changeKg,
    this.changePercent,
    this.since,
  });

  final OverloadStatus status;

  /// Plain sentence for the user.
  final String message;

  /// Change in estimated 1RM (or top weight when reps are missing) from the
  /// first weighted session to the latest.
  final double? changeKg;
  final double? changePercent;
  final DateTime? since;
}

/// Compares sessions to say whether progressive overload is happening.
///
/// Uses estimated 1RM where reps were logged, otherwise top weight.
/// - progressing: the latest session is the best so far, or up on the one before;
/// - stalled: no new best in the last 3 sessions;
/// - dropping: the latest is under 95% of the best of the 3 before it;
/// - holding: anything else.
OverloadTrend overloadTrend(List<StrengthSession> sessions) {
  double? score(StrengthSession s) => s.bestOneRepMax ?? s.topSet?.weightKg;
  final scored = [
    for (final s in sessions)
      if (score(s) case final double v) (s, v),
  ];
  if (scored.length < 2) {
    return const OverloadTrend(
      status: OverloadStatus.starting,
      message: 'Log this with weights a couple more times to see your overload trend.',
    );
  }

  final first = scored.first, last = scored.last;
  final change = last.$2 - first.$2;
  final pct = change / first.$2 * 100;
  final weeks = math.max(1, (last.$1.day.difference(first.$1.day).inDays / 7).round());
  final span = weeks == 1 ? '1 week' : '$weeks weeks';
  final bestBefore = scored.sublist(0, scored.length - 1).map((e) => e.$2).reduce(math.max);
  final recent = scored.sublist(math.max(0, scored.length - 4), scored.length - 1);
  final recentBest = recent.map((e) => e.$2).reduce(math.max);
  final allTimeBest = scored.map((e) => e.$2).reduce(math.max);
  // Matching the best again isn't progress: count from when it was first set.
  final bestIndex = scored.indexWhere((e) => e.$2 == allTimeBest);
  final sessionsSinceBest = scored.length - 1 - bestIndex;

  final OverloadStatus status;
  final String message;
  if (last.$2 > bestBefore) {
    status = OverloadStatus.progressing;
    message = change > 0
        ? '${formatWeightChange(change)} (${pct.toStringAsFixed(0)}%) in $span. Overload is on track.'
        : 'New best today. Keep adding a little weight or a rep each session.';
  } else if (last.$2 < recentBest * 0.95) {
    status = OverloadStatus.dropping;
    message = 'Down from your recent best. Check sleep and recovery, or take a lighter week.';
  } else if (sessionsSinceBest >= 3) {
    status = OverloadStatus.stalled;
    message =
        'No new best in $sessionsSinceBest sessions. Try one more rep per set, or a '
        'small jump like ${formatWeight(2.5)}.';
  } else {
    status = OverloadStatus.holding;
    message = change > 0
        ? '${formatWeightChange(change)} (${pct.toStringAsFixed(0)}%) in $span. Holding steady lately.'
        : 'Holding steady. Aim to beat ${formatWeight(bestBefore)} next time.';
  }
  return OverloadTrend(
    status: status,
    message: message,
    changeKg: change,
    changePercent: pct,
    since: first.$1.day,
  );
}

enum PrKind {
  heaviest('Heaviest weight'),
  oneRepMax('Best estimated 1RM'),
  repsAtWeight('Most reps at this weight'),
  volume('Most volume in a session');

  const PrKind(this.label);
  final String label;
}

class PersonalRecord {
  const PersonalRecord(this.kind, this.text);
  final PrKind kind;

  /// "65 kg × 8", "82 kg", "1,560 kg".
  final String text;
}

/// Records [latest] beats compared with all earlier sessions.
///
/// Nothing counts as a record the first time an exercise is logged with
/// weights: there's nothing to beat yet.
List<PersonalRecord> newRecords(List<StrengthSession> earlier, StrengthSession latest) {
  final before = earlier.where((s) => s.hasWeights).toList();
  if (before.isEmpty || !latest.hasWeights) return const [];
  final records = <PersonalRecord>[];

  final top = latest.topSet!;
  final prevHeaviest = before.map((s) => s.topSet!.weightKg!).reduce(math.max);
  if (top.weightKg! > prevHeaviest) {
    records.add(PersonalRecord(PrKind.heaviest, top.text));
  }

  final e1 = latest.bestOneRepMax;
  final prevE1 = [for (final s in before) ?s.bestOneRepMax];
  if (e1 != null && prevE1.isNotEmpty && e1 > prevE1.reduce(math.max) + 0.01) {
    records.add(PersonalRecord(PrKind.oneRepMax, formatWeight(e1.roundToDouble())));
  }

  // More reps than ever at a weight already lifted (the heaviest-weight record
  // covers new weights).
  for (final s in latest.sets) {
    final w = s.weightKg, r = s.reps;
    if (w == null || r == null) continue;
    final prevReps = [
      for (final p in before)
        for (final ps in p.sets)
          if (ps.weightKg != null && ps.weightKg! >= w) ?ps.reps,
    ];
    if (prevReps.isNotEmpty && r > prevReps.reduce(math.max)) {
      records.add(PersonalRecord(PrKind.repsAtWeight, s.text));
      break;
    }
  }

  final vol = latest.volume;
  final prevVol = before.map((s) => s.volume).reduce(math.max);
  if (vol > 0 && prevVol > 0 && vol > prevVol) {
    records.add(PersonalRecord(PrKind.volume, formatWeight(vol.roundToDouble())));
  }
  return records;
}

/// Records set by the entry just logged ([newEntryId]), for the celebration.
///
/// Today's session is compared with all earlier days. Records today's earlier
/// entries already set aren't repeated, so logging a second time on the same
/// day only celebrates what's actually new.
List<PersonalRecord> recordsFromNewEntry(List<LogEntry> entries, int newEntryId) {
  final newEntry = entries.where((e) => e.id == newEntryId).firstOrNull;
  if (newEntry == null) return const [];
  final today = dayOf(newEntry.loggedAt);
  final earlier = sessionsFrom(entries.where((e) => dayOf(e.loggedAt).isBefore(today)));
  final todayEntries = entries.where((e) => dayOf(e.loggedAt) == today).toList();
  final withNew = sessionsFrom(todayEntries);
  final without = sessionsFrom(todayEntries.where((e) => e.id != newEntryId));
  if (withNew.isEmpty) return const [];
  final before = without.isEmpty ? const <PersonalRecord>[] : newRecords(earlier, without.single);
  final alreadyKinds = {for (final r in before) r.kind};
  final after = newRecords(earlier, withNew.single);
  return [
    for (final r in after)
      if (!alreadyKinds.contains(r.kind) ||
          before.firstWhere((b) => b.kind == r.kind).text != r.text)
        r,
  ];
}

/// Every record ever set for an exercise, in order, for the detail page.
List<(StrengthSession, PersonalRecord)> recordHistory(List<StrengthSession> sessions) {
  final out = <(StrengthSession, PersonalRecord)>[];
  for (var i = 1; i < sessions.length; i++) {
    for (final r in newRecords(sessions.sublist(0, i), sessions[i])) {
      out.add((sessions[i], r));
    }
  }
  return out;
}
