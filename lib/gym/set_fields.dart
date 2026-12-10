import 'gym_catalog.dart';

/// One number typed for a set.
enum SetField {
  weight,
  reps,

  /// Time in minutes, for cardio.
  minutes,

  /// Time in seconds, for holds like a plank.
  seconds,

  /// Distance in kilometres, for runs, rides and rows.
  km,

  /// Distance in metres, for swims, sprints and sled pushes.
  meters,
}

/// What a set of [ex] is logged as: one or two fields, in order.
List<SetField> setFieldsFor(GymExercise ex) {
  if (_byId[ex.id] case final f?) return f;
  final bodyweight = ex.equipment == Equipment.bodyweight || ex.equipment == Equipment.band;
  return switch (ex.category) {
    GymCategory.cardio => const [SetField.minutes, SetField.km],
    GymCategory.core || GymCategory.fullBody when bodyweight => const [SetField.reps],
    _ => const [SetField.weight, SetField.reps],
  };
}

/// Whether [ex] is logged with a weight, so drop sets make sense.
bool hasWeight(GymExercise ex) => setFieldsFor(ex).contains(SetField.weight);

const _byId = <String, List<SetField>>{
  'swimming': [SetField.minutes, SetField.meters],
  'stair_climber': [SetField.minutes],
  'jump_rope': [SetField.minutes],
  'battle_ropes': [SetField.seconds],
  'sprints': [SetField.reps, SetField.meters],
  'plank': [SetField.seconds],
  'side_plank': [SetField.seconds],
  'hollow_hold': [SetField.seconds],
  'copenhagen_plank': [SetField.seconds],
  'dead_hang': [SetField.seconds],
  'sled_push': [SetField.weight, SetField.meters],
  'mountain_climber': [SetField.reps],
  'ab_wheel_rollout': [SetField.reps],
};
