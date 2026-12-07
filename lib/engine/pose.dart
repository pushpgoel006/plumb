import 'geometry.dart';

/// The body points the app uses. A subset of the 33 points the pose model returns.
enum Joint {
  nose,
  leftShoulder,
  rightShoulder,
  leftElbow,
  rightElbow,
  leftWrist,
  rightWrist,
  leftHip,
  rightHip,
  leftKnee,
  rightKnee,
  leftAnkle,
  rightAnkle,
}

enum Side { left, right }

/// A joint without a side, so one exercise rule works for either side of the body.
enum Limb { shoulder, elbow, wrist, hip, knee, ankle }

Joint jointFor(Limb limb, Side side) {
  final left = side == Side.left;
  return switch (limb) {
    Limb.shoulder => left ? Joint.leftShoulder : Joint.rightShoulder,
    Limb.elbow => left ? Joint.leftElbow : Joint.rightElbow,
    Limb.wrist => left ? Joint.leftWrist : Joint.rightWrist,
    Limb.hip => left ? Joint.leftHip : Joint.rightHip,
    Limb.knee => left ? Joint.leftKnee : Joint.rightKnee,
    Limb.ankle => left ? Joint.leftAnkle : Joint.rightAnkle,
  };
}

/// One camera frame's worth of body points.
class PoseFrame {
  const PoseFrame({
    required this.points,
    required this.timestamp,
    required this.width,
    required this.height,
  });

  final Map<Joint, Landmark> points;

  /// Time since the camera started, used for smoothing and rep tempo.
  final Duration timestamp;

  /// Upright image size in pixels; landmarks are in this space.
  final double width;
  final double height;

  Landmark? operator [](Joint joint) => points[joint];

  Landmark? limb(Limb limb, Side side) => points[jointFor(limb, side)];
}
