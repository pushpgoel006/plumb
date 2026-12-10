import '../data/workout_store.dart';
import '../engine/exercise.dart';
import '../engine/exercises.dart';
import '../engine/fatigue.dart';
import '../engine/rep_counter.dart' show RepRecord;
import 'activity.dart' show dayOf;

/// One set of the latest session, for the set-by-set list.
class SetLine {
  const SetLine({required this.fullReps, required this.shortReps, this.score});
  final int fullReps;
  final int shortReps;
  final int? score;
}

/// What the camera has learned about your form on one exercise: the thing
/// to fix first, how deep you go, how fast, where form slips, and the last
/// session set by set. Everything comes from the counted sets and reps.
class FormReport {
  const FormReport({
    required this.spec,
    required this.sets,
    required this.last,
    required this.lastSession,
    this.lastSetReps = const [],
    this.latestScore,
    this.scoreChange,
    this.topFault,
    this.topFaultShare,
    this.depthNow,
    this.depthBefore,
    this.averageRep,
    this.breakdownRep,
  });

  final ExerciseSpec spec;

  /// Camera sets counted in total.
  final int sets;
  final DateTime last;

  /// Average form score of the latest session, and the change from the one
  /// before (null when there is only one).
  final int? latestScore;
  final int? scoreChange;

  /// The most common fault over the last three sessions, and the share of
  /// reps it happened on (0..1).
  final Fault? topFault;
  final double? topFaultShare;

  /// Average depth (% of the full range) over the last 7 days, and before.
  final int? depthNow;
  final int? depthBefore;

  /// Average time per full rep in the last three sessions.
  final Duration? averageRep;

  /// The rep where form usually starts to slip (median over sets of four
  /// reps or more), or null when it holds up or there is too little data.
  final int? breakdownRep;

  final List<SetLine> lastSession;

  /// Every rep of the latest set, in order, for the rep strip.
  final List<RepRecord> lastSetReps;

  /// One report per exercise you have counted, most recent first.
  static List<FormReport> build(List<SavedSet> sets, List<RepRow> reps, DateTime now) {
    final bySpec = <String, List<SavedSet>>{};
    for (final s in sets) {
      bySpec.putIfAbsent(s.exerciseId, () => []).add(s);
    }
    final repsBySet = <int, List<RepRow>>{};
    for (final r in reps) {
      repsBySet.putIfAbsent(r.setId, () => []).add(r);
    }
    final out = <FormReport>[];
    for (final MapEntry(key: id, value: list) in bySpec.entries) {
      final spec = exercises.where((e) => e.id == id).firstOrNull;
      if (spec == null || list.isEmpty) continue;
      list.sort((a, b) => a.startedAt.compareTo(b.startedAt));
      out.add(_one(spec, list, repsBySet, now));
    }
    out.sort((a, b) => b.last.compareTo(a.last));
    return out;
  }

  static FormReport _one(
    ExerciseSpec spec,
    List<SavedSet> sets,
    Map<int, List<RepRow>> repsBySet,
    DateTime now,
  ) {
    // Sessions are calendar days, newest last.
    final byDay = <DateTime, List<SavedSet>>{};
    for (final s in sets) {
      byDay.putIfAbsent(dayOf(s.startedAt), () => []).add(s);
    }
    final days = byDay.keys.toList()..sort();
    int? avgScore(List<SavedSet> ss) {
      final scored = [for (final s in ss) ?s.formScore];
      return scored.isEmpty ? null : (scored.reduce((a, b) => a + b) / scored.length).round();
    }

    final latest = byDay[days.last]!;
    final latestScore = avgScore(latest);
    final previousScore = days.length > 1 ? avgScore(byDay[days[days.length - 2]]!) : null;

    // Reps of the last three sessions.
    final recentDays = days.skip(days.length > 3 ? days.length - 3 : 0).toSet();
    final recentReps = [
      for (final s in sets)
        if (recentDays.contains(dayOf(s.startedAt))) ...?repsBySet[s.id],
    ].map((r) => r.rep).toList();

    Fault? topFault;
    double? share;
    if (recentReps.isNotEmpty) {
      final counts = <String, int>{};
      for (final r in recentReps) {
        for (final f in r.faultIds.toSet()) {
          counts[f] = (counts[f] ?? 0) + 1;
        }
      }
      if (counts.isNotEmpty) {
        final best = counts.entries.reduce((a, b) => b.value > a.value ? b : a);
        topFault = spec.faultById(best.key);
        share = best.value / recentReps.length;
      }
    }

    // Depth: this week against before.
    final weekAgo = now.subtract(const Duration(days: 7));
    final allReps = [for (final s in sets) ...?repsBySet[s.id]];
    final depthNow = averageRomPercent(
      spec,
      allReps.where((r) => !r.setStartedAt.isBefore(weekAgo)).map((r) => r.rep),
    );
    final depthBefore = averageRomPercent(
      spec,
      allReps.where((r) => r.setStartedAt.isBefore(weekAgo)).map((r) => r.rep),
    );

    final full = recentReps.where((r) => r.full).toList();
    final averageRep = full.isEmpty
        ? null
        : Duration(
            milliseconds: (full.fold<int>(0, (t, r) => t + r.duration.inMilliseconds) / full.length)
                .round(),
          );

    // Where form slips: in each set of 4+ reps, the first faulty or short
    // rep after at least two clean ones.
    final slips = <int>[];
    for (final s in sets) {
      final rs = [...?repsBySet[s.id]]..sort((a, b) => a.rep.index.compareTo(b.rep.index));
      if (rs.length < 4) continue;
      var clean = 0;
      for (final r in rs) {
        final bad = !r.rep.full || r.rep.faultIds.isNotEmpty;
        if (!bad) {
          clean++;
        } else if (clean >= 2) {
          slips.add(r.rep.index);
          break;
        } else {
          break;
        }
      }
    }
    slips.sort();
    final breakdown = slips.length >= 2 ? slips[slips.length ~/ 2] : null;

    return FormReport(
      spec: spec,
      sets: sets.length,
      last: sets.last.startedAt,
      latestScore: latestScore,
      scoreChange: latestScore != null && previousScore != null
          ? latestScore - previousScore
          : null,
      topFault: topFault,
      topFaultShare: share,
      depthNow: depthNow,
      depthBefore: depthBefore,
      averageRep: averageRep,
      breakdownRep: breakdown,
      lastSetReps: [
        for (final r in [
          ...?repsBySet[sets.last.id],
        ]..sort((a, b) => a.rep.index.compareTo(b.rep.index)))
          r.rep,
      ],
      lastSession: [
        for (final s in latest)
          SetLine(fullReps: s.fullReps, shortReps: s.shortReps, score: s.formScore),
      ],
    );
  }
}
