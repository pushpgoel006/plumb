import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../ai/ai_settings.dart';
import '../ai/coach_ai.dart';
import '../data/workout_store.dart';
import '../gym/activity.dart' show dayOf;
import '../gym/consistency.dart';
import '../gym/recovery.dart';
import '../gym/splits.dart';
import '../gym/suggestion.dart';
import 'bob_lines.dart';

/// The gym reminder setting: when you go, on which days, and whether Bob may
/// send follow-up nudges.
@immutable
class GymReminder {
  const GymReminder({
    this.enabled = false,
    this.minutes = 18 * 60,
    this.days = const {1, 2, 3, 4, 5},
    this.nudges = true,
  });

  final bool enabled;

  /// Gym time, in minutes after midnight. The reminder comes 30 minutes before.
  final int minutes;

  /// Weekdays, Monday = 1 … Sunday = 7.
  final Set<int> days;

  /// "Still on?" two hours after gym time, and the last-call evening nudge.
  final bool nudges;

  GymReminder copyWith({bool? enabled, int? minutes, Set<int>? days, bool? nudges}) => GymReminder(
    enabled: enabled ?? this.enabled,
    minutes: minutes ?? this.minutes,
    days: days ?? this.days,
    nudges: nudges ?? this.nudges,
  );

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'minutes': minutes,
    'days': days.toList()..sort(),
    'nudges': nudges,
  };

  factory GymReminder.fromJson(Map<String, Object?> j) => GymReminder(
    enabled: j['enabled'] == true,
    minutes: (j['minutes'] as num?)?.toInt() ?? 18 * 60,
    days: {for (final d in (j['days'] as List? ?? const [])) (d as num).toInt()},
    nudges: j['nudges'] != false,
  );
}

const _prefsKey = 'gym_reminder';
final gymReminder = ValueNotifier<GymReminder>(const GymReminder());

Future<void> loadGymReminder() async {
  final raw = (await SharedPreferences.getInstance()).getString(_prefsKey);
  if (raw != null) {
    gymReminder.value = GymReminder.fromJson(jsonDecode(raw) as Map<String, Object?>);
  }
}

Future<void> saveGymReminder(GymReminder r) async {
  gymReminder.value = r;
  await (await SharedPreferences.getInstance()).setString(_prefsKey, jsonEncode(r.toJson()));
}

/// One notification to schedule.
class PlannedNote {
  const PlannedNote({required this.id, required this.at, required this.mood, required this.values});
  final int id;
  final DateTime at;
  final BobMood mood;

  /// What the line can say: workout, streak, done, goal, left, gap.
  final Map<String, String> values;
}

/// The next seven days of reminders. Pure, so it can be tested: [trainingDays]
/// are the days you trained (midnight), [workout] today's suggestion.
List<PlannedNote> planReminders(
  GymReminder r, {
  required DateTime now,
  required Set<DateTime> trainingDays,
  required int goal,
  required int streak,
  String workout = '',
}) {
  if (!r.enabled || r.days.isEmpty) return const [];
  final today = dayOf(now);
  final last = trainingDays.isEmpty ? null : trainingDays.reduce((a, b) => a.isAfter(b) ? a : b);
  final first = trainingDays.isEmpty ? null : trainingDays.reduce((a, b) => a.isBefore(b) ? a : b);
  final newcomer = first == null || today.difference(first).inDays < 7;
  final out = <PlannedNote>[];

  for (var i = 0; i < 7; i++) {
    final day = DateTime(today.year, today.month, today.day + i);
    if (!r.days.contains(day.weekday)) continue;
    // Already trained today: nothing to remind about.
    if (i == 0 && trainingDays.contains(today)) continue;

    final weekStart = startOfWeek(day);
    final weekEnd = DateTime(weekStart.year, weekStart.month, weekStart.day + 7);
    final done = trainingDays.where((d) => !d.isBefore(weekStart) && d.isBefore(weekEnd)).length;
    final needed = goal - done;
    final plannedLeft = [
      for (var d = day; d.isBefore(weekEnd); d = DateTime(d.year, d.month, d.day + 1))
        if (r.days.contains(d.weekday)) d,
    ].length;
    final daysLeft = weekEnd.difference(day).inDays;
    final gap = last == null ? 0 : day.difference(last).inDays;

    final mood = needed <= 0
        ? BobMood.goalMet
        : plannedLeft <= needed
        ? BobMood.onTheLine
        : gap >= 4
        ? BobMood.comeback
        : newcomer
        ? BobMood.firstWeek
        : BobMood.normal;
    final values = {
      'workout': i == 0 ? workout : '',
      'streak': '$streak',
      'done': '$done',
      'goal': '$goal',
      'left': '${needed.clamp(0, 7)}',
      'gap': '$gap',
    };

    final gym = DateTime(day.year, day.month, day.day, r.minutes ~/ 60, r.minutes % 60);
    final remind = gym.subtract(const Duration(minutes: 30));
    if (remind.isAfter(now)) {
      out.add(PlannedNote(id: 100 + i, at: remind, mood: mood, values: values));
    }
    if (r.nudges) {
      final still = gym.add(const Duration(hours: 2));
      if (still.isAfter(now) && still.day == day.day) {
        out.add(PlannedNote(id: 200 + i, at: still, mood: BobMood.stillOn, values: values));
      }
      // The last day the goal can still be met: one evening last call.
      final evening = DateTime(day.year, day.month, day.day, 19);
      if (needed > 0 && daysLeft == needed && evening.isAfter(now) && evening.isAfter(still)) {
        out.add(PlannedNote(id: 300 + i, at: evening, mood: BobMood.streakRisk, values: values));
      }
    }
  }
  return out;
}

/// A line for [mood] that fits [values], not one of [used] until all have
/// been said. Returns the line and its index.
(String, int) pickLine(BobMood mood, Map<String, String> values, Set<int> used, Random random) {
  final lines = bobLines[mood]!;
  final fitting = [
    for (var i = 0; i < lines.length; i++)
      if (lineFits(lines[i], values)) i,
  ];
  if (fitting.isEmpty) return (fillLine(lines.first, values), 0);
  var fresh = fitting.where((i) => !used.contains(i)).toList();
  if (fresh.isEmpty) fresh = fitting;
  final i = fresh[random.nextInt(fresh.length)];
  return (fillLine(lines[i], values), i);
}

String titleFor(BobMood mood) => switch (mood) {
  BobMood.normal => 'Gym in 30 minutes',
  BobMood.onTheLine => 'Streak on the line',
  BobMood.goalMet => 'Bonus round',
  BobMood.comeback => 'Comeback time',
  BobMood.firstWeek => 'Week one',
  BobMood.stillOn => 'Still on?',
  BobMood.streakRisk => 'Last call for your streak',
};

final _plugin = FlutterLocalNotificationsPlugin();
bool _ready = false;

Future<void> _init() async {
  if (_ready) return;
  tzdata.initializeTimeZones();
  try {
    tz.setLocalLocation(tz.getLocation((await FlutterTimezone.getLocalTimezone()).identifier));
  } catch (_) {
    tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
  }
  await _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ),
  );
  _ready = true;
}

/// Asks Android for permission to show notifications. True when allowed.
Future<bool> requestReminderPermission() async {
  await _init();
  return await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission() ??
      false;
}

const _details = NotificationDetails(
  android: AndroidNotificationDetails(
    'gym_reminders',
    'Gym reminders',
    channelDescription: 'A nudge 30 minutes before the gym, from Bob.',
    importance: Importance.high,
    priority: Priority.high,
    styleInformation: BigTextStyleInformation(''),
  ),
);

/// Shows one reminder now, so you can meet Bob.
Future<void> previewReminder(WorkoutStore store) async {
  await _init();
  final notes = await _plan(store, preview: true);
  final note = notes.isEmpty
      ? PlannedNote(id: 99, at: DateTime.now(), mood: BobMood.normal, values: const {})
      : notes.first;
  final body = await _line(note, freshFromAi: false);
  await _plugin.show(id: 99, title: titleFor(note.mood), body: body, notificationDetails: _details);
}

/// Replaces the scheduled reminders with fresh ones for the next week. Runs
/// when the app opens and whenever something is logged, so each message
/// reflects the latest week. Failures are ignored.
Future<void> rescheduleReminders(WorkoutStore store) async {
  try {
    await _init();
    for (var id = 100; id < 400; id++) {
      if (id % 100 < 7) await _plugin.cancel(id: id);
    }
    for (final note in await _plan(store)) {
      final body = await _line(note, freshFromAi: note.id == 100 || note.id == 101);
      await _plugin.zonedSchedule(
        id: note.id,
        title: titleFor(note.mood),
        body: body,
        scheduledDate: tz.TZDateTime.from(note.at, tz.local),
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  } catch (_) {}
}

Future<List<PlannedNote>> _plan(WorkoutStore store, {bool preview = false}) async {
  final now = DateTime.now();
  final events = trainingEvents(
    cameraSets: await store.sets(since: now.subtract(const Duration(days: 120)), limit: 5000),
    logEntries: await store.logEntries(since: now.subtract(const Duration(days: 120))),
  );
  final days = {for (final e in events) dayOf(e.at)};
  final c = Consistency.of(days, weeklyGoal.value, now);
  final suggestion = suggestTraining(
    recovery: RecoveryMap.compute(events, now),
    events: events,
    routines: await store.routines(),
    split: trainingSplit.value,
  );
  final r = gymReminder.value;
  return planReminders(
    preview
        ? r.copyWith(
            enabled: true,
            days: {1, 2, 3, 4, 5, 6, 7},
            minutes: (now.hour * 60 + now.minute + 31) % (24 * 60),
          )
        : r,
    now: now,
    trainingDays: days,
    goal: weeklyGoal.value,
    streak: c.streak,
    workout: suggestion.isRest ? '' : suggestion.title,
  );
}

/// The message for [note]: a fresh line from Groq for today's reminder when
/// a key is set, otherwise (or if that fails) one of Bob's written lines,
/// not repeated until the others in its mood have been used.
Future<String> _line(PlannedNote note, {required bool freshFromAi}) async {
  final prefs = await SharedPreferences.getInstance();
  if (freshFromAi && groqKey.value != null) {
    final key = 'bob_ai_${DateFormat('yyyy-MM-dd').format(note.at)}_${note.mood.name}';
    final cached = prefs.getString(key);
    if (cached != null) return cached;
    try {
      final line = (await CoachAi().complete(
        fast: true,
        temperature: 0.9,
        system:
            'You are Bob, the plumb bob mascot of Plumb, a gym app: cheeky, a bit dramatic, '
            'always on the user\'s side, like a witty language-app owl but for the gym. Write '
            'ONE push notification line, under 22 words, nudging them to the gym in 30 '
            'minutes. Use the facts; no emojis, no hashtags, no quotation marks.',
        prompt:
            'Mood: ${note.mood.name}. Facts: ${jsonEncode(note.values)}. '
            '(left = sessions still needed this week, gap = days since last session.)',
      )).trim().replaceAll(RegExp(r'^"|"$'), '');
      if (line.isNotEmpty && line.length < 200) {
        await prefs.setString(key, line);
        return line;
      }
    } catch (_) {}
  }
  final usedKey = 'bob_used_${note.mood.name}';
  final used = {for (final s in prefs.getStringList(usedKey) ?? const <String>[]) int.parse(s)};
  final (text, index) = pickLine(note.mood, note.values, used, Random());
  final fitting = bobLines[note.mood]!.where((l) => lineFits(l, note.values)).length;
  final next = used.length + 1 >= fitting ? <int>{} : {...used, index};
  await prefs.setStringList(usedKey, [for (final i in next) '$i']);
  return text;
}
