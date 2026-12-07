import 'muscles.dart';

enum GymCategory {
  chest('Chest'),
  back('Back'),
  shoulders('Shoulders'),
  arms('Arms'),
  legs('Legs'),
  core('Core'),
  cardio('Cardio'),
  fullBody('Full body');

  const GymCategory(this.label);
  final String label;
}

enum Equipment {
  barbell('Barbell'),
  dumbbell('Dumbbell'),
  cable('Cable'),
  machine('Machine'),
  bodyweight('Bodyweight'),
  kettlebell('Kettlebell'),
  ezBar('EZ bar'),
  smith('Smith machine'),
  band('Band'),
  other('Other');

  const Equipment(this.label);
  final String label;
}

/// One exercise you can log in the gym.
class GymExercise {
  const GymExercise(
    this.id,
    this.name,
    this.category,
    this.equipment,
    this.primary, [
    this.secondary = const [],
  ]);

  final String id;
  final String name;
  final GymCategory category;
  final Equipment equipment;

  /// The muscles the exercise is mainly for. These name the training day.
  final List<MuscleGroup> primary;

  /// Muscles that help. Shown lighter on the body model.
  final List<MuscleGroup> secondary;

  /// True for the exercises the camera can count (same id as the camera spec).
  bool get cameraTracked => cameraExerciseIds.contains(id);

  /// Dumbbell and kettlebell work: the weight is logged per hand, the way
  /// people remember it ("the 17.5s"), and the app shows the total.
  bool get perHand => equipment == Equipment.dumbbell || equipment == Equipment.kettlebell;

  /// One dumbbell or kettlebell at a time (one-arm rows, goblet squats): the
  /// weight is that one weight and there is no total to show.
  bool get oneSided => oneSidedIds.contains(id);

  /// "Works chest; also triceps and shoulders."
  String get musclesText {
    String join(List<MuscleGroup> m) {
      final words = m.map((e) => e.label.toLowerCase()).toList();
      if (words.length <= 1) return words.join();
      return '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}';
    }

    final main = 'Works ${join(primary)}';
    return secondary.isEmpty ? '$main.' : '$main; also ${join(secondary)}.';
  }
}

/// Exercise ids the camera can count; these match the camera specs' ids.
const cameraExerciseIds = {
  'push_up',
  'squat',
  'pull_up',
  'bicep_curl',
  'shoulder_press',
  'lateral_raise',
  'bent_over_row',
  'romanian_deadlift',
};

// Short names keep the catalog readable.
const _chest = MuscleGroup.chest;
const _delts = MuscleGroup.shoulders;
const _traps = MuscleGroup.traps;
const _lats = MuscleGroup.lats;
const _lowBack = MuscleGroup.lowerBack;
const _bi = MuscleGroup.biceps;
const _tri = MuscleGroup.triceps;
const _fore = MuscleGroup.forearms;
const _abs = MuscleGroup.abs;
const _obl = MuscleGroup.obliques;
const _glutes = MuscleGroup.glutes;
const _quads = MuscleGroup.quads;
const _hams = MuscleGroup.hamstrings;
const _calves = MuscleGroup.calves;

const _c = GymCategory.chest;
const _b = GymCategory.back;
const _s = GymCategory.shoulders;
const _a = GymCategory.arms;
const _l = GymCategory.legs;
const _core = GymCategory.core;
const _cardio = GymCategory.cardio;
const _full = GymCategory.fullBody;

const _bb = Equipment.barbell;
const _db = Equipment.dumbbell;
const _cab = Equipment.cable;
const _mach = Equipment.machine;
const _bw = Equipment.bodyweight;
const _kb = Equipment.kettlebell;
const _ez = Equipment.ezBar;
const _smith = Equipment.smith;
const _band = Equipment.band;
const _other = Equipment.other;

const gymExercises = <GymExercise>[
  // Chest
  GymExercise('bench_press', 'Bench press', _c, _bb, [_chest], [_tri, _delts]),
  GymExercise('incline_bench_press', 'Incline bench press', _c, _bb, [_chest], [_delts, _tri]),
  GymExercise('decline_bench_press', 'Decline bench press', _c, _bb, [_chest], [_tri]),
  GymExercise('dumbbell_bench_press', 'Dumbbell bench press', _c, _db, [_chest], [_tri, _delts]),
  GymExercise(
    'incline_dumbbell_press',
    'Incline dumbbell press',
    _c,
    _db,
    [_chest],
    [_delts, _tri],
  ),
  GymExercise('decline_dumbbell_press', 'Decline dumbbell press', _c, _db, [_chest], [_tri]),
  GymExercise(
    'smith_bench_press',
    'Smith machine bench press',
    _c,
    _smith,
    [_chest],
    [_tri, _delts],
  ),
  GymExercise('chest_press_machine', 'Chest press machine', _c, _mach, [_chest], [_tri, _delts]),
  GymExercise(
    'incline_chest_press_machine',
    'Incline chest press machine',
    _c,
    _mach,
    [_chest],
    [_delts, _tri],
  ),
  GymExercise('dumbbell_fly', 'Dumbbell fly', _c, _db, [_chest], [_delts]),
  GymExercise('incline_dumbbell_fly', 'Incline dumbbell fly', _c, _db, [_chest], [_delts]),
  GymExercise('pec_fly', 'Pec fly (pec deck)', _c, _mach, [_chest], [_delts]),
  GymExercise('cable_crossover', 'Cable crossover', _c, _cab, [_chest], [_delts]),
  GymExercise('low_to_high_cable_fly', 'Low-to-high cable fly', _c, _cab, [_chest], [_delts]),
  GymExercise('push_up', 'Push-up', _c, _bw, [_chest], [_tri, _delts, _abs]),
  GymExercise('wide_push_up', 'Wide push-up', _c, _bw, [_chest], [_delts, _tri]),
  GymExercise('incline_push_up', 'Incline push-up', _c, _bw, [_chest], [_tri, _delts]),
  GymExercise('decline_push_up', 'Decline push-up', _c, _bw, [_chest], [_delts, _tri]),
  GymExercise('chest_dip', 'Chest dip', _c, _bw, [_chest], [_tri, _delts]),
  GymExercise('dumbbell_pullover', 'Dumbbell pullover', _c, _db, [_chest, _lats], [_tri]),
  GymExercise('floor_press', 'Floor press', _c, _bb, [_chest], [_tri]),
  GymExercise('svend_press', 'Svend press', _c, _other, [_chest], [_delts]),
  GymExercise('cable_chest_press', 'Cable chest press', _c, _cab, [_chest], [_tri, _delts]),
  GymExercise('incline_cable_fly', 'Incline cable fly', _c, _cab, [_chest], [_delts]),
  GymExercise('landmine_chest_press', 'Landmine chest press', _c, _bb, [_chest], [_delts, _tri]),

  // Back
  GymExercise(
    'deadlift',
    'Deadlift',
    _b,
    _bb,
    [_lowBack, _glutes, _hams],
    [_traps, _quads, _fore, _lats],
  ),
  GymExercise('pull_up', 'Pull-up', _b, _bw, [_lats], [_bi, _fore, _traps]),
  GymExercise('chin_up', 'Chin-up', _b, _bw, [_lats, _bi], [_fore]),
  GymExercise('assisted_pull_up', 'Assisted pull-up', _b, _mach, [_lats], [_bi]),
  GymExercise('lat_pulldown', 'Lat pulldown', _b, _cab, [_lats], [_bi, _traps]),
  GymExercise('close_grip_lat_pulldown', 'Close-grip lat pulldown', _b, _cab, [_lats], [_bi]),
  GymExercise('straight_arm_pulldown', 'Straight-arm pulldown', _b, _cab, [_lats], [_tri]),
  GymExercise('seated_cable_row', 'Seated cable row', _b, _cab, [_lats, _traps], [_bi, _delts]),
  GymExercise('barbell_row', 'Barbell row', _b, _bb, [_lats, _traps], [_bi, _lowBack, _delts]),
  GymExercise('pendlay_row', 'Pendlay row', _b, _bb, [_lats, _traps], [_bi, _lowBack]),
  GymExercise('bent_over_row', 'Bent-over dumbbell row', _b, _db, [_lats, _traps], [_bi, _delts]),
  GymExercise('one_arm_dumbbell_row', 'One-arm dumbbell row', _b, _db, [_lats], [_bi, _traps]),
  GymExercise('t_bar_row', 'T-bar row', _b, _bb, [_lats, _traps], [_bi, _lowBack]),
  GymExercise(
    'chest_supported_row',
    'Chest-supported row',
    _b,
    _db,
    [_lats, _traps],
    [_bi, _delts],
  ),
  GymExercise('machine_row', 'Machine row', _b, _mach, [_lats, _traps], [_bi]),
  GymExercise('inverted_row', 'Inverted row', _b, _bw, [_lats, _traps], [_bi, _abs]),
  GymExercise('rack_pull', 'Rack pull', _b, _bb, [_lowBack, _traps], [_glutes, _hams, _fore]),
  GymExercise('back_extension', 'Back extension', _b, _bw, [_lowBack], [_glutes, _hams]),
  GymExercise('good_morning', 'Good morning', _b, _bb, [_lowBack, _hams], [_glutes]),
  GymExercise('barbell_shrug', 'Barbell shrug', _b, _bb, [_traps], [_fore]),
  GymExercise('dumbbell_shrug', 'Dumbbell shrug', _b, _db, [_traps], [_fore]),
  GymExercise('face_pull', 'Face pull', _b, _cab, [_delts, _traps], []),
  GymExercise('meadows_row', 'Meadows row', _b, _bb, [_lats], [_traps, _bi]),
  GymExercise('landmine_row', 'Landmine T-bar row', _b, _bb, [_lats, _traps], [_bi]),
  GymExercise(
    'chest_supported_dumbbell_row',
    'Chest-supported dumbbell row',
    _b,
    _db,
    [_lats, _traps],
    [_bi],
  ),
  GymExercise('reverse_hyper', 'Reverse hyper', _b, _mach, [_lowBack, _glutes], [_hams]),
  GymExercise('dead_hang', 'Dead hang', _b, _bw, [_fore], [_lats]),

  // Shoulders
  GymExercise('overhead_press', 'Overhead press', _s, _bb, [_delts], [_tri, _traps, _abs]),
  GymExercise('shoulder_press', 'Dumbbell shoulder press', _s, _db, [_delts], [_tri]),
  GymExercise('arnold_press', 'Arnold press', _s, _db, [_delts], [_tri]),
  GymExercise('machine_shoulder_press', 'Machine shoulder press', _s, _mach, [_delts], [_tri]),
  GymExercise('push_press', 'Push press', _s, _bb, [_delts], [_tri, _quads, _glutes]),
  GymExercise('landmine_press', 'Landmine press', _s, _bb, [_delts, _chest], [_tri]),
  GymExercise('z_press', 'Z press', _s, _bb, [_delts], [_tri, _abs]),
  GymExercise('lateral_raise', 'Lateral raise', _s, _db, [_delts], [_traps]),
  GymExercise('cable_lateral_raise', 'Cable lateral raise', _s, _cab, [_delts], []),
  GymExercise('machine_lateral_raise', 'Machine lateral raise', _s, _mach, [_delts], []),
  GymExercise('front_raise', 'Front raise', _s, _db, [_delts], [_chest]),
  GymExercise('rear_delt_fly', 'Rear delt fly', _s, _db, [_delts], [_traps]),
  GymExercise('reverse_pec_deck', 'Reverse pec deck', _s, _mach, [_delts], [_traps]),
  GymExercise('upright_row', 'Upright row', _s, _bb, [_delts, _traps], [_bi]),
  GymExercise('handstand_push_up', 'Handstand push-up', _s, _bw, [_delts], [_tri, _traps]),
  GymExercise('pike_push_up', 'Pike push-up', _s, _bw, [_delts], [_tri, _chest]),
  GymExercise('seated_dumbbell_press', 'Seated dumbbell press', _s, _db, [_delts], [_tri]),
  GymExercise('cable_rear_delt_fly', 'Cable rear delt fly', _s, _cab, [_delts], [_traps]),
  GymExercise('lu_raise', 'Lu raise', _s, _db, [_delts], [_traps]),

  // Arms
  GymExercise('barbell_curl', 'Barbell curl', _a, _bb, [_bi], [_fore]),
  GymExercise('bicep_curl', 'Dumbbell curl', _a, _db, [_bi], [_fore]),
  GymExercise('ez_bar_curl', 'EZ-bar curl', _a, _ez, [_bi], [_fore]),
  GymExercise('hammer_curl', 'Hammer curl', _a, _db, [_bi, _fore]),
  GymExercise('preacher_curl', 'Preacher curl', _a, _ez, [_bi]),
  GymExercise('concentration_curl', 'Concentration curl', _a, _db, [_bi]),
  GymExercise('incline_dumbbell_curl', 'Incline dumbbell curl', _a, _db, [_bi]),
  GymExercise('cable_curl', 'Cable curl', _a, _cab, [_bi], [_fore]),
  GymExercise('spider_curl', 'Spider curl', _a, _db, [_bi]),
  GymExercise('reverse_curl', 'Reverse curl', _a, _bb, [_fore, _bi]),
  GymExercise('cable_pushdown', 'Cable pushdown', _a, _cab, [_tri]),
  GymExercise('rope_pushdown', 'Rope pushdown', _a, _cab, [_tri]),
  GymExercise('overhead_tricep_extension', 'Overhead tricep extension', _a, _db, [_tri]),
  GymExercise('cable_overhead_extension', 'Cable overhead extension', _a, _cab, [_tri]),
  GymExercise('skull_crusher', 'Skull crusher', _a, _ez, [_tri]),
  GymExercise(
    'close_grip_bench_press',
    'Close-grip bench press',
    _a,
    _bb,
    [_tri],
    [_chest, _delts],
  ),
  GymExercise('tricep_dip', 'Tricep dip', _a, _bw, [_tri], [_chest, _delts]),
  GymExercise('bench_dip', 'Bench dip', _a, _bw, [_tri], [_delts]),
  GymExercise('tricep_kickback', 'Tricep kickback', _a, _db, [_tri]),
  GymExercise('diamond_push_up', 'Diamond push-up', _a, _bw, [_tri], [_chest, _delts]),
  GymExercise('wrist_curl', 'Wrist curl', _a, _db, [_fore]),
  GymExercise('reverse_wrist_curl', 'Reverse wrist curl', _a, _db, [_fore]),
  GymExercise('zottman_curl', 'Zottman curl', _a, _db, [_bi], [_fore]),
  GymExercise('bayesian_curl', 'Bayesian cable curl', _a, _cab, [_bi]),
  GymExercise('rope_hammer_curl', 'Rope hammer curl', _a, _cab, [_bi], [_fore]),
  GymExercise('jm_press', 'JM press', _a, _bb, [_tri], [_chest]),
  GymExercise('farmers_carry', "Farmer's carry", _a, _db, [_fore, _traps], [_abs, _glutes]),

  // Legs
  GymExercise('pendulum_squat', 'Pendulum squat', _l, _mach, [_quads], [_glutes]),
  GymExercise('belt_squat', 'Belt squat', _l, _mach, [_quads, _glutes], [_hams]),
  GymExercise('cable_pull_through', 'Cable pull-through', _l, _cab, [_glutes, _hams], [_lowBack]),
  GymExercise('glute_ham_raise', 'Glute-ham raise', _l, _bw, [_hams], [_glutes, _calves]),
  GymExercise('hip_thrust_machine', 'Hip thrust machine', _l, _mach, [_glutes], [_hams]),
  GymExercise('leg_press_calf_raise', 'Leg press calf raise', _l, _mach, [_calves]),
  GymExercise('back_squat', 'Back squat', _l, _bb, [_quads, _glutes], [_hams, _lowBack, _abs]),
  GymExercise('front_squat', 'Front squat', _l, _bb, [_quads], [_glutes, _abs]),
  GymExercise('squat', 'Bodyweight squat', _l, _bw, [_quads, _glutes], [_hams]),
  GymExercise('goblet_squat', 'Goblet squat', _l, _db, [_quads, _glutes], [_abs]),
  GymExercise('smith_squat', 'Smith machine squat', _l, _smith, [_quads, _glutes], [_hams]),
  GymExercise('hack_squat', 'Hack squat', _l, _mach, [_quads], [_glutes]),
  GymExercise('leg_press', 'Leg press', _l, _mach, [_quads, _glutes], [_hams]),
  GymExercise(
    'bulgarian_split_squat',
    'Bulgarian split squat',
    _l,
    _db,
    [_quads, _glutes],
    [_hams],
  ),
  GymExercise('walking_lunge', 'Walking lunge', _l, _db, [_quads, _glutes], [_hams, _calves]),
  GymExercise('reverse_lunge', 'Reverse lunge', _l, _db, [_quads, _glutes], [_hams]),
  GymExercise('step_up', 'Step-up', _l, _db, [_quads, _glutes], [_hams, _calves]),
  GymExercise('leg_extension', 'Leg extension', _l, _mach, [_quads]),
  GymExercise('lying_leg_curl', 'Lying leg curl', _l, _mach, [_hams], [_calves]),
  GymExercise('seated_leg_curl', 'Seated leg curl', _l, _mach, [_hams]),
  GymExercise('nordic_curl', 'Nordic curl', _l, _bw, [_hams], [_glutes]),
  GymExercise(
    'romanian_deadlift',
    'Romanian deadlift',
    _l,
    _db,
    [_hams, _glutes],
    [_lowBack, _fore],
  ),
  GymExercise('stiff_leg_deadlift', 'Stiff-leg deadlift', _l, _bb, [_hams, _glutes], [_lowBack]),
  GymExercise(
    'sumo_deadlift',
    'Sumo deadlift',
    _l,
    _bb,
    [_glutes, _quads, _hams],
    [_lowBack, _traps],
  ),
  GymExercise('hip_thrust', 'Hip thrust', _l, _bb, [_glutes], [_hams]),
  GymExercise('glute_bridge', 'Glute bridge', _l, _bw, [_glutes], [_hams]),
  GymExercise('cable_kickback', 'Cable glute kickback', _l, _cab, [_glutes], [_hams]),
  GymExercise('hip_abduction', 'Hip abduction machine', _l, _mach, [_glutes]),
  GymExercise('hip_adduction', 'Hip adduction machine', _l, _mach, [_quads]),
  GymExercise('sissy_squat', 'Sissy squat', _l, _bw, [_quads]),
  GymExercise('standing_calf_raise', 'Standing calf raise', _l, _mach, [_calves]),
  GymExercise('seated_calf_raise', 'Seated calf raise', _l, _mach, [_calves]),
  GymExercise('single_leg_calf_raise', 'Single-leg calf raise', _l, _bw, [_calves]),
  GymExercise(
    'kettlebell_swing',
    'Kettlebell swing',
    _l,
    _kb,
    [_glutes, _hams],
    [_lowBack, _delts, _abs],
  ),

  // Core
  GymExercise('plank', 'Plank', _core, _bw, [_abs], [_obl, _delts]),
  GymExercise('side_plank', 'Side plank', _core, _bw, [_obl], [_abs]),
  GymExercise('crunch', 'Crunch', _core, _bw, [_abs]),
  GymExercise('sit_up', 'Sit-up', _core, _bw, [_abs], [_obl]),
  GymExercise('bicycle_crunch', 'Bicycle crunch', _core, _bw, [_abs, _obl]),
  GymExercise('cable_crunch', 'Cable crunch', _core, _cab, [_abs]),
  GymExercise('hanging_leg_raise', 'Hanging leg raise', _core, _bw, [_abs], [_obl, _fore]),
  GymExercise('lying_leg_raise', 'Lying leg raise', _core, _bw, [_abs]),
  GymExercise('russian_twist', 'Russian twist', _core, _bw, [_obl], [_abs]),
  GymExercise('ab_wheel_rollout', 'Ab wheel rollout', _core, _other, [_abs], [_lats, _delts]),
  GymExercise('mountain_climber', 'Mountain climber', _core, _bw, [_abs], [_delts, _quads]),
  GymExercise('dead_bug', 'Dead bug', _core, _bw, [_abs]),
  GymExercise('hollow_hold', 'Hollow hold', _core, _bw, [_abs]),
  GymExercise('v_up', 'V-up', _core, _bw, [_abs]),
  GymExercise('woodchopper', 'Cable woodchopper', _core, _cab, [_obl], [_abs, _delts]),
  GymExercise('pallof_press', 'Pallof press', _core, _band, [_obl, _abs]),
  GymExercise('hanging_knee_raise', 'Hanging knee raise', _core, _bw, [_abs], [_obl, _fore]),
  GymExercise('decline_crunch', 'Decline crunch', _core, _bw, [_abs]),
  GymExercise('copenhagen_plank', 'Copenhagen plank', _core, _bw, [_obl], [_abs]),

  // Cardio
  GymExercise(
    'treadmill_run',
    'Treadmill run',
    _cardio,
    _mach,
    [_quads, _calves],
    [_hams, _glutes],
  ),
  GymExercise('outdoor_run', 'Run', _cardio, _bw, [_quads, _calves], [_hams, _glutes]),
  GymExercise('walk', 'Walk', _cardio, _bw, [_calves], [_quads]),
  GymExercise('cycling', 'Cycling', _cardio, _mach, [_quads], [_hams, _calves, _glutes]),
  GymExercise(
    'rowing_machine',
    'Rowing machine',
    _cardio,
    _mach,
    [_lats, _quads],
    [_bi, _glutes, _hams],
  ),
  GymExercise('elliptical', 'Elliptical', _cardio, _mach, [_quads], [_glutes, _calves]),
  GymExercise('stair_climber', 'Stair climber', _cardio, _mach, [_quads, _glutes], [_calves]),
  GymExercise('jump_rope', 'Jump rope', _cardio, _other, [_calves], [_quads, _delts]),
  GymExercise('battle_ropes', 'Battle ropes', _cardio, _other, [_delts], [_abs, _fore]),
  GymExercise('sprints', 'Sprints', _cardio, _bw, [_quads, _hams, _glutes], [_calves]),
  GymExercise('swimming', 'Swimming', _cardio, _other, [_lats, _delts], [_tri, _abs]),

  // Full body
  GymExercise('burpee', 'Burpee', _full, _bw, [_quads, _chest], [_delts, _tri, _abs]),
  GymExercise('thruster', 'Thruster', _full, _bb, [_quads, _delts], [_glutes, _tri]),
  GymExercise('clean', 'Power clean', _full, _bb, [_glutes, _hams, _traps], [_quads, _lowBack]),
  GymExercise(
    'clean_and_press',
    'Clean and press',
    _full,
    _bb,
    [_delts, _glutes, _hams],
    [_traps, _tri],
  ),
  GymExercise('snatch', 'Snatch', _full, _bb, [_glutes, _hams, _delts], [_traps, _quads]),
  GymExercise(
    'kettlebell_clean',
    'Kettlebell clean',
    _full,
    _kb,
    [_glutes, _hams],
    [_fore, _delts],
  ),
  GymExercise('turkish_get_up', 'Turkish get-up', _full, _kb, [_delts, _abs], [_glutes, _obl]),
  GymExercise('box_jump', 'Box jump', _full, _bw, [_quads, _glutes], [_calves]),
  GymExercise('sled_push', 'Sled push', _full, _other, [_quads, _glutes], [_calves, _delts]),
  GymExercise('man_maker', 'Man maker', _full, _db, [_chest, _delts, _quads], [_lats, _tri]),
];

final _byId = {for (final e in gymExercises) e.id: e};

GymExercise? gymExerciseById(String id) => _byId[id];

/// The lifts most coaches prescribe for each group, shown first under
/// "Recommended". Everything else stays one tap away under "More".
const recommendedIds = <GymCategory, List<String>>{
  GymCategory.chest: [
    'bench_press',
    'incline_dumbbell_press',
    'dumbbell_bench_press',
    'chest_dip',
    'cable_crossover',
    'push_up',
  ],
  GymCategory.back: [
    'pull_up',
    'lat_pulldown',
    'barbell_row',
    'seated_cable_row',
    'one_arm_dumbbell_row',
    'deadlift',
  ],
  GymCategory.shoulders: [
    'overhead_press',
    'seated_dumbbell_press',
    'lateral_raise',
    'cable_lateral_raise',
    'rear_delt_fly',
    'arnold_press',
  ],
  GymCategory.arms: [
    'barbell_curl',
    'incline_dumbbell_curl',
    'hammer_curl',
    'rope_pushdown',
    'overhead_tricep_extension',
    'skull_crusher',
  ],
  GymCategory.legs: [
    'back_squat',
    'romanian_deadlift',
    'leg_press',
    'bulgarian_split_squat',
    'lying_leg_curl',
    'hip_thrust',
    'standing_calf_raise',
  ],
  GymCategory.core: [
    'plank',
    'hanging_leg_raise',
    'cable_crunch',
    'ab_wheel_rollout',
    'pallof_press',
  ],
  GymCategory.cardio: ['treadmill_run', 'cycling', 'rowing_machine', 'stair_climber', 'jump_rope'],
  GymCategory.fullBody: ['thruster', 'clean', 'clean_and_press', 'burpee', 'box_jump'],
};

/// Exercises done one arm (or leg) at a time with a single dumbbell or
/// kettlebell: the weight is that one weight, with no total.
const oneSidedIds = {
  'one_arm_dumbbell_row',
  'concentration_curl',
  'meadows_row',
  'tricep_kickback',
  'single_leg_calf_raise',
  'kettlebell_clean',
  'turkish_get_up',
  'goblet_squat',
  'kettlebell_swing',
  'dumbbell_pullover',
};
