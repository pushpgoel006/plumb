import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Half-circle gauge for the joint angle being measured.
///
/// 180° (straight) sits at the left end, 0° at the right. The target zone,
/// past [target] and away from [start], is filled in tape yellow; the needle
/// turns yellow once the angle is inside it. A tick marks [start], where each
/// rep begins and ends.
class AngleDial extends StatelessWidget {
  const AngleDial({
    super.key,
    required this.angle,
    required this.start,
    required this.target,
    required this.label,
    this.size = 168,
  });

  final double? angle;
  final double start;
  final double target;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final value = angle;
    final readout = value == null ? '–' : '${value.round()}°';
    return Semantics(
      label: value == null ? '$label angle not measured' : '$label angle ${value.round()} degrees',
      child: SizedBox(
        width: size,
        height: size * 0.62,
        child: CustomPaint(
          painter: _DialPainter(angle: value, start: start, target: target),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(readout, style: AppType.figure.copyWith(color: Palette.chalk)),
                Text(label, style: AppType.small.copyWith(color: Palette.rule)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({required this.angle, required this.start, required this.target});

  final double? angle;
  final double start;
  final double target;

  bool get _closes => target < start;

  /// Canvas angle (radians) for a joint angle in degrees: 180° → left, 0° → right.
  double _theta(double degrees) => math.pi + (180 - degrees.clamp(0, 180)) / 180 * math.pi;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.075;
    final radius = size.width / 2 - stroke / 2;
    final center = Offset(size.width / 2, radius + stroke / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = Palette.graphite;
    canvas.drawArc(rect, math.pi, math.pi, false, track);

    // Target zone: from `target` to 0° when the joint closes, or to 180° when it opens.
    final from = _theta(_closes ? target : 180);
    final to = _theta(_closes ? 0 : target);
    canvas.drawArc(rect, from, to - from, false, track..color = Palette.accent);

    // Tick at `start`.
    final t = _theta(start);
    final dir = Offset(math.cos(t), math.sin(t));
    canvas.drawLine(
      center + dir * (radius - stroke),
      center + dir * (radius + stroke / 2),
      Paint()
        ..color = Palette.chalk
        ..strokeWidth = Stroke.bold,
    );

    final value = angle;
    if (value == null) return;
    final inZone = _closes ? value <= target : value >= target;
    final n = _theta(value);
    final nd = Offset(math.cos(n), math.sin(n));
    canvas.drawLine(
      center + nd * (radius * 0.45),
      center + nd * (radius + stroke / 2),
      Paint()
        ..color = inZone ? Palette.accent : Palette.chalk
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.angle != angle || old.start != start || old.target != target;
}
