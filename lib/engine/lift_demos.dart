import 'exercise.dart';
import 'exercises.dart';
import 'mannequin.dart';
import 'pose.dart';

/// A 3D demo of one gym lift: how the figure moves, which joint to mark, and
/// the how-to steps, each tied to the part of the movement it describes.
class LiftDemo {
  const LiftDemo({required this.motion, required this.joints, required this.steps});

  final DemoMotion motion;

  /// The joint angle the lift is about, marked in orange on the figure.
  final (Limb, Limb, Limb) joints;
  final List<HowToStep> steps;
}

const _elbow = (Limb.shoulder, Limb.elbow, Limb.wrist);
const _hip = (Limb.shoulder, Limb.hip, Limb.knee);
const _knee = (Limb.hip, Limb.knee, Limb.ankle);
const _shoulder = (Limb.hip, Limb.shoulder, Limb.elbow);

const _benchPress = DemoMotion(
  contact: Contact.bench,
  barbell: Barbell.hands,
  start: MannequinPose(torsoPitch: -90, shoulderFlex: 90, thighPitch: 80, kneeFlex: 90),
  target: MannequinPose(
    torsoPitch: -90,
    shoulderFlex: 12,
    shoulderAbduction: 62,
    elbowFlex: 95,
    thighPitch: 80,
    kneeFlex: 90,
  ),
);

const _inclinePress = DemoMotion(
  contact: Contact.bench,
  barbell: Barbell.hands,
  start: MannequinPose(torsoPitch: -55, shoulderFlex: 125, thighPitch: 80, kneeFlex: 90),
  target: MannequinPose(
    torsoPitch: -55,
    shoulderFlex: 45,
    shoulderAbduction: 58,
    elbowFlex: 95,
    thighPitch: 80,
    kneeFlex: 90,
  ),
);

const _benchSteps = [
  HowToStep(
    DemoPhase.start,
    'Lie with your eyes under the bar, feet flat, and squeeze your shoulder blades together.',
  ),
  HowToStep(DemoPhase.start, 'Grip a little wider than your shoulders and hold it over them.'),
  HowToStep(
    DemoPhase.toward,
    'Lower it to the middle of your chest, elbows about 45 to 70 degrees from your sides.',
  ),
  HowToStep(DemoPhase.target, 'Touch lightly. Keep your wrists straight above your elbows.'),
  HowToStep(DemoPhase.back, 'Press up and slightly back until your arms are straight.'),
];

const _inclineSteps = [
  HowToStep(DemoPhase.start, 'Set the bench to about 30 to 45 degrees. Feet flat, chest up.'),
  HowToStep(DemoPhase.start, 'Start with straight arms over your upper chest.'),
  HowToStep(DemoPhase.toward, 'Lower to your upper chest, just under the collarbone.'),
  HowToStep(DemoPhase.target, 'Pause lightly with your forearms vertical.'),
  HowToStep(DemoPhase.back, 'Press straight up over your shoulders.'),
];

const _deadlift = DemoMotion(
  barbell: Barbell.hands,
  start: MannequinPose(torsoPitch: 55, thighPitch: 65, kneeFlex: 75, shoulderFlex: 55),
  target: MannequinPose(),
);

const _backSquat = DemoMotion(
  barbell: Barbell.back,
  start: MannequinPose(shoulderAbduction: 75, elbowFlex: 120, elbowBend: ElbowBend.up),
  target: MannequinPose(
    torsoPitch: 35,
    thighPitch: 85,
    kneeFlex: 105,
    shoulderAbduction: 75,
    elbowFlex: 120,
    elbowBend: ElbowBend.up,
  ),
);

const _skullCrusher = DemoMotion(
  contact: Contact.bench,
  barbell: Barbell.hands,
  start: MannequinPose(torsoPitch: -90, shoulderFlex: 75, thighPitch: 80, kneeFlex: 90),
  target: MannequinPose(
    torsoPitch: -90,
    shoulderFlex: 75,
    elbowFlex: 110,
    elbowBend: ElbowBend.up,
    thighPitch: 80,
    kneeFlex: 90,
  ),
);

const _latPulldown = DemoMotion(
  contact: Contact.seated,
  cable: CableFrom.above,
  start: MannequinPose(shoulderAbduction: 165, thighPitch: 90, kneeFlex: 90),
  target: MannequinPose(
    shoulderAbduction: 40,
    elbowFlex: 125,
    elbowBend: ElbowBend.up,
    thighPitch: 90,
    kneeFlex: 90,
  ),
);

const _seatedRow = DemoMotion(
  contact: Contact.seated,
  cable: CableFrom.front,
  start: MannequinPose(torsoPitch: 12, shoulderFlex: 85, thighPitch: 80, kneeFlex: 25),
  target: MannequinPose(shoulderFlex: -10, elbowFlex: 100, thighPitch: 80, kneeFlex: 25),
);

const _pushdown = DemoMotion(
  cable: CableFrom.above,
  start: MannequinPose(torsoPitch: 8, shoulderFlex: 12, elbowFlex: 100),
  target: MannequinPose(torsoPitch: 8, shoulderFlex: 5, elbowFlex: 5),
);

const _seatedPress = DemoMotion(
  contact: Contact.seated,
  dumbbells: true,
  start: MannequinPose(
    shoulderAbduction: 80,
    elbowFlex: 95,
    elbowBend: ElbowBend.up,
    thighPitch: 90,
    kneeFlex: 90,
  ),
  target: MannequinPose(
    shoulderAbduction: 165,
    elbowFlex: 10,
    elbowBend: ElbowBend.up,
    thighPitch: 90,
    kneeFlex: 90,
  ),
);

const _pushdownSteps = [
  HowToStep(DemoPhase.start, 'Stand close to the cable, elbows pinned to your sides.'),
  HowToStep(DemoPhase.toward, 'Push down until your arms are straight. Only the forearms move.'),
  HowToStep(DemoPhase.target, 'Squeeze the back of your arms for a moment.'),
  HowToStep(DemoPhase.back, 'Let it rise slowly until your forearms are level.'),
];

const _curlBarSteps = [
  HowToStep(DemoPhase.start, 'Stand tall, bar at your thighs, hands shoulder-width apart.'),
  HowToStep(DemoPhase.toward, 'Curl it up. Keep your elbows by your sides; do not swing.'),
  HowToStep(DemoPhase.target, 'Squeeze at the top, just below your shoulders.'),
  HowToStep(DemoPhase.back, 'Lower slowly all the way until your arms are straight.'),
];

final _lifts = <String, LiftDemo>{
  'bench_press': const LiftDemo(motion: _benchPress, joints: _elbow, steps: _benchSteps),
  'dumbbell_bench_press': LiftDemo(
    motion: _benchPress.copyWith(barbell: Barbell.none, dumbbells: true),
    joints: _elbow,
    steps: const [
      HowToStep(DemoPhase.start, 'Lie back with a dumbbell in each hand over your chest.'),
      HowToStep(DemoPhase.toward, 'Lower them to the sides of your chest, elbows angled down.'),
      HowToStep(DemoPhase.target, 'Feel a stretch across your chest. Wrists stay straight.'),
      HowToStep(
        DemoPhase.back,
        'Press up until your arms are straight, dumbbells nearly touching.',
      ),
    ],
  ),
  'incline_bench_press': const LiftDemo(
    motion: _inclinePress,
    joints: _elbow,
    steps: _inclineSteps,
  ),
  'incline_dumbbell_press': LiftDemo(
    motion: _inclinePress.copyWith(barbell: Barbell.none, dumbbells: true),
    joints: _elbow,
    steps: _inclineSteps,
  ),
  'overhead_press': LiftDemo(
    motion: shoulderPress.demo.copyWith(dumbbells: false, barbell: Barbell.hands),
    joints: _elbow,
    steps: const [
      HowToStep(DemoPhase.start, 'Bar on the front of your shoulders, grip just outside them.'),
      HowToStep(DemoPhase.start, 'Squeeze your glutes and brace your stomach.'),
      HowToStep(DemoPhase.toward, 'Press straight up, moving your head back out of the way.'),
      HowToStep(DemoPhase.target, 'Lock out with the bar over the middle of your feet.'),
      HowToStep(DemoPhase.back, 'Lower under control to your shoulders.'),
    ],
  ),
  'seated_dumbbell_press': const LiftDemo(
    motion: _seatedPress,
    joints: _elbow,
    steps: [
      HowToStep(DemoPhase.start, 'Sit with your back against an upright bench.'),
      HowToStep(DemoPhase.start, 'Dumbbells at shoulder height, palms forward.'),
      HowToStep(DemoPhase.toward, 'Press up until your arms are straight.'),
      HowToStep(DemoPhase.target, 'Keep your back on the bench; do not arch.'),
      HowToStep(DemoPhase.back, 'Lower to ear height under control.'),
    ],
  ),
  'barbell_row': LiftDemo(
    motion: bentOverRow.demo.copyWith(dumbbells: false, barbell: Barbell.hands),
    joints: _elbow,
    steps: const [
      HowToStep(DemoPhase.start, 'Hinge at the hips until your back is flat, knees soft.'),
      HowToStep(DemoPhase.start, 'Let the bar hang below your shoulders, arms straight.'),
      HowToStep(DemoPhase.toward, 'Pull it to your lower ribs, elbows driving back.'),
      HowToStep(DemoPhase.target, 'Squeeze your shoulder blades together.'),
      HowToStep(DemoPhase.back, 'Lower slowly without your back rounding or rising.'),
    ],
  ),
  'deadlift': const LiftDemo(
    motion: _deadlift,
    joints: _hip,
    steps: [
      HowToStep(DemoPhase.start, 'Bar over the middle of your feet, shins close to it.'),
      HowToStep(DemoPhase.start, 'Grip just outside your knees. Chest up, back flat.'),
      HowToStep(DemoPhase.toward, 'Push the floor away and stand up, bar close to your legs.'),
      HowToStep(DemoPhase.target, 'Finish tall with hips through. Do not lean back.'),
      HowToStep(DemoPhase.back, 'Hips back first, then bend the knees to lower it.'),
    ],
  ),
  'back_squat': const LiftDemo(
    motion: _backSquat,
    joints: _knee,
    steps: [
      HowToStep(DemoPhase.start, 'Bar across your upper back, feet shoulder-width apart.'),
      HowToStep(DemoPhase.start, 'Brace your stomach and keep your chest up.'),
      HowToStep(DemoPhase.toward, 'Sit down between your heels, knees following your toes.'),
      HowToStep(DemoPhase.target, 'Go until your thighs are level or lower, heels down.'),
      HowToStep(DemoPhase.back, 'Drive up through your whole foot to stand.'),
    ],
  ),
  'stiff_leg_deadlift': LiftDemo(
    motion: romanianDeadlift.demo.copyWith(dumbbells: false, barbell: Barbell.hands),
    joints: _hip,
    steps: const [
      HowToStep(DemoPhase.start, 'Stand tall holding the bar, knees nearly straight.'),
      HowToStep(DemoPhase.toward, 'Push your hips back, sliding the bar down your legs.'),
      HowToStep(DemoPhase.target, 'Stop when you feel a strong hamstring stretch; back flat.'),
      HowToStep(DemoPhase.back, 'Squeeze your glutes to stand back up.'),
    ],
  ),
  'barbell_curl': LiftDemo(
    motion: bicepCurl.demo.copyWith(dumbbells: false, barbell: Barbell.hands),
    joints: _elbow,
    steps: _curlBarSteps,
  ),
  'ez_bar_curl': LiftDemo(
    motion: bicepCurl.demo.copyWith(dumbbells: false, barbell: Barbell.hands),
    joints: _elbow,
    steps: _curlBarSteps,
  ),
  'hammer_curl': LiftDemo(
    motion: bicepCurl.demo,
    joints: _elbow,
    steps: const [
      HowToStep(DemoPhase.start, 'Dumbbells at your sides, palms facing each other.'),
      HowToStep(DemoPhase.toward, 'Curl up, thumbs leading, elbows still.'),
      HowToStep(DemoPhase.target, 'Squeeze at the top.'),
      HowToStep(DemoPhase.back, 'Lower slowly to straight arms.'),
    ],
  ),
  'skull_crusher': const LiftDemo(
    motion: _skullCrusher,
    joints: _elbow,
    steps: [
      HowToStep(DemoPhase.start, 'Lie on a bench, bar held over your forehead, arms straight.'),
      HowToStep(DemoPhase.toward, 'Bend only at the elbows, lowering the bar toward your head.'),
      HowToStep(DemoPhase.target, 'Stop just above your forehead; elbows point up.'),
      HowToStep(DemoPhase.back, 'Straighten your arms without moving your upper arms.'),
    ],
  ),
  'lat_pulldown': const LiftDemo(
    motion: _latPulldown,
    joints: _shoulder,
    steps: [
      HowToStep(DemoPhase.start, 'Sit with your thighs under the pad, wide grip on the bar.'),
      HowToStep(DemoPhase.toward, 'Pull the bar to your upper chest, elbows down and back.'),
      HowToStep(DemoPhase.target, 'Squeeze your back; keep your chest up, no leaning back.'),
      HowToStep(DemoPhase.back, 'Let it up slowly until your arms are straight.'),
    ],
  ),
  'seated_cable_row': const LiftDemo(
    motion: _seatedRow,
    joints: _elbow,
    steps: [
      HowToStep(DemoPhase.start, 'Sit tall, feet on the plate, knees slightly bent.'),
      HowToStep(DemoPhase.toward, 'Pull the handle to your stomach, elbows close to your body.'),
      HowToStep(DemoPhase.target, 'Squeeze your shoulder blades; torso stays upright.'),
      HowToStep(DemoPhase.back, 'Reach forward slowly until your arms are straight.'),
    ],
  ),
  'cable_pushdown': const LiftDemo(motion: _pushdown, joints: _elbow, steps: _pushdownSteps),
  'rope_pushdown': const LiftDemo(motion: _pushdown, joints: _elbow, steps: _pushdownSteps),
  'chin_up': LiftDemo(
    motion: pullUp.demo,
    joints: _shoulder,
    steps: const [
      HowToStep(DemoPhase.start, 'Hang with palms facing you, hands shoulder-width apart.'),
      HowToStep(DemoPhase.toward, 'Pull your chest toward the bar, elbows down.'),
      HowToStep(DemoPhase.target, 'Chin over the bar.'),
      HowToStep(DemoPhase.back, 'Lower all the way to straight arms.'),
    ],
  ),
};

/// The 3D demo for an exercise id: one of the gym lifts above, or a camera
/// exercise's own demo. Null when there is none.
LiftDemo? demoFor(String id) {
  final lift = _lifts[id];
  if (lift != null) return lift;
  for (final spec in exercises) {
    if (spec.id == id) {
      return LiftDemo(motion: spec.demo, joints: spec.angleJoints, steps: spec.howTo);
    }
  }
  return null;
}

/// Ids of the gym lifts with their own demo (not counting camera exercises).
Iterable<String> get liftDemoIds => _lifts.keys;
