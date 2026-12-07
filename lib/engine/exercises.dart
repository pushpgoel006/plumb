import 'exercise.dart';
import 'geometry.dart';
import 'mannequin.dart';
import 'pose.dart';

// ---------------------------------------------------------------------------
// Shared checks
// ---------------------------------------------------------------------------

/// Torso lean from upright, in degrees (hip → shoulder against vertical).
double? _torsoLean(PoseFrame f, Side s) {
  final hip = f.limb(Limb.hip, s);
  final shoulder = f.limb(Limb.shoulder, s);
  if (hip == null || shoulder == null) return null;
  return angleFromVertical(hip, shoulder);
}

bool _upright(PoseFrame f, Side s) => (_torsoLean(f, s) ?? 90) < 30;

bool _leaningMoreThan(PoseFrame f, Side s, double degrees) => (_torsoLean(f, s) ?? 0) > degrees;

/// Hips above knees above ankles: the person is on their feet.
bool _onFeet(PoseFrame f, Side s) {
  final hip = f.limb(Limb.hip, s);
  final knee = f.limb(Limb.knee, s);
  final ankle = f.limb(Limb.ankle, s);
  if (hip == null || knee == null || ankle == null) return false;
  return hip.y < knee.y && knee.y < ankle.y;
}

/// Upper arm's angle away from hanging straight down, in degrees.
double? _upperArmFromDown(PoseFrame f, Side s) {
  final shoulder = f.limb(Limb.shoulder, s);
  final elbow = f.limb(Limb.elbow, s);
  if (shoulder == null || elbow == null) return null;
  return angleFromVertical(elbow, shoulder);
}

double? _angle(PoseFrame f, Side s, Limb a, Limb b, Limb c) {
  final pa = f.limb(a, s), pb = f.limb(b, s), pc = f.limb(c, s);
  if (pa == null || pb == null || pc == null) return null;
  return angleAt(pa, pb, pc);
}

/// Body-line angle (shoulder-hip-ankle) below which a push-up is no longer straight.
const _straightBody = 160.0;

bool _hipsOffLine(PoseFrame f, Side s, {required bool sagging}) {
  final shoulder = f.limb(Limb.shoulder, s);
  final hip = f.limb(Limb.hip, s);
  final ankle = f.limb(Limb.ankle, s);
  if (shoulder == null || hip == null || ankle == null) return false;
  if (angleAt(shoulder, hip, ankle) >= _straightBody) return false;
  final below = offsetBelowLine(shoulder, ankle, hip) > 0;
  return sagging ? below : !below;
}

const _standingSetup = [
  'Stand the phone at waist height, two to three steps away.',
  'Check your whole body, head to feet, is in the frame.',
];

// ---------------------------------------------------------------------------
// Bodyweight
// ---------------------------------------------------------------------------

final pushUp = ExerciseSpec(
  id: 'push_up',
  name: 'Push-up',
  plural: 'push-ups',
  muscles: 'Chest, triceps, front of the shoulders',
  equipment: Equipment.bodyweight,
  angleJoints: (Limb.shoulder, Limb.elbow, Limb.wrist),
  angleLabel: 'elbow',
  startAngle: 150,
  targetAngle: 95,
  countRule: 'A rep counts when your elbow bends past 95° and straightens past 150°.',
  trackedLimbs: const [Limb.shoulder, Limb.elbow, Limb.wrist, Limb.hip, Limb.ankle],
  rules: [
    FormRule(
      fault: const Fault(
        id: 'push_up.sag',
        cue: 'Squeeze your glutes to lift your hips',
        summary: 'Hips sagged',
      ),
      check: (f, s) => _hipsOffLine(f, s, sagging: true),
    ),
    FormRule(
      fault: const Fault(
        id: 'push_up.pike',
        cue: 'Lower your hips into a straight line',
        summary: 'Hips piked up',
      ),
      check: (f, s) => _hipsOffLine(f, s, sagging: false),
    ),
  ],
  shallowFault: const Fault(
    id: 'push_up.shallow',
    cue: 'Go lower, elbows to 90 degrees',
    summary: 'Stopped above 90 degrees',
  ),
  lockoutFault: const Fault(
    id: 'push_up.lockout',
    cue: 'Straighten your arms at the top',
    summary: 'Arms not straight at the top',
  ),
  setupSteps: const [
    'Prop your phone on the floor ahead of you and a little to one side, screen facing you, so it sees you at an angle.',
    'Move back until your whole body, head to feet, is in the frame.',
    'Get into the top of a push-up and hold still for a second.',
  ],
  distance: '1–1.5 m',
  // Shoulder-to-ankle line within 40° of horizontal.
  inPosition: (f, s) {
    final shoulder = f.limb(Limb.shoulder, s);
    final ankle = f.limb(Limb.ankle, s);
    if (shoulder == null || ankle == null) return false;
    final tilt = angleFromVertical(ankle, shoulder);
    return tilt > 50 && tilt < 130;
  },
  positionCue: 'Get into the top of a push-up and hold still',
  minPlausibleAngle: 35,
  howTo: const [
    HowToStep(
      DemoPhase.start,
      'Hands under your shoulders, slightly wider. Legs straight behind you, on your toes.',
    ),
    HowToStep(
      DemoPhase.start,
      'Squeeze your glutes and brace your stomach so your body is one straight line.',
    ),
    HowToStep(
      DemoPhase.toward,
      'Bend your elbows and lower your chest. Keep elbows about 45° from your sides.',
    ),
    HowToStep(
      DemoPhase.target,
      'Stop when your elbows reach 90° or your chest nearly touches the floor.',
    ),
    HowToStep(
      DemoPhase.back,
      'Push the floor away until your arms are straight. Breathe out as you push.',
    ),
  ],
  demo: const DemoMotion(
    contact: Contact.handsAndFeet,
    start: MannequinPose(shoulderFlex: 90),
    target: MannequinPose(shoulderFlex: 25, elbowFlex: 70),
  ),
);

final squat = ExerciseSpec(
  id: 'squat',
  name: 'Squat',
  plural: 'squats',
  muscles: 'Thighs, glutes',
  equipment: Equipment.bodyweight,
  angleJoints: (Limb.hip, Limb.knee, Limb.ankle),
  angleLabel: 'knee',
  startAngle: 160,
  targetAngle: 100,
  countRule: 'A rep counts when your knee bends past 100° and straightens past 160°.',
  trackedLimbs: const [Limb.shoulder, Limb.hip, Limb.knee, Limb.ankle],
  rules: [
    FormRule(
      fault: const Fault(
        id: 'squat.lean',
        cue: 'Keep your chest up',
        summary: 'Chest dropped forward',
      ),
      phase: CheckPhase.atDeepest,
      check: (f, s) => _leaningMoreThan(f, s, 50),
    ),
  ],
  shallowFault: const Fault(
    id: 'squat.shallow',
    cue: 'Sit lower, thighs level with the floor',
    summary: 'Thighs stayed above level',
  ),
  lockoutFault: const Fault(
    id: 'squat.lockout',
    cue: 'Stand all the way up between reps',
    summary: 'Did not stand fully between reps',
  ),
  setupSteps: const [
    'Stand the phone at waist height, about two steps to your side.',
    'Turn slightly toward the phone so it sees your side, angled a little to the front.',
    'Stand tall, feet shoulder-width apart, and hold still for a second.',
  ],
  distance: '1.5–2 m',
  // Upright: torso no more than 60° from vertical.
  inPosition: (f, s) => (_torsoLean(f, s) ?? 90) < 60,
  positionCue: 'Stand tall and hold still',
  minPlausibleAngle: 40,
  howTo: const [
    HowToStep(DemoPhase.start, 'Feet shoulder-width apart, toes turned out a little. Stand tall.'),
    HowToStep(
      DemoPhase.toward,
      'Push your hips back and bend your knees. Reach your arms forward for balance.',
    ),
    HowToStep(
      DemoPhase.target,
      'Sit until your thighs are level with the floor. Keep your chest up and heels down.',
    ),
    HowToStep(DemoPhase.back, 'Drive through your whole foot to stand back up.'),
  ],
  demo: const DemoMotion(
    start: MannequinPose(),
    target: MannequinPose(torsoPitch: 35, thighPitch: 85, kneeFlex: 105, shoulderFlex: 80),
  ),
);

final pullUp = ExerciseSpec(
  id: 'pull_up',
  name: 'Pull-up',
  plural: 'pull-ups',
  muscles: 'Back, biceps',
  equipment: Equipment.bodyweight,
  angleJoints: (Limb.shoulder, Limb.elbow, Limb.wrist),
  angleLabel: 'elbow',
  startAngle: 150,
  targetAngle: 80,
  countRule:
      'A rep counts when your elbow bends past 80° with your chin over the bar, '
      'and straightens past 150°.',
  trackedLimbs: const [Limb.shoulder, Limb.elbow, Limb.wrist, Limb.hip],
  extraJoints: const [Joint.nose],
  rules: [
    FormRule(
      fault: const Fault(
        id: 'pull_up.chin',
        cue: 'Pull until your chin clears the bar',
        summary: 'Chin stayed below the bar',
      ),
      phase: CheckPhase.atDeepest,
      blocksRep: true,
      check: (f, s) {
        final nose = f[Joint.nose];
        final wrist = f.limb(Limb.wrist, s);
        if (nose == null || wrist == null) return false;
        return nose.y > wrist.y;
      },
    ),
    FormRule(
      fault: const Fault(id: 'pull_up.kip', cue: 'Keep your legs still', summary: 'Swung the legs'),
      check: (f, s) {
        final knee = f.limb(Limb.knee, s);
        if (knee == null || knee.visibility < 0.5) return false;
        return (_angle(f, s, Limb.shoulder, Limb.hip, Limb.knee) ?? 180) < 140;
      },
    ),
  ],
  shallowFault: const Fault(
    id: 'pull_up.shallow',
    cue: 'Pull higher',
    summary: 'Stopped partway up',
  ),
  lockoutFault: const Fault(
    id: 'pull_up.lockout',
    cue: 'Lower all the way to straight arms',
    summary: 'Arms not straight at the bottom',
  ),
  setupSteps: const [
    'Put the phone on the floor 2–3 m in front of the bar, tilted up.',
    'Check the bar and your whole body are in the frame.',
    'Hang with straight arms and hold still for a second.',
  ],
  distance: '2–3 m',
  // Hands above the shoulders: holding the bar.
  inPosition: (f, s) {
    final wrist = f.limb(Limb.wrist, s);
    final shoulder = f.limb(Limb.shoulder, s);
    if (wrist == null || shoulder == null) return false;
    return wrist.y < shoulder.y;
  },
  positionCue: 'Hang from the bar with straight arms',
  minPlausibleAngle: 20,
  howTo: const [
    HowToStep(
      DemoPhase.start,
      'Grip the bar a little wider than your shoulders, palms facing away. Hang with straight arms.',
    ),
    HowToStep(
      DemoPhase.toward,
      'Pull your shoulder blades down, then drive your elbows toward your ribs.',
    ),
    HowToStep(DemoPhase.target, 'Pull until your chin is over the bar. Keep your legs still.'),
    HowToStep(DemoPhase.back, 'Lower under control until your arms are straight again.'),
  ],
  demo: const DemoMotion(
    contact: Contact.hang,
    start: MannequinPose(shoulderAbduction: 165, thighPitch: 10, kneeFlex: 35),
    target: MannequinPose(
      shoulderAbduction: 35,
      elbowFlex: 140,
      elbowBend: ElbowBend.up,
      thighPitch: 10,
      kneeFlex: 35,
    ),
  ),
);

// ---------------------------------------------------------------------------
// Dumbbells
// ---------------------------------------------------------------------------

final bicepCurl = ExerciseSpec(
  id: 'bicep_curl',
  name: 'Bicep curl',
  plural: 'bicep curls',
  muscles: 'Biceps, forearms',
  equipment: Equipment.dumbbells,
  angleJoints: (Limb.shoulder, Limb.elbow, Limb.wrist),
  angleLabel: 'elbow',
  startAngle: 150,
  targetAngle: 65,
  countRule: 'A rep counts when your elbow closes past 65° and opens past 150°.',
  trackedLimbs: const [Limb.shoulder, Limb.elbow, Limb.wrist, Limb.hip],
  rules: [
    FormRule(
      fault: const Fault(
        id: 'bicep_curl.elbow_drift',
        cue: 'Keep your elbow pinned to your side',
        summary: 'Elbow drifted forward',
      ),
      minFrames: 5,
      check: (f, s) => (_upperArmFromDown(f, s) ?? 0) > 35,
    ),
    FormRule(
      fault: const Fault(
        id: 'bicep_curl.swing',
        cue: 'Stand still and let your arm do the work',
        summary: 'Swung the body to lift',
      ),
      check: (f, s) => _leaningMoreThan(f, s, 15),
    ),
  ],
  shallowFault: const Fault(
    id: 'bicep_curl.shallow',
    cue: 'Curl all the way up',
    summary: 'Stopped short of the top',
  ),
  lockoutFault: const Fault(
    id: 'bicep_curl.lockout',
    cue: 'Lower until your arm is straight',
    summary: 'Arm not straight at the bottom',
  ),
  minTempo: const Duration(milliseconds: 1200),
  tempoFault: const Fault(
    id: 'bicep_curl.rushed',
    cue: 'Slow down and lower the weight under control',
    summary: 'Rushed the rep',
  ),
  setupSteps: const [
    ..._standingSetup,
    'Turn side-on to the phone so it sees your elbow from the side.',
    'Stand tall with the dumbbells hanging at your sides and hold still.',
  ],
  distance: '1.5–2 m',
  inPosition: _upright,
  positionCue: 'Stand tall, arms straight at your sides',
  minPlausibleAngle: 15,
  howTo: const [
    HowToStep(
      DemoPhase.start,
      'Stand tall, a dumbbell in each hand, arms straight, palms facing forward.',
    ),
    HowToStep(
      DemoPhase.start,
      'Tuck your elbows against your sides. They stay there the whole set.',
    ),
    HowToStep(DemoPhase.toward, 'Curl the weights up by bending only at the elbow.'),
    HowToStep(DemoPhase.target, 'Squeeze at the top, with the dumbbells near your shoulders.'),
    HowToStep(DemoPhase.back, 'Lower slowly, for about two seconds, until your arms are straight.'),
  ],
  demo: const DemoMotion(
    dumbbells: true,
    start: MannequinPose(elbowFlex: 5),
    target: MannequinPose(elbowFlex: 140),
  ),
);

final shoulderPress = ExerciseSpec(
  id: 'shoulder_press',
  name: 'Shoulder press',
  plural: 'shoulder presses',
  muscles: 'Shoulders, triceps',
  equipment: Equipment.dumbbells,
  angleJoints: (Limb.shoulder, Limb.elbow, Limb.wrist),
  angleLabel: 'elbow',
  startAngle: 100,
  targetAngle: 155,
  countRule: 'A rep counts when your arms straighten past 155° overhead and come back below 100°.',
  trackedLimbs: const [Limb.shoulder, Limb.elbow, Limb.wrist, Limb.hip],
  rules: [
    FormRule(
      fault: const Fault(
        id: 'shoulder_press.lean_back',
        cue: 'Brace your stomach, don\'t lean back',
        summary: 'Leaned back to press',
      ),
      check: (f, s) => _leaningMoreThan(f, s, 15),
    ),
  ],
  shallowFault: const Fault(
    id: 'shoulder_press.shallow',
    cue: 'Press all the way up',
    summary: 'Arms not straight overhead',
  ),
  lockoutFault: const Fault(
    id: 'shoulder_press.lockout',
    cue: 'Lower the weights to shoulder height',
    summary: 'Didn\'t come back down to the shoulders',
  ),
  minTempo: const Duration(milliseconds: 1000),
  tempoFault: const Fault(
    id: 'shoulder_press.rushed',
    cue: 'Control the weights on the way down',
    summary: 'Rushed the rep',
  ),
  setupSteps: const [
    ..._standingSetup,
    'Face the phone, turned slightly to one side.',
    'Hold the dumbbells at shoulder height, palms forward, and hold still.',
  ],
  distance: '2 m',
  // Upright with forearms pointing up (weights at or above the elbows).
  inPosition: (f, s) {
    final wrist = f.limb(Limb.wrist, s);
    final elbow = f.limb(Limb.elbow, s);
    if (wrist == null || elbow == null) return false;
    return _upright(f, s) && wrist.y < elbow.y;
  },
  positionCue: 'Hold the dumbbells at shoulder height',
  minPlausibleAngle: 30,
  howTo: const [
    HowToStep(
      DemoPhase.start,
      'Stand tall, dumbbells at shoulder height, palms forward, elbows below your wrists.',
    ),
    HowToStep(
      DemoPhase.start,
      'Brace your stomach and squeeze your glutes so your back stays flat.',
    ),
    HowToStep(DemoPhase.toward, 'Press the weights straight up.'),
    HowToStep(DemoPhase.target, 'Finish with your arms straight and the weights over your head.'),
    HowToStep(DemoPhase.back, 'Lower slowly back to shoulder height.'),
  ],
  demo: const DemoMotion(
    dumbbells: true,
    start: MannequinPose(shoulderAbduction: 80, elbowFlex: 95, elbowBend: ElbowBend.up),
    target: MannequinPose(shoulderAbduction: 165, elbowFlex: 10, elbowBend: ElbowBend.up),
  ),
);

final lateralRaise = ExerciseSpec(
  id: 'lateral_raise',
  name: 'Lateral raise',
  plural: 'lateral raises',
  muscles: 'Side of the shoulders',
  equipment: Equipment.dumbbells,
  angleJoints: (Limb.hip, Limb.shoulder, Limb.elbow),
  angleLabel: 'shoulder',
  startAngle: 30,
  targetAngle: 80,
  countRule: 'A rep counts when your arm rises past 80° from your side and comes back below 30°.',
  trackedLimbs: const [Limb.shoulder, Limb.elbow, Limb.wrist, Limb.hip],
  rules: [
    FormRule(
      fault: const Fault(
        id: 'lateral_raise.too_high',
        cue: 'Stop at shoulder height',
        summary: 'Raised above the shoulders',
      ),
      phase: CheckPhase.atDeepest,
      check: (f, s) => (_angle(f, s, Limb.hip, Limb.shoulder, Limb.elbow) ?? 0) > 110,
    ),
    FormRule(
      fault: const Fault(
        id: 'lateral_raise.bent_arm',
        cue: 'Keep your arms almost straight',
        summary: 'Bent the elbows too much',
      ),
      minFrames: 5,
      check: (f, s) => (_angle(f, s, Limb.shoulder, Limb.elbow, Limb.wrist) ?? 180) < 130,
    ),
    FormRule(
      fault: const Fault(
        id: 'lateral_raise.swing',
        cue: 'Lift with your shoulders, don\'t swing',
        summary: 'Swung the body to lift',
      ),
      check: (f, s) => _leaningMoreThan(f, s, 15),
    ),
  ],
  shallowFault: const Fault(
    id: 'lateral_raise.shallow',
    cue: 'Raise to shoulder height',
    summary: 'Stopped below shoulder height',
  ),
  lockoutFault: const Fault(
    id: 'lateral_raise.lockout',
    cue: 'Lower all the way to your sides',
    summary: 'Didn\'t lower fully',
  ),
  minTempo: const Duration(milliseconds: 1200),
  tempoFault: const Fault(
    id: 'lateral_raise.rushed',
    cue: 'Lower slowly',
    summary: 'Rushed the rep',
  ),
  setupSteps: const [
    ..._standingSetup,
    'Face the phone straight on, so it sees both arms.',
    'Stand tall with the dumbbells at your sides and hold still.',
  ],
  distance: '2 m',
  inPosition: _upright,
  positionCue: 'Stand tall, arms at your sides',
  minPlausibleAngle: 0,
  howTo: const [
    HowToStep(
      DemoPhase.start,
      'Stand tall, dumbbells at your sides, palms facing in, a slight bend in the elbows.',
    ),
    HowToStep(DemoPhase.toward, 'Raise your arms out to the sides, leading with your elbows.'),
    HowToStep(DemoPhase.target, 'Stop when your arms are level with your shoulders, like a T.'),
    HowToStep(DemoPhase.back, 'Lower slowly back to your sides.'),
  ],
  demo: const DemoMotion(
    dumbbells: true,
    start: MannequinPose(shoulderAbduction: 12, elbowFlex: 15),
    target: MannequinPose(shoulderAbduction: 88, elbowFlex: 15),
  ),
);

final bentOverRow = ExerciseSpec(
  id: 'bent_over_row',
  name: 'Bent-over row',
  plural: 'bent-over rows',
  muscles: 'Upper back, lats, biceps',
  equipment: Equipment.dumbbells,
  angleJoints: (Limb.shoulder, Limb.elbow, Limb.wrist),
  angleLabel: 'elbow',
  startAngle: 150,
  targetAngle: 100,
  countRule: 'A rep counts when your elbow bends past 100° and straightens past 150°.',
  trackedLimbs: const [Limb.shoulder, Limb.elbow, Limb.wrist, Limb.hip],
  rules: [
    FormRule(
      fault: const Fault(
        id: 'bent_over_row.stood_up',
        cue: 'Stay bent over, chest toward the floor',
        summary: 'Stood up during the rep',
      ),
      check: (f, s) => (_torsoLean(f, s) ?? 90) < 35,
    ),
  ],
  shallowFault: const Fault(
    id: 'bent_over_row.shallow',
    cue: 'Pull your elbow up past your back',
    summary: 'Didn\'t pull high enough',
  ),
  lockoutFault: const Fault(
    id: 'bent_over_row.lockout',
    cue: 'Let your arms hang straight between reps',
    summary: 'Arms not straight at the bottom',
  ),
  minTempo: const Duration(milliseconds: 1000),
  tempoFault: const Fault(
    id: 'bent_over_row.rushed',
    cue: 'Pause at the top, then lower slowly',
    summary: 'Rushed the rep',
  ),
  setupSteps: const [
    'Put the phone at knee height, two to three steps to your side.',
    'Check your whole body, head to feet, is in the frame.',
    'Hinge forward with the dumbbells hanging and hold still.',
  ],
  distance: '1.5–2 m',
  // Hinged forward but on your feet.
  inPosition: (f, s) {
    final lean = _torsoLean(f, s);
    if (lean == null) return false;
    return lean > 30 && lean < 100 && _onFeet(f, s);
  },
  positionCue: 'Hinge forward with your arms hanging and hold still',
  minPlausibleAngle: 30,
  howTo: const [
    HowToStep(
      DemoPhase.start,
      'Hold the dumbbells, soften your knees and push your hips back until your chest leans forward.',
    ),
    HowToStep(DemoPhase.start, 'Keep your back flat and let your arms hang straight down.'),
    HowToStep(DemoPhase.toward, 'Pull the weights toward your hips, driving your elbows back.'),
    HowToStep(DemoPhase.target, 'Squeeze your shoulder blades together at the top.'),
    HowToStep(DemoPhase.back, 'Lower until your arms are straight. Your back stays still.'),
  ],
  demo: const DemoMotion(
    dumbbells: true,
    start: MannequinPose(torsoPitch: 60, thighPitch: 15, kneeFlex: 25, shoulderFlex: 60),
    target: MannequinPose(
      torsoPitch: 60,
      thighPitch: 15,
      kneeFlex: 25,
      shoulderFlex: -15,
      elbowFlex: 75,
    ),
  ),
);

final romanianDeadlift = ExerciseSpec(
  id: 'romanian_deadlift',
  name: 'Romanian deadlift',
  plural: 'Romanian deadlifts',
  muscles: 'Hamstrings, glutes, lower back',
  equipment: Equipment.dumbbells,
  angleJoints: (Limb.shoulder, Limb.hip, Limb.knee),
  angleLabel: 'hip',
  startAngle: 160,
  targetAngle: 115,
  countRule: 'A rep counts when your hips hinge past 115° and you stand back up past 160°.',
  trackedLimbs: const [Limb.shoulder, Limb.hip, Limb.knee, Limb.ankle],
  rules: [
    FormRule(
      fault: const Fault(
        id: 'romanian_deadlift.squatting',
        cue: 'Push your hips back, keep your knees soft',
        summary: 'Bent the knees like a squat',
      ),
      phase: CheckPhase.atDeepest,
      check: (f, s) => (_angle(f, s, Limb.hip, Limb.knee, Limb.ankle) ?? 180) < 130,
    ),
  ],
  shallowFault: const Fault(
    id: 'romanian_deadlift.shallow',
    cue: 'Hinge lower, weights to mid-shin',
    summary: 'Didn\'t hinge deep enough',
  ),
  lockoutFault: const Fault(
    id: 'romanian_deadlift.lockout',
    cue: 'Stand all the way up and squeeze your glutes',
    summary: 'Didn\'t stand up fully',
  ),
  minTempo: const Duration(milliseconds: 1500),
  tempoFault: const Fault(
    id: 'romanian_deadlift.rushed',
    cue: 'Lower slowly and feel the stretch',
    summary: 'Rushed the rep',
  ),
  setupSteps: const [
    ..._standingSetup,
    'Turn side-on to the phone so it sees your hips bend.',
    'Stand tall with the dumbbells in front of your thighs and hold still.',
  ],
  distance: '2 m',
  inPosition: _onFeet,
  positionCue: 'Stand tall with the weights in front of your thighs',
  minPlausibleAngle: 40,
  howTo: const [
    HowToStep(
      DemoPhase.start,
      'Stand with feet hip-width apart, dumbbells in front of your thighs, knees slightly bent.',
    ),
    HowToStep(
      DemoPhase.toward,
      'Push your hips back like closing a door with your bum. Slide the weights down your legs.',
    ),
    HowToStep(
      DemoPhase.target,
      'Stop at mid-shin or when you feel a stretch behind your thighs. Back stays flat.',
    ),
    HowToStep(
      DemoPhase.back,
      'Drive your hips forward to stand tall. Squeeze your glutes at the top.',
    ),
  ],
  demo: const DemoMotion(
    dumbbells: true,
    start: MannequinPose(kneeFlex: 10),
    target: MannequinPose(torsoPitch: 75, thighPitch: 15, kneeFlex: 25, shoulderFlex: 75),
  ),
);

final exercises = [
  pushUp,
  squat,
  pullUp,
  bicepCurl,
  shoulderPress,
  lateralRaise,
  bentOverRow,
  romanianDeadlift,
];

ExerciseSpec exerciseById(String id) =>
    exercises.firstWhere((e) => e.id == id, orElse: () => pushUp);
