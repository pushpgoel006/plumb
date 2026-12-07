import 'package:flutter/material.dart';

import '../../engine/exercise.dart';
import '../../engine/mannequin.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Side-on sketch of where the phone goes relative to the body, with the
/// camera's line of sight and the distance. Drawn per exercise.
class PlacementDiagram extends StatelessWidget {
  const PlacementDiagram({super.key, required this.spec});

  final ExerciseSpec spec;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Diagram: phone placed ${spec.distance} from you',
      excludeSemantics: true,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: ColoredBox(
          color: Palette.slate,
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _PlacementPainter(spec.demo.contact))),
              Positioned(
                left: Space.l,
                top: Space.m,
                child: Text(spec.distance, style: AppType.figure.copyWith(color: Palette.accent)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlacementPainter extends CustomPainter {
  _PlacementPainter(this.contact);

  final Contact contact;
  bool get _standing => contact == Contact.feet;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final floorY = h * 0.84;
    final u = h / 10; // drawing unit

    final floor = Paint()
      ..color = Palette.graphite
      ..strokeWidth = Stroke.bold;
    canvas.drawLine(Offset(0, floorY), Offset(w, floorY), floor);

    final body = Paint()
      ..color = Palette.chalk
      ..strokeWidth = u * 0.32
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    // Phone: a small upright slab on the left.
    final phoneHeight = _standing ? u * 1.6 : u * 1.4;
    final phoneBase = _standing ? floorY - u * 3.2 : floorY;
    final phone = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.1, phoneBase - phoneHeight, u * 0.8, phoneHeight),
      const Radius.circular(Radii.control),
    );
    if (_standing) {
      // Something to stand it on.
      canvas.drawLine(
        Offset(w * 0.1 + u * 0.4, phoneBase),
        Offset(w * 0.1 + u * 0.4, floorY),
        floor,
      );
    }
    canvas.drawRRect(phone, Paint()..color = Palette.accent);
    final lens = Offset(w * 0.1 + u * 0.8, phoneBase - phoneHeight * 0.75);

    final Offset target;
    switch (contact) {
      // Camera exercises are standing, hanging or in a plank; bench and seated
      // only appear in gym lift demos, which have no camera setup.
      case Contact.feet || Contact.bench || Contact.seated:
        target = _squatter(canvas, body, Offset(w * 0.68, floorY), u);
      case Contact.hang:
        target = _hanger(canvas, body, Offset(w * 0.7, floorY), u);
      case Contact.handsAndFeet:
        target = _pushUp(canvas, body, Offset(w * 0.45, floorY), u);
    }

    // Line of sight, dashed.
    final sight = Paint()
      ..color = Palette.accent
      ..strokeWidth = 1.5;
    final delta = target - lens;
    final steps = (delta.distance / 10).floor();
    for (var i = 0; i < steps; i += 2) {
      canvas.drawLine(lens + delta * (i / steps), lens + delta * ((i + 1) / steps), sight);
    }
  }

  /// Plank, head toward the phone. Returns a point on the torso.
  Offset _pushUp(Canvas c, Paint p, Offset feet, double u) {
    final ankle = Offset(feet.dx + u * 6.5, feet.dy - u * 0.3);
    final shoulder = Offset(feet.dx + u * 1.2, feet.dy - u * 2.6);
    final hip = Offset.lerp(shoulder, ankle, 0.5)!;
    final wrist = Offset(shoulder.dx, feet.dy - u * 0.15);
    c.drawLine(shoulder, ankle, p);
    c.drawLine(shoulder, wrist, p);
    c.drawCircle(shoulder + Offset(-u * 0.9, -u * 0.5), u * 0.55, p);
    return hip;
  }

  /// Standing, side-on. Returns the hip.
  Offset _squatter(Canvas c, Paint p, Offset feet, double u) {
    final ankle = feet + Offset(0, -u * 0.2);
    final knee = ankle + Offset(-u * 0.2, -u * 2.4);
    final hip = knee + Offset(0, -u * 2.4);
    final shoulder = hip + Offset(0, -u * 2.6);
    c.drawLine(ankle, knee, p);
    c.drawLine(knee, hip, p);
    c.drawLine(hip, shoulder, p);
    c.drawLine(shoulder, shoulder + Offset(-u * 1.6, u * 0.2), p);
    c.drawCircle(shoulder + Offset(0, -u * 0.75), u * 0.55, p);
    return hip;
  }

  /// Hanging from a bar. Returns the chest.
  Offset _hanger(Canvas c, Paint p, Offset floor, double u) {
    final barY = u * 0.9;
    c.drawLine(
      Offset(floor.dx - u * 2, barY),
      Offset(floor.dx + u * 2, barY),
      Paint()
        ..color = Palette.rule
        ..strokeWidth = u * 0.25,
    );
    final hands = Offset(floor.dx, barY);
    final shoulder = hands + Offset(0, u * 2.0);
    final hip = shoulder + Offset(0, u * 2.6);
    final feet = hip + Offset(0, u * 2.4);
    c.drawLine(hands, shoulder, p);
    c.drawLine(shoulder, hip, p);
    c.drawLine(hip, feet, p);
    c.drawCircle(shoulder + Offset(u * 0.1, -u * 0.6), u * 0.5, p);
    return shoulder + Offset(0, u * 0.8);
  }

  @override
  bool shouldRepaint(_PlacementPainter old) => old.contact != contact;
}
