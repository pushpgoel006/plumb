import 'mannequin.dart';
import 'pose.dart';

/// Something that can go wrong in a rep, in the words the user hears and reads.
class Fault {
  const Fault({required this.id, required this.cue, required this.summary});

  final String id;

  /// Short instruction, shown on screen and spoken during the set.
  final String cue;

  /// What happened, for the set summary ("Hips sagged").
  final String summary;
}

/// When a form rule is checked.
enum CheckPhase {
  /// Every frame while a rep is in progress.
  throughout,

  /// Once per rep, on the frame closest to the target angle.
  atDeepest,
}

typedef FaultCheck = bool Function(PoseFrame frame, Side side);

class FormRule {
  const FormRule({
    required this.fault,
    required this.check,
    this.phase = CheckPhase.throughout,
    this.blocksRep = false,
    this.minFrames = 4,
  });

  final Fault fault;

  /// Returns true when the fault is present.
  final FaultCheck check;
  final CheckPhase phase;

  /// If true, a rep with this fault counts as short rather than full.
  final bool blocksRep;

  /// For [CheckPhase.throughout]: consecutive frames needed before the fault
  /// is reported, so one noisy frame doesn't trigger a cue.
  final int minFrames;
}

enum Equipment {
  bodyweight('Bodyweight'),
  dumbbells('Dumbbells');

  const Equipment(this.label);
  final String label;
}

/// One line of the how-to instructions, tied to the part of the 3D demo it describes.
class HowToStep {
  const HowToStep(this.phase, this.text);
  final DemoPhase phase;
  final String text;
}

/// Everything the app needs to know about one exercise.
///
/// Every exercise follows the same shape: a joint starts at [startAngle],
/// moves past [targetAngle], and comes back. For most exercises the joint
/// bends (target < start); for presses and raises it opens (target > start).
class ExerciseSpec {
  const ExerciseSpec({
    required this.id,
    required this.name,
    required this.plural,
    required this.muscles,
    required this.equipment,
    required this.angleJoints,
    required this.angleLabel,
    required this.startAngle,
    required this.targetAngle,
    required this.countRule,
    required this.trackedLimbs,
    this.extraJoints = const [],
    required this.rules,
    required this.shallowFault,
    required this.lockoutFault,
    this.minTempo,
    this.tempoFault,
    required this.setupSteps,
    required this.distance,
    required this.inPosition,
    required this.positionCue,
    required this.minPlausibleAngle,
    required this.howTo,
    required this.demo,
  });

  final String id;
  final String name;
  final String plural;
  final String muscles;
  final Equipment equipment;

  /// The three points whose middle angle is measured, e.g. shoulder-elbow-wrist.
  final (Limb, Limb, Limb) angleJoints;

  /// Name of the measured joint, shown under the angle dial.
  final String angleLabel;

  /// Where each rep starts and ends. The joint must return past this angle.
  final double startAngle;

  /// How far each rep must go.
  final double targetAngle;

  /// The counting rule in plain words, shown on the setup screen.
  final String countRule;

  /// Points on one side of the body that must be visible to count.
  final List<Limb> trackedLimbs;

  /// Side-less points that must also be visible (e.g. the nose for pull-ups).
  final List<Joint> extraJoints;

  final List<FormRule> rules;

  /// Reported when the user turns around before reaching [targetAngle].
  final Fault shallowFault;

  /// Reported when the user starts the next rep without returning to [startAngle].
  final Fault lockoutFault;

  /// Full reps quicker than this get [tempoFault]. Null means tempo isn't checked.
  final Duration? minTempo;
  final Fault? tempoFault;

  /// Camera setup, in order.
  final List<String> setupSteps;

  /// How far the phone should be, shown on the setup diagram.
  final String distance;

  /// True when the body is in this exercise's working position. Counting only
  /// starts after this holds for a moment, and a rep in progress is dropped if
  /// it stops holding (the user stood up, walked to the phone, etc.).
  final FaultCheck inPosition;

  /// Shown while waiting for [inPosition].
  final String positionCue;

  /// Joint angles below this come from pose-model noise; those frames are ignored.
  final double minPlausibleAngle;

  /// How to do the exercise, in order, shown under the 3D demo.
  final List<HowToStep> howTo;
  final DemoMotion demo;

  /// True when the joint closes during a rep (push-up, curl); false when it
  /// opens (press, lateral raise).
  bool get closesFirst => targetAngle < startAngle;

  List<Fault> get allFaults => [
    for (final r in rules) r.fault,
    shallowFault,
    lockoutFault,
    ?tempoFault,
  ];

  Fault? faultById(String id) {
    for (final f in allFaults) {
      if (f.id == id) return f;
    }
    return null;
  }
}
