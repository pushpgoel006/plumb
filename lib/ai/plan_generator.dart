import 'dart:convert';

import '../data/routines.dart';
import '../gym/gym_catalog.dart';
import '../gym/muscles.dart';
import 'coach_ai.dart';

enum PlanGoal {
  muscle('Build muscle', 'grow muscle size (hypertrophy)', sets: 3, reps: 10),
  strength('Get stronger', 'get stronger on the main lifts', sets: 4, reps: 5),
  fitness('General fitness', 'stay fit and healthy', sets: 3, reps: 12);

  const PlanGoal(this.label, this.description, {required this.sets, required this.reps});
  final String label;
  final String description;
  final int sets;
  final int reps;
}

class PlanRequest {
  const PlanRequest({required this.days, required this.goal, required this.equipment});

  /// Training days per week, 2 to 6.
  final int days;
  final PlanGoal goal;
  final Set<Equipment> equipment;

  bool allows(GymExercise e) => equipment.contains(e.equipment);
}

class GeneratedPlan {
  const GeneratedPlan({required this.routines, required this.byCoach, this.note});
  final List<Routine> routines;

  /// False when the standard template was used instead of the model.
  final bool byCoach;
  final String? note;
}

/// What each kind of day trains, one entry per exercise slot.
const _dayMuscles = <String, List<MuscleGroup>>{
  'Push': [
    MuscleGroup.chest,
    MuscleGroup.chest,
    MuscleGroup.shoulders,
    MuscleGroup.shoulders,
    MuscleGroup.triceps,
  ],
  'Pull': [
    MuscleGroup.lats,
    MuscleGroup.lats,
    MuscleGroup.traps,
    MuscleGroup.biceps,
    MuscleGroup.biceps,
  ],
  'Legs': [
    MuscleGroup.quads,
    MuscleGroup.hamstrings,
    MuscleGroup.glutes,
    MuscleGroup.quads,
    MuscleGroup.calves,
  ],
  'Upper': [
    MuscleGroup.chest,
    MuscleGroup.lats,
    MuscleGroup.shoulders,
    MuscleGroup.lats,
    MuscleGroup.biceps,
    MuscleGroup.triceps,
  ],
  'Lower': [
    MuscleGroup.quads,
    MuscleGroup.hamstrings,
    MuscleGroup.glutes,
    MuscleGroup.calves,
    MuscleGroup.abs,
  ],
  'Full body': [
    MuscleGroup.quads,
    MuscleGroup.chest,
    MuscleGroup.lats,
    MuscleGroup.shoulders,
    MuscleGroup.hamstrings,
    MuscleGroup.abs,
  ],
};

/// Muscles an exercise's main muscles may come from on each kind of day.
const _dayAllows = <String, Set<MuscleGroup>>{
  'Push': {MuscleGroup.chest, MuscleGroup.shoulders, MuscleGroup.triceps},
  'Pull': {MuscleGroup.lats, MuscleGroup.traps, MuscleGroup.biceps, MuscleGroup.forearms},
  'Legs': {
    MuscleGroup.quads,
    MuscleGroup.hamstrings,
    MuscleGroup.glutes,
    MuscleGroup.calves,
    MuscleGroup.lowerBack,
  },
  'Upper': {
    MuscleGroup.chest,
    MuscleGroup.shoulders,
    MuscleGroup.triceps,
    MuscleGroup.lats,
    MuscleGroup.traps,
    MuscleGroup.biceps,
    MuscleGroup.forearms,
  },
  'Lower': {
    MuscleGroup.quads,
    MuscleGroup.hamstrings,
    MuscleGroup.glutes,
    MuscleGroup.calves,
    MuscleGroup.lowerBack,
    MuscleGroup.abs,
    MuscleGroup.obliques,
  },
  'Full body': {...MuscleGroup.values},
};

/// The standard split for each number of days: (day kind, variant).
const _splits = <int, List<(String, int)>>{
  2: [('Full body', 0), ('Full body', 1)],
  3: [('Push', 0), ('Pull', 0), ('Legs', 0)],
  4: [('Upper', 0), ('Lower', 0), ('Upper', 1), ('Lower', 1)],
  5: [('Push', 0), ('Pull', 0), ('Legs', 0), ('Upper', 1), ('Lower', 1)],
  6: [('Push', 0), ('Pull', 0), ('Legs', 0), ('Push', 1), ('Pull', 1), ('Legs', 1)],
};

/// Exercises the plan may use: allowed equipment, no cardio or full-body moves.
List<GymExercise> planExercises(PlanRequest req) => [
  for (final e in gymExercises)
    if (req.allows(e) && e.category != GymCategory.cardio && e.category != GymCategory.fullBody) e,
];

/// A plan from the standard split, choosing the exercises you already do
/// where they fit. [usage] is how often each exercise id was logged;
/// [lastWeights] the weight you last used for it.
List<Routine> templatePlan(
  PlanRequest req, {
  Map<String, int> usage = const {},
  Map<String, double> lastWeights = const {},
}) {
  final pool = planExercises(req);
  final order = {for (var i = 0; i < gymExercises.length; i++) gymExercises[i].id: i};
  // Exercises for [m] whose main muscles all belong to the day, so a push
  // day never picks up a rowing move.
  List<GymExercise> forMuscle(MuscleGroup m, Set<MuscleGroup> day) {
    final fits = [
      for (final e in pool)
        if (e.primary.every(day.contains)) e,
    ];
    final main = [
      for (final e in fits)
        if (e.primary.first == m) e,
    ];
    final list = main.isNotEmpty
        ? main
        : [
            for (final e in fits)
              if (e.primary.contains(m)) e,
          ];
    return list..sort((a, b) {
      final byUse = (usage[b.id] ?? 0).compareTo(usage[a.id] ?? 0);
      return byUse != 0 ? byUse : order[a.id]!.compareTo(order[b.id]!);
    });
  }

  final days = _splits[req.days.clamp(2, 6)]!;
  final named = <String, int>{};
  return [
    for (final (kind, variant) in days)
      () {
        final chosen = <GymExercise>[];
        final day = _dayAllows[kind]!;
        for (final m in _dayMuscles[kind]!) {
          final options = forMuscle(m, day).where((e) => !chosen.contains(e)).toList();
          if (options.isEmpty) continue;
          // Variant B starts further down the list, so the two days differ.
          chosen.add(options[(variant * 2).clamp(0, options.length - 1)]);
        }
        final count = named[kind] = (named[kind] ?? 0) + 1;
        final repeats = days.where((d) => d.$1 == kind).length > 1;
        return Routine(
          name: repeats ? '$kind ${String.fromCharCode(64 + count)}' : kind,
          source: 'ai',
          items: [
            for (final e in chosen)
              RoutineItem(
                exerciseId: e.id,
                targetSets: req.goal.sets,
                targetReps: req.goal.reps,
                targetWeightKg: lastWeights[e.id],
              ),
          ],
        );
      }(),
  ];
}

/// Adds the template's exercise for any of the day's [muscles] the model's
/// picks don't train as a main muscle, so no day skips part of its job.
List<RoutineItem> _withCoverage(
  List<RoutineItem> items,
  Set<MuscleGroup> muscles,
  List<RoutineItem> template,
) {
  final out = [...items];
  bool covers(MuscleGroup m) =>
      out.any((it) => gymExerciseById(it.exerciseId)!.primary.contains(m));
  for (final m in muscles) {
    if (covers(m)) continue;
    final fill = template
        .where((t) => gymExerciseById(t.exerciseId)!.primary.contains(m))
        .where((t) => !out.any((o) => o.exerciseId == t.exerciseId))
        .firstOrNull;
    if (fill != null) out.add(fill);
  }
  return out.take(8).toList();
}

/// The exercises that fit each day of the standard split for [req]: their
/// main muscles all belong to that day.
List<List<GymExercise>> dayChoices(PlanRequest req) {
  final pool = planExercises(req);
  return [
    for (final (kind, _) in _splits[req.days.clamp(2, 6)]!)
      [
        for (final e in pool)
          if (e.primary.every(_dayAllows[kind]!.contains)) e,
      ],
  ];
}

/// Reads the model's JSON answer for one day: {"exercises":[{"id","sets","reps"}]}.
/// Keeps only exercises from [choices]. Null unless at least three are usable.
List<RoutineItem>? parseDay(
  String text,
  List<GymExercise> choices,
  PlanGoal goal, {
  Map<String, double> lastWeights = const {},
}) {
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    return null;
  }
  if (decoded is! Map || decoded['exercises'] is! List) return null;
  final allowed = {for (final e in choices) e.id};
  final items = <RoutineItem>[];
  for (final x in decoded['exercises'] as List) {
    if (x is! Map) continue;
    final id = x['id'];
    if (id is! String || !allowed.contains(id) || items.any((it) => it.exerciseId == id)) continue;
    int? n(Object? v, int lo, int hi) => v is num ? v.round().clamp(lo, hi) : null;
    items.add(
      RoutineItem(
        exerciseId: id,
        targetSets: n(x['sets'], 1, 6) ?? goal.sets,
        targetReps: n(x['reps'], 1, 30) ?? goal.reps,
        targetWeightKg: lastWeights[id],
      ),
    );
  }
  return items.length >= 3 ? items.take(7).toList() : null;
}

/// Asks the local model to fill in the standard split, one day per request
/// (small models write short, flat JSON far more reliably than a whole week).
/// The app decides what each day trains and which exercises fit it; the model
/// picks, orders and sets the reps, preferring what you already do. Days the
/// model gets wrong, or all of them when the PC can't be reached, come from
/// [templatePlan].
Future<GeneratedPlan> generatePlan(
  PlanRequest req, {
  Map<String, int> usage = const {},
  Map<String, double> lastWeights = const {},
  CoachAi? ai,
}) async {
  final coach = ai ?? CoachAi();
  final template = templatePlan(req, usage: usage, lastWeights: lastWeights);
  final choices = dayChoices(req);
  final split = _splits[req.days.clamp(2, 6)]!;
  final favourites = (usage.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
      .take(12)
      .map((e) => e.key)
      .toList();

  final routines = <Routine>[];
  final seen = <String>{};
  var fromModel = 0;
  var reachable = true;
  for (var i = 0; i < template.length; i++) {
    final kind = split[i].$1;
    List<RoutineItem>? items;
    if (reachable) {
      final earlier = [
        for (final r in routines)
          if (r.name.startsWith(kind)) ...r.items.map((it) => it.exerciseId),
      ];
      try {
        final text = await coach.complete(
          json: true,
          temperature: 0.5,
          system:
              'You choose exercises for one day of a gym plan in Plumb, a workout app. Reply only '
              'with JSON shaped like {"exercises":[{"id":"bench_press","sets":3,"reps":10}]}. Pick '
              '5 exercises, using only ids from the CHOOSE FROM list, exactly as written. Cover '
              'every muscle listed for the day, put big compound lifts first and isolation moves '
              'last, and never repeat an exercise.',
          prompt:
              'Day: ${template[i].name}. Muscles: '
              '${_dayMuscles[kind]!.toSet().map((m) => m.label.toLowerCase()).join(', ')}.\n'
              'Goal: ${req.goal.description}; about ${req.goal.sets} sets of ${req.goal.reps} reps.\n'
              '${favourites.isEmpty ? '' : 'The user already does (use these where they fit): ${favourites.join(', ')}\n'}'
              '${earlier.isEmpty ? '' : 'Already used on another ${kind.toLowerCase()} day, so pick different ones: ${earlier.join(', ')}\n'}'
              'CHOOSE FROM: ${choices[i].map((e) => e.id).join(', ')}',
        );
        items = parseDay(text, choices[i], req.goal, lastWeights: lastWeights);
      } on CoachUnavailable {
        reachable = false;
      }
    }
    final key = items == null ? null : (items.map((it) => it.exerciseId).toList()..sort()).join();
    if (items == null || !seen.add(key!)) {
      routines.add(template[i]);
      continue;
    }
    fromModel++;
    routines.add(
      Routine(
        name: template[i].name,
        source: 'ai',
        items: _withCoverage(items, _dayMuscles[kind]!.toSet(), template[i].items),
      ),
    );
  }

  if (fromModel == 0) {
    return GeneratedPlan(
      routines: template,
      byCoach: false,
      note: reachable
          ? 'The coach\'s answers didn\'t fit, so this plan uses a standard split.'
          : 'Your PC couldn\'t be reached, so this plan uses a standard split.',
    );
  }
  return GeneratedPlan(
    routines: routines,
    byCoach: true,
    note: fromModel < template.length ? 'Some days were filled in from a standard split.' : null,
  );
}
