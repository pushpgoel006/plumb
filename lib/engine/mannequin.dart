import 'dart:math' as math;

/// A small 3D vector. Y is up, Z is the body's forward direction at rest,
/// X points to the body's left.
class Vec3 {
  const Vec3(this.x, this.y, this.z);

  final double x;
  final double y;
  final double z;

  static const zero = Vec3(0, 0, 0);
  static const up = Vec3(0, 1, 0);
  static const down = Vec3(0, -1, 0);
  static const forward = Vec3(0, 0, 1);
  static const left = Vec3(1, 0, 0);

  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator *(double k) => Vec3(x * k, y * k, z * k);
  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;
  double get length => math.sqrt(dot(this));
  Vec3 get normalized {
    final l = length;
    return l == 0 ? this : this * (1 / l);
  }

  /// Rotation about the X axis. Positive angles turn +Y toward +Z.
  Vec3 rotX(double rad) {
    final c = math.cos(rad), s = math.sin(rad);
    return Vec3(x, y * c - z * s, y * s + z * c);
  }

  /// Rotation about the Y axis. Positive angles turn +Z toward +X.
  Vec3 rotY(double rad) {
    final c = math.cos(rad), s = math.sin(rad);
    return Vec3(x * c + z * s, y, -x * s + z * c);
  }
}

double _rad(double deg) => deg * math.pi / 180;

/// What holds the body up, which decides where the solved skeleton sits.
enum Contact {
  /// Standing: feet on the floor.
  feet,

  /// Plank: hands and toes on the floor. The whole body tilts to fit.
  handsAndFeet,

  /// Hanging: hands fixed on a bar.
  hang,

  /// Lying on a bench (flat or incline): the hips rest at bench height and the
  /// feet reach the floor.
  bench,

  /// Sitting on a seat or machine.
  seated,
}

/// Where a barbell sits in a demo.
enum Barbell {
  none,

  /// In the hands.
  hands,

  /// Across the upper back (back squat).
  back,
}

/// Where a cable comes from in a demo.
enum CableFrom { none, above, front }

/// Which way the forearm folds when the elbow bends.
enum ElbowBend {
  /// Toward the front of the body (curls, rows, push-ups).
  forward,

  /// Toward the head (presses, pull-ups).
  up,
}

/// A body position described by joint angles in degrees, the way a coach
/// would describe it. [Mannequin.solve] turns it into 3D points.
class MannequinPose {
  const MannequinPose({
    this.torsoPitch = 0,
    this.shoulderFlex = 0,
    this.shoulderAbduction = 0,
    this.elbowFlex = 0,
    this.elbowBend = ElbowBend.forward,
    this.thighPitch = 0,
    this.kneeFlex = 0,
  });

  /// Forward lean of the torso from upright.
  final double torsoPitch;

  /// Arm raised forward, measured from hanging along the torso.
  final double shoulderFlex;

  /// Arm raised out to the side.
  final double shoulderAbduction;

  /// 0 = straight arm.
  final double elbowFlex;
  final ElbowBend elbowBend;

  /// Thigh swung forward from straight down.
  final double thighPitch;

  /// 0 = straight leg.
  final double kneeFlex;

  static MannequinPose lerp(MannequinPose a, MannequinPose b, double t) {
    double l(double x, double y) => x + (y - x) * t;
    return MannequinPose(
      torsoPitch: l(a.torsoPitch, b.torsoPitch),
      shoulderFlex: l(a.shoulderFlex, b.shoulderFlex),
      shoulderAbduction: l(a.shoulderAbduction, b.shoulderAbduction),
      elbowFlex: l(a.elbowFlex, b.elbowFlex),
      elbowBend: t < 0.5 ? a.elbowBend : b.elbowBend,
      thighPitch: l(a.thighPitch, b.thighPitch),
      kneeFlex: l(a.kneeFlex, b.kneeFlex),
    );
  }
}

enum MJ {
  head,
  neck,
  pelvis,
  lShoulder,
  rShoulder,
  lElbow,
  rElbow,
  lWrist,
  rWrist,
  lHip,
  rHip,
  lKnee,
  rKnee,
  lAnkle,
  rAnkle,
  lToe,
  rToe,
}

/// Solved 3D joint positions, in metres, with the floor at y = 0.
class Skeleton {
  const Skeleton(this.points);
  final Map<MJ, Vec3> points;
  Vec3 operator [](MJ j) => points[j]!;
}

/// Forward kinematics for a simple adult figure (about 1.75 m tall).
abstract final class Mannequin {
  static const torso = 0.52;
  static const headOffset = 0.17;
  static const headRadius = 0.11;
  static const shoulderHalfWidth = 0.19;
  static const hipHalfWidth = 0.1;
  static const upperArm = 0.29;
  static const forearm = 0.27;
  static const thigh = 0.44;
  static const shin = 0.42;

  /// Height of the pull-up bar.
  static const barHeight = 2.3;

  /// Hip height lying on a bench, and sitting on a seat.
  static const benchHipHeight = 0.55;
  static const seatHipHeight = 0.5;

  static Skeleton solve(MannequinPose pose, Contact contact) {
    switch (contact) {
      case Contact.feet:
        return _sitOnFloor(_bodyFrame(pose, 0));
      case Contact.hang:
        final s = _bodyFrame(pose, 0);
        final lift = barHeight - math.max(s[MJ.lWrist].y, s[MJ.rWrist].y);
        return _translate(s, Vec3(0, lift, 0));
      case Contact.bench:
        return _translate(_bodyFrame(pose, 0), const Vec3(0, benchHipHeight, 0));
      case Contact.seated:
        return _translate(_bodyFrame(pose, 0), const Vec3(0, seatHipHeight, 0));
      case Contact.handsAndFeet:
        // Tilt the body until hands and toes are level, then put both on the floor.
        double gap(double tilt) {
          final s = _bodyFrame(pose, tilt);
          return s[MJ.lWrist].y - s[MJ.lToe].y;
        }

        var lo = _rad(40), hi = _rad(120);
        for (var i = 0; i < 40; i++) {
          final mid = (lo + hi) / 2;
          if ((gap(lo) > 0) == (gap(mid) > 0)) {
            lo = mid;
          } else {
            hi = mid;
          }
        }
        return _sitOnFloor(_bodyFrame(pose, (lo + hi) / 2));
    }
  }

  /// Moves the skeleton so its lowest point rests on the floor.
  static Skeleton _sitOnFloor(Skeleton s) {
    var lowest = double.infinity;
    for (final p in s.points.values) {
      lowest = math.min(lowest, p.y);
    }
    return _translate(s, Vec3(0, -lowest, 0));
  }

  static Skeleton _translate(Skeleton s, Vec3 by) =>
      Skeleton({for (final e in s.points.entries) e.key: e.value + by});

  /// Joint positions relative to the pelvis, with the whole body tilted
  /// forward by [tilt] radians (used for planks).
  static Skeleton _bodyFrame(MannequinPose pose, double tilt) {
    final p = _rad(pose.torsoPitch);
    final t = Vec3.up.rotX(p);
    final f = Vec3.forward.rotX(p);

    final pts = <MJ, Vec3>{MJ.pelvis: Vec3.zero};
    final neck = t * torso;
    pts[MJ.neck] = neck;
    pts[MJ.head] = neck + t * headOffset;

    for (final left in [true, false]) {
      final side = Vec3.left * (left ? 1 : -1);
      final shoulder = neck + side * shoulderHalfWidth - t * 0.04;

      final flexed = Vec3.down.rotX(p - _rad(pose.shoulderFlex));
      final abd = _rad(pose.shoulderAbduction);
      final ua = (flexed * math.cos(abd) + side * math.sin(abd)).normalized;
      final elbow = shoulder + ua * upperArm;

      final toward = pose.elbowBend == ElbowBend.forward ? f : t;
      var w = toward - ua * toward.dot(ua);
      if (w.length < 1e-3) w = f - ua * f.dot(ua);
      w = w.normalized;
      final e = _rad(pose.elbowFlex);
      final fa = ua * math.cos(e) + w * math.sin(e);
      final wrist = elbow + fa * forearm;

      final hip = side * hipHalfWidth;
      final th = Vec3.down.rotX(-_rad(pose.thighPitch));
      final knee = hip + th * thigh;
      final sh = Vec3.down.rotX(-_rad(pose.thighPitch - pose.kneeFlex));
      final ankle = knee + sh * shin;
      final toe = ankle + const Vec3(0, -0.06, 0.15);

      pts[left ? MJ.lShoulder : MJ.rShoulder] = shoulder;
      pts[left ? MJ.lElbow : MJ.rElbow] = elbow;
      pts[left ? MJ.lWrist : MJ.rWrist] = wrist;
      pts[left ? MJ.lHip : MJ.rHip] = hip;
      pts[left ? MJ.lKnee : MJ.rKnee] = knee;
      pts[left ? MJ.lAnkle : MJ.rAnkle] = ankle;
      pts[left ? MJ.lToe : MJ.rToe] = toe;
    }

    if (tilt == 0) return Skeleton(pts);
    return Skeleton({for (final e in pts.entries) e.key: e.value.rotX(tilt)});
  }
}

/// The part of the demo loop the animation is in. Each how-to step names one,
/// so the step being shown is highlighted as the model moves.
enum DemoPhase { start, toward, target, back }

/// How the 3D demo moves for one exercise: from [start] to [target] and back.
class DemoMotion {
  const DemoMotion({
    required this.start,
    required this.target,
    this.contact = Contact.feet,
    this.dumbbells = false,
    this.barbell = Barbell.none,
    this.cable = CableFrom.none,
  });

  final MannequinPose start;
  final MannequinPose target;
  final Contact contact;
  final bool dumbbells;
  final Barbell barbell;
  final CableFrom cable;

  /// The same movement with other props or support, e.g. a camera demo
  /// redone with a barbell.
  DemoMotion copyWith({Contact? contact, bool? dumbbells, Barbell? barbell, CableFrom? cable}) =>
      DemoMotion(
        start: start,
        target: target,
        contact: contact ?? this.contact,
        dumbbells: dumbbells ?? this.dumbbells,
        barbell: barbell ?? this.barbell,
        cable: cable ?? this.cable,
      );

  /// Timeline of one loop, as fractions: hold, move, hold, return, hold.
  static const _holdStart = 0.2, _move = 0.3, _holdTarget = 0.1;

  /// Pose blend (0 = start, 1 = target) and phase at loop position [v] in 0..1.
  static (double, DemoPhase) at(double v) {
    double ease(double x) => (1 - math.cos(math.pi * x.clamp(0, 1))) / 2;
    if (v < _holdStart) return (0, DemoPhase.start);
    v -= _holdStart;
    if (v < _move) return (ease(v / _move), DemoPhase.toward);
    v -= _move;
    if (v < _holdTarget) return (1, DemoPhase.target);
    v -= _holdTarget;
    if (v < _move) return (1 - ease(v / _move), DemoPhase.back);
    return (0, DemoPhase.start);
  }

  /// Loop position in the middle of [phase], for jumping to a step.
  static double middleOf(DemoPhase phase) => switch (phase) {
    DemoPhase.start => 0.1,
    DemoPhase.toward => _holdStart + _move * 0.5,
    DemoPhase.target => _holdStart + _move + _holdTarget * 0.5,
    DemoPhase.back => _holdStart + _move + _holdTarget + _move * 0.5,
  };
}
