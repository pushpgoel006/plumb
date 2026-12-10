/// What Bob, the plumb bob on the app icon, says in gym reminders. Cheeky,
/// a bit dramatic, always on your side.
///
/// Placeholders: {workout} today's suggested session ("Chest and triceps"),
/// {streak} weeks in a row the goal was met, {done} and {goal} training days
/// this week and the weekly goal, {left} sessions still needed this week,
/// {gap} days since the last session. A line is only used when its
/// placeholders make sense (no {streak} line without a streak).
library;

enum BobMood {
  /// An ordinary training day.
  normal,

  /// Every remaining planned day is needed to hit the weekly goal.
  onTheLine,

  /// The weekly goal is already met.
  goalMet,

  /// Four or more days since the last session.
  comeback,

  /// Less than a week of history.
  firstWeek,

  /// Two hours after gym time with nothing logged.
  stillOn,

  /// The evening of the last day the goal can still be met.
  streakRisk,
}

const bobLines = <BobMood, List<String>>{
  BobMood.normal: [
    "Bob here. The squat rack asked about you. I said you'd be there in 30. Don't make me a liar.",
    'Gym in 30 minutes. {workout} today. Your future self already said thanks.',
    'Shoes on, bottle filled, excuses left at home. {workout} in 30.',
    '30 minutes to gym time. The weights are not going to lift themselves. I checked.',
    "Today's menu: {workout}. Chef's kiss. Doors open in 30.",
    "Reminder from your muscles: they'd like a word. {workout}, 30 minutes.",
    "{done} of {goal} this week. Let's make it {done}+1. Gym in 30.",
    "Your {streak}-week streak is watching. Don't let it down. {workout} in 30.",
    'Pre-workout? Optional. Showing up? Mandatory. 30 minutes.',
    "Bob's horoscope for you: strong chance of a pump. {workout} in 30.",
    'The barbell called. It misses you. Gym in 30 minutes.',
    "Plan for today: {workout}. Plan for the sofa: later. Go in 30.",
    'One more session closer to the version of you that opens jars for everyone.',
    'Warm-up starts in your head. Gym in 30. {workout} awaits.',
    "Fun fact: nobody ever regretted a workout. Bob's fact-checked it. 30 minutes.",
    "{workout} today. Bring your best reps and your worst playlist.",
    "Clock check: 30 minutes. Muscle check: ready. Bob check: proud already.",
    "Small steps, heavy weights. {workout} in 30.",
    "Your {streak}-week streak would like to become a {streak}+1-week streak. Gym in 30.",
    'Consistency beats intensity. Today, why not both? {workout} in 30.',
    "Bob doesn't have arms. Bob lives through yours. Gym in 30.",
    'Gym bag packed? Water? Attitude? Good. 30 minutes.',
  ],
  BobMood.onTheLine: [
    '{done} of {goal} days. Every session counts now: {workout} in 30 to keep your streak alive.',
    "Your {streak}-week streak is on the line. Bob is pacing nervously. Gym in 30.",
    'Need {left} more this week to hit {goal}. Today is one of them. {workout} in 30.',
    "Streak status: hanging by a dumbbell. Grab it. 30 minutes.",
    "This is the session that saves the week. No pressure. Okay, some pressure. Gym in 30.",
    "{left} to go, and the week won't wait. {workout}, 30 minutes.",
    "Bob has seen this movie. You win in the end, but only if you show up. 30 minutes.",
    "Your streak called. It said 'please'. {workout} in 30.",
    "Skip today and the week slips away. Go today and Bob throws a tiny party. 30 minutes.",
    "{done} down, {left} to go. Today is not optional, says Bob, firmly. Gym in 30.",
    "The streak survives on one thing: you, at the gym, in 30 minutes.",
    "Clutch time. {workout} keeps {streak} weeks going.",
  ],
  BobMood.goalMet: [
    "Goal hit: {done} of {goal}. This one's a bonus round. Bob is weeping with pride.",
    'Week already won. Today is extra credit. {workout} in 30, if you fancy it.',
    "You've done {done} days. Overachiever energy. Bob approves. Gym in 30.",
    "Streak safe for the week. Want to make it look easy? {workout} in 30.",
    'Bonus session unlocked. Light and fun counts too. 30 minutes.',
    "Goal met, ego intact, bonus available. Gym in 30.",
    "{done} sessions this week. Bob is running out of gold stars. Here's another. 30 minutes.",
    "Already at {goal}. Today's about feeling good, not catching up. {workout} in 30.",
    'Extra session or rest day: both are wins. Bob votes gym, obviously.',
    "You hit the goal. Now hit a personal record? Gym in 30.",
  ],
  BobMood.comeback: [
    "It's been {gap} days. No judgement, just open arms and open gym. 30 minutes.",
    "Bob's not mad. Bob's just... holding the barbell alone. {gap} days. See you in 30?",
    'Comeback episode starts in 30 minutes. Main character: you.',
    "{gap} days off is a holiday. Day {gap}+1 is a comeback. Gym in 30.",
    'Your muscles filed a missing person report. Gym in 30 minutes?',
    'Start light, start today. {workout} in 30.',
    "The gym kept your spot warm. Literally, it's the radiator. 30 minutes.",
    'Every streak starts with one session. This one, in 30 minutes.',
    "Bob counted {gap} days. Bob would like to stop counting. Gym in 30.",
    'No need to make up for lost time. Just show up. 30 minutes.',
    "Rust comes off with reps. {workout} in 30.",
    "Welcome back tour, first stop: the gym, in 30 minutes.",
  ],
  BobMood.firstWeek: [
    "First week with Plumb! Bob's excited. Are you? Gym in 30.",
    'New habits are built one session at a time. This is one. {workout} in 30.',
    "Bob here, your plumb bob. I keep things straight, including your training. Gym in 30.",
    "Week one, session {done}+1. The start of something strong. 30 minutes.",
    'Log today and your first streak starts counting. Gym in 30.',
    "Hi! I'm Bob. I'll nag you, lovingly. {workout} in 30.",
    'The hardest part is the first few weeks. You are in them. Go in 30.',
    'Today you train, tomorrow you brag. 30 minutes.',
  ],
  BobMood.stillOn: [
    "Still on for today? {workout} won't do itself.",
    "Bob's not mad. Bob's just... holding the barbell alone.",
    'Gym time came and went. Late counts too. Go now?',
    "Did you forget to log, or forget to go? Bob hopes it's the first one.",
    'A short session beats no session. Even 20 minutes counts.',
    'The day is not over yet. Neither is your chance. Quick session?',
    "Bob checked the log. It's suspiciously empty.",
    'If you trained, log it. If you did not, there is still time.',
    'Couch: 1. You: not yet. Equalise?',
    'Your streak tapped Bob on the shoulder. Bob is tapping you.',
  ],
  BobMood.streakRisk: [
    "Last call: today's the last day to hit {goal} this week. Your {streak}-week streak needs you.",
    'Tonight decides the week. One session and the streak lives.',
    "Bob is not dramatic. Bob is just saying the streak ends at midnight. Go train.",
    "{left} more session to save the week. Doors are still open somewhere.",
    'A quick 30-minute session tonight keeps everything alive.',
    "Streak on life support. Prescription: one workout, tonight.",
    "Bob will be very quiet and very sad if the streak breaks. Just saying.",
    'Even a home workout counts. Push-ups, squats, plank. Save the week.',
  ],
};

/// Fills [line] with [values]; "{done}+1" style sums are worked out.
String fillLine(String line, Map<String, String> values) {
  var out = line.replaceAllMapped(RegExp(r'\{(\w+)\}\+(\d+)'), (m) {
    final v = int.tryParse(values[m[1]] ?? '');
    return v == null ? m[0]! : '${v + int.parse(m[2]!)}';
  });
  values.forEach((k, v) => out = out.replaceAll('{$k}', v));
  return out;
}

/// Whether [line] can be said with [values]: every placeholder it uses has
/// a value, and no streak talk without a streak.
bool lineFits(String line, Map<String, String> values) {
  for (final m in RegExp(r'\{(\w+)\}').allMatches(line)) {
    final v = values[m[1]];
    if (v == null || v.isEmpty) return false;
    if (m[1] == 'streak' && (int.tryParse(v) ?? 0) == 0) return false;
  }
  return true;
}
