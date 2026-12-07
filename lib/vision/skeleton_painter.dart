import 'package:flutter/material.dart';

import '../engine/pose.dart';
import '../theme/tokens.dart';

const _bones = [
  (Joint.leftShoulder, Joint.rightShoulder),
  (Joint.leftHip, Joint.rightHip),
  (Joint.leftShoulder, Joint.leftHip),
  (Joint.rightShoulder, Joint.rightHip),
  (Joint.leftShoulder, Joint.leftElbow),
  (Joint.leftElbow, Joint.leftWrist),
  (Joint.rightShoulder, Joint.rightElbow),
  (Joint.rightElbow, Joint.rightWrist),
  (Joint.leftHip, Joint.leftKnee),
  (Joint.leftKnee, Joint.leftAnkle),
  (Joint.rightHip, Joint.rightKnee),
  (Joint.rightKnee, Joint.rightAnkle),
];

/// Draws the detected body over the camera preview. Joints the current
/// exercise measures are tape yellow; the rest are thin chalk lines.
class SkeletonPainter extends CustomPainter {
  SkeletonPainter({required this.frame, required this.mirror, this.highlight = const {}});

  final PoseFrame? frame;

  /// True for the front camera, whose preview is shown mirrored.
  final bool mirror;
  final Set<Joint> highlight;

  static const _minVisibility = 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    final f = frame;
    if (f == null || f.width == 0 || f.height == 0) return;

    Offset? at(Joint j) {
      final p = f[j];
      if (p == null || p.visibility < _minVisibility) return null;
      final x = p.x / f.width * size.width;
      return Offset(mirror ? size.width - x : x, p.y / f.height * size.height);
    }

    final scale = size.shortestSide / 400;
    final quiet = Paint()
      ..color = Palette.chalk.withValues(alpha: 0.7)
      ..strokeWidth = 2.5 * scale
      ..strokeCap = StrokeCap.round;
    final loud = Paint()
      ..color = Palette.accent
      ..strokeWidth = 6 * scale
      ..strokeCap = StrokeCap.round;

    for (final (a, b) in _bones) {
      final pa = at(a), pb = at(b);
      if (pa == null || pb == null) continue;
      final lit = highlight.contains(a) && highlight.contains(b);
      canvas.drawLine(pa, pb, lit ? loud : quiet);
    }
    for (final j in Joint.values) {
      final p = at(j);
      if (p == null) continue;
      final lit = highlight.contains(j);
      canvas.drawCircle(
        p,
        (lit ? 7 : 4) * scale,
        Paint()..color = lit ? Palette.accent : Palette.chalk,
      );
      if (lit) {
        canvas.drawCircle(
          p,
          7 * scale,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * scale
            ..color = Palette.slate,
        );
      }
    }
  }

  @override
  bool shouldRepaint(SkeletonPainter old) =>
      old.frame != frame || old.mirror != mirror || old.highlight != highlight;
}
