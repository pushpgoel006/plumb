import 'dart:math' as math;

import 'workout_store.dart';

/// One finished camera set as a point on the improvement chart.
class SessionPoint {
  const SessionPoint(this.at, this.reps, this.formScore);
  final DateTime at;
  final int reps;
  final int? formScore;
}

/// Overall form, from the most recent sets.
class FormRating {
  const FormRating({required this.score, required this.change, required this.setsUsed});

  /// 0..100, average of the latest [setsUsed] scored sets.
  final int score;

  /// Difference from the sets before those; null when there aren't enough.
  final int? change;
  final int setsUsed;

  String get label => switch (score) {
    >= 90 => 'Excellent',
    >= 75 => 'Good',
    >= 60 => 'Fair',
    _ => 'Needs work',
  };
}

/// Camera-exercise progress for one exercise, or for all of them.
class ProgressSummary {
  ProgressSummary._({required this.trainedDays, required this.sessions, required this.rating});

  /// Calendar days (midnight, local time) with at least one set.
  final Set<DateTime> trainedDays;

  /// Every set, oldest first.
  final List<SessionPoint> sessions;
  final FormRating? rating;

  bool get isEmpty => sessions.isEmpty;

  int get bestReps => sessions.fold(0, (m, s) => math.max(m, s.reps));

  /// Latest set's reps minus the first set's. Null with fewer than two sets.
  int? get repChange => sessions.length < 2 ? null : sessions.last.reps - sessions.first.reps;

  /// How many sets the form rating averages over.
  static const ratingWindow = 5;

  /// [sets] may be in any order.
  factory ProgressSummary.compute({required List<SavedSet> sets}) {
    final ordered = [...sets]..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    final days = {
      for (final s in ordered) DateTime(s.startedAt.year, s.startedAt.month, s.startedAt.day),
    };
    final sessions = [for (final s in ordered) SessionPoint(s.startedAt, s.fullReps, s.formScore)];

    // Form rating: latest scored sets, compared with the ones before.
    final scores = [for (final s in ordered) ?s.formScore];
    FormRating? rating;
    if (scores.isNotEmpty) {
      final latest = scores.sublist(math.max(0, scores.length - ratingWindow));
      final before = scores.sublist(
        math.max(0, scores.length - 2 * ratingWindow),
        scores.length - latest.length,
      );
      int avg(List<int> xs) => (xs.reduce((a, b) => a + b) / xs.length).round();
      rating = FormRating(
        score: avg(latest),
        change: before.isEmpty ? null : avg(latest) - avg(before),
        setsUsed: latest.length,
      );
    }

    return ProgressSummary._(trainedDays: days, sessions: sessions, rating: rating);
  }
}
