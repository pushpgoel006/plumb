import 'dart:convert';

import 'package:intl/intl.dart';

import '../data/workout_store.dart';
import '../gym/gym_catalog.dart';
import 'coach_ai.dart';

/// One exercise of a finished workout, with the time before for comparison.
typedef RecapItem = ({GymExercise exercise, LogEntry today, LogEntry? before});

/// A short review of a finished workout: what went well against last time,
/// and one thing to change next session. Uses only the numbers given.
Future<String> writeWorkoutRecap(
  List<RecapItem> items, {
  required int records,
  required int minutes,
  CoachAi? ai,
}) {
  final data = {
    'minutes': minutes,
    'personal_records_set': records,
    'exercises': [
      for (final i in items)
        {
          'name': i.exercise.name,
          'today': i.today.summary,
          'last_time': i.before == null
              ? 'first time'
              : '${DateFormat('d MMM').format(i.before!.loggedAt)}: ${i.before!.summary}',
        },
    ],
  };
  return (ai ?? CoachAi()).complete(
    temperature: 0.4,
    system:
        'You are the coach in Plumb, a workout app, writing a short recap of the workout '
        'the user just finished. Use only the data given; never invent numbers. Compare '
        'today with last_time for each exercise where it helps (heavier, more reps, fewer). '
        'Mention personal records if any. End with exactly one concrete thing to change or '
        'aim for next session. Under 70 words, plain sentences, no headings or lists, no '
        'greeting.',
    prompt: const JsonEncoder.withIndent(' ').convert(data),
  );
}
