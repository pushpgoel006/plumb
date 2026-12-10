import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../gym/gym_catalog.dart';

/// A small picture of an exercise: a cream figure in the lift's pose with
/// coral equipment, on a dark rounded tile (the "J" style). Drawn, not an
/// image, so it is sharp at any size.
class ExerciseIcon extends StatelessWidget {
  const ExerciseIcon(this.exercise, {super.key, this.size = 40});
  final GymExercise exercise;
  final double size;

  @override
  Widget build(BuildContext context) {
    final look = iconFor(exercise);
    return Semantics(
      excludeSemantics: true,
      child: CustomPaint(size: Size.square(size), painter: _IconPainter(look)),
    );
  }
}

/// How an exercise is drawn: a pose, and what the hands hold.
class IconLook {
  const IconLook(this.pose, this.load);
  final Pose pose;
  final Load load;
}

enum Load { barbell, dumbbell, kettlebell, cable, machine, band, none }

/// The poses, all side views unless noted.
enum Pose {
  bench,
  inclineBench,
  declineBench,
  benchFly,
  pushUp,
  inclinePushUp,
  dip,
  overheadPress,
  lateralRaise,
  frontRaise,
  shrug,
  hang,
  pulldown,
  seatedRow,
  bentRow,
  hinge,
  squat,
  frontSquat,
  lunge,
  legPress,
  legExtension,
  legCurl,
  hipThrust,
  calfRaise,
  curl,
  pushdown,
  overheadExtension,
  skullCrusher,
  kickback,
  plank,
  crunch,
  hangingLegRaise,
  lyingLegRaise,
  russianTwist,
  run,
  cycle,
  rower,
  jump,
  swing,
  backExtension,
  push,
  swim,
  pecDeck,
}

const _cream = Color(0xFFF5E8D8);
const _coral = Color(0xFFFF6F61);
const _hub = Color(0xFF5E332E);
const _frame = Color(0xFFB8AA99);
const _tile = Color(0xFF2A2725);

class _IconPainter extends CustomPainter {
  _IconPainter(this.look);
  final IconLook look;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 110;
    canvas.save();
    canvas.scale(s);
    final tile = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 110, 110),
      const Radius.circular(24),
    );
    canvas.drawRRect(tile, Paint()..color = _tile);
    canvas.clipRRect(tile);
    _Pen(canvas, look.load).draw(look.pose);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IconPainter old) => old.look.pose != look.pose || old.look.load != look.load;
}

/// Draws in a 110 × 110 box: limbs and head in cream, fixed equipment in
/// coral or grey, and whatever [load] the hands hold.
class _Pen {
  _Pen(this.c, this.load);
  final Canvas c;
  final Load load;
  Offset anchor = const Offset(55, 6);

  Paint _stroke(Color color, double w) => Paint()
    ..color = color
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;

  void limb(double x1, double y1, double x2, double y2, [double w = 7]) =>
      c.drawLine(Offset(x1, y1), Offset(x2, y2), _stroke(_cream, w));

  void path(List<double> xy, [double w = 7]) {
    final p = Path()..moveTo(xy[0], xy[1]);
    for (var i = 2; i < xy.length; i += 2) {
      p.lineTo(xy[i], xy[i + 1]);
    }
    c.drawPath(p, _stroke(_cream, w));
  }

  void head(double x, double y) => c.drawCircle(Offset(x, y), 6.5, Paint()..color = _cream);

  void frame(double x1, double y1, double x2, double y2, [double w = 6]) =>
      c.drawLine(Offset(x1, y1), Offset(x2, y2), _stroke(_frame, w));

  void gear(double x1, double y1, double x2, double y2, [double w = 4]) =>
      c.drawLine(Offset(x1, y1), Offset(x2, y2), _stroke(_coral, w));

  void disc(double x, double y, [double r = 12]) {
    c.drawCircle(Offset(x, y), r, Paint()..color = _coral);
    c.drawCircle(Offset(x, y), r * 0.32, Paint()..color = _hub);
  }

  void plateRect(double x, double y, [double h = 20]) => c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(x, y), width: 7, height: h),
      const Radius.circular(2),
    ),
    Paint()..color = _coral,
  );

  void _dumbbell(Offset at, double angle) {
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate(angle);
    c.drawLine(const Offset(-7, 0), const Offset(7, 0), _stroke(_coral, 3));
    final p = Paint()..color = _coral;
    c.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-10, -6, 4, 12), const Radius.circular(1.5)),
      p,
    );
    c.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(6, -6, 4, 12), const Radius.circular(1.5)),
      p,
    );
    c.restore();
  }

  void _kettlebell(Offset at) {
    c.drawCircle(at + const Offset(0, 8), 7, Paint()..color = _coral);
    c.drawArc(
      Rect.fromCenter(center: at + const Offset(0, 2), width: 9, height: 8),
      math.pi,
      math.pi,
      false,
      _stroke(_coral, 2.5),
    );
  }

  /// What the hands hold. [side] views show a barbell as a disc; otherwise
  /// the bar runs from [barFrom] to [barTo] at the hands' height.
  void grip(
    List<Offset> hands, {
    bool side = false,
    double? barFrom,
    double? barTo,
    double dumbbellAngle = 0,
  }) {
    switch (load) {
      case Load.barbell:
        if (side) {
          disc(hands.first.dx, hands.first.dy);
        } else {
          final y = hands.first.dy;
          final from = barFrom ?? hands.first.dx - 26;
          final to = barTo ?? hands.last.dx + 26;
          gear(from, y, to, y);
          plateRect(from + 3, y);
          plateRect(to - 3, y);
        }
      case Load.dumbbell:
        for (final h in hands) {
          _dumbbell(h, dumbbellAngle);
        }
      case Load.kettlebell:
        _kettlebell(hands.first);
      case Load.cable:
        for (final h in hands) {
          c.drawLine(h, anchor, _stroke(_coral, 1.6));
          c.drawLine(h - const Offset(4, 0), h + const Offset(4, 0), _stroke(_coral, 4));
        }
        c.drawCircle(anchor, 3.5, Paint()..color = _coral);
      case Load.machine:
        final r = Rect.fromPoints(hands.first, hands.last).inflate(5);
        c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)), Paint()..color = _coral);
      case Load.band:
        for (final h in hands) {
          c.drawLine(h, anchor, _stroke(_coral, 2.5));
        }
      case Load.none:
        break;
    }
  }

  void draw(Pose pose) {
    switch (pose) {
      case Pose.bench || Pose.inclineBench || Pose.declineBench:
        final tilt = pose == Pose.inclineBench ? -14.0 : (pose == Pose.declineBench ? 10.0 : 0.0);
        frame(14, 84 + tilt, 96, 84, 6);
        frame(24, 87 + tilt * 0.8, 24, 100, 5);
        frame(86, 87, 86, 100, 5);
        head(22, 72 + tilt);
        limb(30, 74 + tilt * 0.9, 62, 74, 11);
        limb(62, 74, 76, 74, 8);
        limb(76, 74, 80, 96);
        limb(40, 72 + tilt * 0.7, 42, 40, 6);
        limb(52, 72 + tilt * 0.5, 52, 40, 6);
        grip(
          [const Offset(42, 38), const Offset(52, 38)],
          barFrom: 14,
          barTo: 96,
          dumbbellAngle: math.pi / 2,
        );
      case Pose.benchFly:
        frame(14, 84, 96, 84, 6);
        frame(24, 87, 24, 100, 5);
        frame(86, 87, 86, 100, 5);
        head(22, 72);
        limb(30, 74, 62, 74, 11);
        limb(62, 74, 76, 74, 8);
        limb(76, 74, 80, 96);
        limb(44, 72, 30, 50, 6);
        limb(50, 72, 64, 50, 6);
        anchor = const Offset(55, 100);
        grip([const Offset(28, 48), const Offset(66, 48)], dumbbellAngle: math.pi / 2);
      case Pose.pecDeck:
        frame(40, 98, 70, 98, 5);
        frame(70, 98, 70, 40, 6);
        head(58, 32);
        limb(60, 40, 62, 70, 11);
        path([62, 70, 46, 72, 46, 96], 8);
        path([58, 44, 42, 46, 30, 40], 6);
        grip([const Offset(28, 34), const Offset(32, 48)]);
      case Pose.pushUp || Pose.inclinePushUp:
        final lift = pose == Pose.inclinePushUp ? 14.0 : 0.0;
        if (lift > 0) frame(14, 70, 34, 70, 6);
        head(22, 56 - lift);
        limb(30, 60 - lift, 82, 84, 11);
        limb(82, 84, 96, 92);
        limb(32, 62 - lift, 30, 90 - lift, 6);
        grip([Offset(30, 90 - lift)]);
      case Pose.dip:
        frame(28, 52, 82, 52, 5);
        frame(30, 52, 30, 100, 4);
        frame(80, 52, 80, 100, 4);
        head(55, 28);
        limb(55, 36, 55, 64, 11);
        path([55, 64, 50, 82, 62, 92], 8);
        path([50, 40, 40, 50, 32, 52], 6);
        path([60, 40, 70, 50, 78, 52], 6);
      case Pose.overheadPress:
        head(55, 30);
        limb(55, 38, 55, 64, 11);
        limb(53, 64, 50, 96);
        limb(57, 64, 60, 96);
        limb(50, 40, 42, 15, 6);
        limb(60, 40, 68, 15, 6);
        grip([const Offset(42, 13), const Offset(68, 13)], barFrom: 18, barTo: 92);
      case Pose.lateralRaise:
        head(55, 21);
        limb(55, 30, 55, 60, 12);
        limb(51, 60, 48, 96);
        limb(59, 60, 62, 96);
        limb(49, 34, 24, 40, 6);
        limb(61, 34, 86, 40, 6);
        anchor = const Offset(55, 104);
        grip([const Offset(20, 40), const Offset(90, 40)], dumbbellAngle: math.pi / 2);
      case Pose.frontRaise:
        head(48, 22);
        limb(48, 30, 48, 62, 12);
        limb(47, 62, 44, 96);
        limb(50, 62, 54, 96);
        limb(50, 34, 80, 34, 6);
        anchor = const Offset(40, 100);
        grip([const Offset(84, 34)], side: true, dumbbellAngle: math.pi / 2);
      case Pose.shrug:
        head(55, 20);
        limb(55, 28, 55, 60, 12);
        limb(51, 60, 48, 96);
        limb(59, 60, 62, 96);
        limb(49, 32, 44, 62, 6);
        limb(61, 32, 66, 62, 6);
        anchor = const Offset(55, 104);
        grip([const Offset(44, 66), const Offset(66, 66)], barFrom: 22, barTo: 88);
      case Pose.hang:
        gear(14, 12, 96, 12, 5);
        limb(45, 14, 48, 42, 6);
        limb(65, 14, 62, 42, 6);
        head(55, 36);
        limb(55, 46, 55, 72, 11);
        path([55, 72, 52, 88, 64, 96]);
      case Pose.pulldown:
        anchor = const Offset(55, 8);
        frame(40, 76, 70, 76, 6);
        frame(55, 80, 55, 98, 4);
        head(55, 42);
        limb(55, 50, 55, 72, 11);
        path([50, 52, 38, 44, 34, 30], 6);
        path([60, 52, 72, 44, 76, 30], 6);
        limb(56, 72, 76, 74, 9);
        limb(76, 74, 76, 94);
        if (load == Load.cable) {
          gear(55, 8, 55, 28, 2);
          gear(30, 28, 80, 28, 4);
          c.drawCircle(const Offset(55, 8), 4, Paint()..color = _coral);
        } else {
          grip([const Offset(34, 28), const Offset(76, 28)]);
        }
      case Pose.seatedRow:
        anchor = const Offset(102, 62);
        frame(18, 92, 46, 92, 6);
        head(30, 40);
        limb(32, 48, 36, 80, 11);
        path([34, 54, 50, 64, 64, 60], 6);
        path([38, 82, 62, 78, 76, 90], 8);
        grip([const Offset(66, 60)]);
      case Pose.bentRow:
        anchor = const Offset(55, 104);
        head(30, 35);
        limb(36, 40, 66, 50, 11);
        path([44, 44, 56, 52, 50, 64], 6);
        limb(66, 50, 62, 72, 9);
        limb(62, 72, 66, 94);
        grip([const Offset(50, 66)], barFrom: 20, barTo: 90);
      case Pose.hinge:
        head(34, 31);
        limb(40, 37, 66, 52, 11);
        limb(45, 41, 47, 74, 6);
        limb(66, 52, 58, 72, 9);
        limb(58, 72, 62, 94);
        anchor = const Offset(10, 100);
        grip([const Offset(47, 76)], barFrom: 18, barTo: 92);
      case Pose.squat:
        limb(56, 96, 78, 96, 5);
        limb(64, 94, 74, 70);
        limb(74, 70, 44, 68, 10);
        limb(44, 68, 60, 40, 12);
        path([59, 42, 46, 49, 52, 37], 5);
        head(67, 30);
        if (load == Load.none) break;
        if (load == Load.machine) {
          frame(36, 20, 36, 100, 5);
          gear(50, 34, 64, 30, 6);
        } else {
          disc(55, 36, 13);
        }
      case Pose.frontSquat:
        limb(56, 96, 78, 96, 5);
        limb(64, 94, 74, 70);
        limb(74, 70, 44, 68, 10);
        limb(44, 68, 56, 40, 12);
        head(62, 30);
        path([56, 44, 70, 52, 72, 42], 6);
        grip([const Offset(72, 42)], side: true);
      case Pose.lunge:
        head(50, 20);
        limb(50, 28, 50, 58, 12);
        path([50, 58, 70, 66, 70, 94], 8);
        path([50, 58, 36, 78, 22, 92], 8);
        limb(50, 32, 52, 60, 6);
        anchor = const Offset(55, 104);
        grip([const Offset(52, 62)], side: true, dumbbellAngle: math.pi / 2);
      case Pose.legPress:
        frame(62, 100, 104, 58, 4);
        frame(14, 70, 32, 96, 8);
        frame(32, 96, 50, 96, 8);
        limb(22, 74, 36, 90, 11);
        path([40, 90, 64, 66, 80, 50], 8);
        head(17, 66);
        gear(72, 42, 90, 60, 6);
        disc(98, 30, 9);
      case Pose.legExtension:
        frame(30, 78, 60, 78, 6);
        frame(34, 50, 34, 78, 6);
        head(42, 30);
        limb(42, 38, 44, 74, 11);
        limb(46, 76, 70, 76, 9);
        limb(70, 76, 90, 60);
        gear(84, 64, 94, 56, 7);
      case Pose.legCurl:
        frame(14, 72, 84, 72, 6);
        frame(24, 75, 24, 98, 5);
        frame(74, 75, 74, 98, 5);
        head(20, 58);
        limb(28, 62, 60, 66, 11);
        limb(60, 66, 78, 66, 9);
        limb(78, 66, 76, 40);
        gear(70, 40, 82, 40, 7);
      case Pose.hipThrust:
        frame(10, 60, 30, 60, 8);
        frame(20, 60, 20, 98, 5);
        head(22, 46);
        limb(28, 54, 56, 52, 11);
        limb(56, 52, 78, 68, 9);
        limb(78, 68, 80, 94);
        if (load != Load.none) disc(52, 42, 12);
      case Pose.calfRaise:
        frame(46, 94, 70, 94, 6);
        head(55, 16);
        limb(55, 24, 55, 56, 12);
        limb(53, 56, 52, 86);
        limb(57, 56, 58, 86);
        limb(52, 86, 56, 92, 5);
        limb(58, 86, 62, 92, 5);
        if (load == Load.machine) gear(40, 26, 70, 26, 6);
        limb(50, 28, 46, 54, 6);
      case Pose.curl:
        head(50, 22);
        limb(50, 31, 50, 62, 12);
        limb(49, 62, 46, 96);
        limb(52, 62, 56, 96);
        limb(52, 34, 53, 57, 8);
        limb(53, 57, 68, 41, 6);
        c.drawOval(
          Rect.fromCenter(center: const Offset(56, 45), width: 7, height: 12),
          Paint()..color = _cream,
        );
        anchor = const Offset(96, 100);
        grip([const Offset(70, 40)], side: true, dumbbellAngle: math.pi / 5);
      case Pose.pushdown:
        anchor = const Offset(80, 6);
        head(50, 22);
        limb(50, 31, 50, 62, 12);
        limb(49, 62, 46, 96);
        limb(52, 62, 56, 96);
        limb(52, 34, 54, 54, 7);
        limb(54, 54, 72, 64, 6);
        grip([const Offset(74, 64)]);
      case Pose.overheadExtension:
        anchor = const Offset(55, 104);
        head(55, 34);
        limb(55, 42, 55, 70, 12);
        limb(53, 70, 50, 98);
        limb(57, 70, 60, 98);
        path([52, 44, 48, 18, 60, 30], 6);
        grip([const Offset(62, 30)], side: true, dumbbellAngle: math.pi / 2);
      case Pose.skullCrusher:
        frame(14, 84, 96, 84, 6);
        frame(24, 87, 24, 100, 5);
        frame(86, 87, 86, 100, 5);
        head(22, 72);
        limb(30, 74, 62, 74, 11);
        limb(62, 74, 76, 74, 8);
        limb(76, 74, 80, 96);
        path([42, 72, 40, 44, 26, 52], 6);
        grip([const Offset(24, 52)], side: true);
      case Pose.kickback:
        head(30, 35);
        limb(36, 40, 66, 50, 11);
        path([44, 44, 54, 54, 76, 50], 6);
        limb(66, 50, 62, 72, 9);
        limb(62, 72, 66, 94);
        anchor = const Offset(104, 60);
        grip([const Offset(80, 50)], side: true, dumbbellAngle: math.pi / 2);
      case Pose.plank:
        head(20, 62);
        limb(28, 66, 84, 80, 11);
        limb(84, 80, 98, 86);
        path([30, 68, 30, 86, 44, 86], 6);
      case Pose.crunch:
        frame(12, 94, 98, 94, 3);
        head(30, 60);
        limb(34, 66, 54, 86, 11);
        path([54, 86, 74, 64, 88, 90], 8);
        limb(36, 64, 48, 60, 5);
        if (load == Load.cable) {
          anchor = const Offset(20, 10);
          grip([const Offset(30, 50)]);
        }
      case Pose.hangingLegRaise:
        gear(14, 10, 96, 10, 5);
        limb(46, 12, 48, 40, 6);
        limb(64, 12, 62, 40, 6);
        head(55, 34);
        limb(55, 44, 55, 70, 11);
        limb(55, 70, 86, 66, 8);
      case Pose.lyingLegRaise:
        frame(12, 92, 98, 92, 3);
        head(20, 80);
        limb(28, 84, 60, 86, 11);
        limb(60, 86, 82, 54, 8);
        limb(30, 86, 48, 88, 5);
      case Pose.russianTwist:
        frame(12, 94, 98, 94, 3);
        head(38, 38);
        limb(42, 46, 52, 80, 11);
        path([52, 80, 74, 66, 88, 78], 8);
        path([44, 52, 62, 56, 72, 50], 6);
        if (load != Load.none) disc(74, 48, 8);
      case Pose.run:
        head(58, 18);
        limb(56, 26, 50, 56, 11);
        path([50, 56, 66, 70, 60, 92], 8);
        path([50, 56, 38, 72, 22, 72], 8);
        path([54, 30, 68, 44, 78, 36], 6);
        path([54, 30, 42, 42, 34, 54], 6);
        if (load == Load.machine) frame(10, 96, 100, 96, 5);
      case Pose.cycle:
        c.drawCircle(const Offset(28, 80), 14, _stroke(_frame, 4));
        c.drawCircle(const Offset(82, 80), 14, _stroke(_frame, 4));
        frame(28, 80, 50, 56, 4);
        frame(50, 56, 82, 80, 4);
        frame(50, 56, 72, 54, 4);
        head(66, 26);
        limb(60, 34, 46, 54, 11);
        path([46, 56, 60, 70, 52, 84], 8);
        path([60, 36, 72, 50], 6);
      case Pose.rower:
        frame(10, 92, 100, 92, 5);
        head(36, 42);
        limb(38, 50, 42, 80, 11);
        path([42, 82, 62, 70, 76, 88], 8);
        path([40, 54, 58, 64, 72, 62], 6);
        gear(72, 62, 96, 70, 3);
        disc(98, 76, 9);
      case Pose.jump:
        head(55, 16);
        limb(55, 24, 55, 54, 11);
        path([53, 54, 44, 70, 50, 84], 8);
        path([57, 54, 66, 70, 62, 84], 8);
        limb(50, 28, 34, 12, 6);
        limb(60, 28, 76, 12, 6);
        frame(30, 98, 80, 98, 4);
        if (load == Load.band)
          c.drawArc(const Rect.fromLTWH(26, 6, 58, 96), 0, math.pi, false, _stroke(_coral, 2));
      case Pose.swing:
        head(40, 22);
        limb(42, 30, 46, 60, 12);
        limb(46, 60, 44, 96);
        limb(48, 60, 54, 96);
        path([44, 34, 66, 44, 80, 44], 6);
        grip([const Offset(82, 42)], side: true);
      case Pose.backExtension:
        frame(30, 70, 74, 92, 6);
        frame(74, 92, 98, 96, 6);
        head(22, 52);
        limb(28, 56, 64, 80, 11);
        limb(64, 80, 96, 92, 8);
        path([30, 58, 40, 50], 5);
      case Pose.push:
        frame(10, 98, 100, 98, 3);
        head(40, 32);
        limb(44, 38, 64, 62, 11);
        path([64, 62, 58, 80, 70, 96], 8);
        path([64, 62, 82, 76, 88, 96], 8);
        path([42, 42, 28, 50, 18, 46], 6);
        if (load == Load.dumbbell) {
          grip([const Offset(18, 50)], side: true, dumbbellAngle: math.pi / 2);
        } else {
          gear(8, 30, 18, 70, 8);
        }
      case Pose.swim:
        c.drawLine(
          const Offset(10, 70),
          const Offset(100, 70),
          _stroke(const Color(0xFF4A7FB5), 3),
        );
        head(30, 56);
        limb(36, 60, 74, 62, 11);
        limb(74, 62, 98, 58, 8);
        path([34, 58, 22, 40, 10, 44], 6);
    }
  }
}

/// The pose and load for [ex]: matched on the exercise first, then on its
/// name, then on its group, so every exercise gets a picture.
IconLook iconFor(GymExercise ex) {
  final load = switch (ex.equipment) {
    Equipment.barbell || Equipment.ezBar || Equipment.smith => Load.barbell,
    Equipment.dumbbell => Load.dumbbell,
    Equipment.kettlebell => Load.kettlebell,
    Equipment.cable => Load.cable,
    Equipment.machine => Load.machine,
    Equipment.band => Load.band,
    _ => Load.none,
  };
  final pose = _poses[ex.id] ?? _byName(ex.name.toLowerCase()) ?? _byGroup(ex.category);
  return IconLook(pose, load);
}

const _poses = <String, Pose>{
  'incline_bench_press': Pose.inclineBench,
  'incline_dumbbell_press': Pose.inclineBench,
  'incline_chest_press_machine': Pose.inclineBench,
  'decline_bench_press': Pose.declineBench,
  'decline_dumbbell_press': Pose.declineBench,
  'chest_press_machine': Pose.bench,
  'cable_chest_press': Pose.bench,
  'landmine_chest_press': Pose.bench,
  'svend_press': Pose.frontRaise,
  'floor_press': Pose.bench,
  'close_grip_bench_press': Pose.bench,
  'jm_press': Pose.bench,
  'dumbbell_pullover': Pose.skullCrusher,
  'pec_fly': Pose.pecDeck,
  'reverse_pec_deck': Pose.pecDeck,
  'cable_crossover': Pose.lateralRaise,
  'low_to_high_cable_fly': Pose.lateralRaise,
  'incline_cable_fly': Pose.benchFly,
  'incline_dumbbell_fly': Pose.benchFly,
  'dumbbell_fly': Pose.benchFly,
  'incline_push_up': Pose.inclinePushUp,
  'decline_push_up': Pose.pushUp,
  'diamond_push_up': Pose.pushUp,
  'pike_push_up': Pose.pushUp,
  'handstand_push_up': Pose.overheadPress,
  'chest_dip': Pose.dip,
  'tricep_dip': Pose.dip,
  'bench_dip': Pose.dip,
  'assisted_pull_up': Pose.hang,
  'dead_hang': Pose.hang,
  'inverted_row': Pose.seatedRow,
  'straight_arm_pulldown': Pose.pushdown,
  'face_pull': Pose.seatedRow,
  'machine_row': Pose.seatedRow,
  'chest_supported_row': Pose.bentRow,
  'chest_supported_dumbbell_row': Pose.bentRow,
  'rack_pull': Pose.hinge,
  'good_morning': Pose.hinge,
  'reverse_hyper': Pose.backExtension,
  'glute_ham_raise': Pose.backExtension,
  'nordic_curl': Pose.backExtension,
  'upright_row': Pose.shrug,
  'rear_delt_fly': Pose.lateralRaise,
  'cable_rear_delt_fly': Pose.lateralRaise,
  'lu_raise': Pose.lateralRaise,
  'machine_lateral_raise': Pose.lateralRaise,
  'arnold_press': Pose.overheadPress,
  'z_press': Pose.overheadPress,
  'push_press': Pose.overheadPress,
  'landmine_press': Pose.frontRaise,
  'machine_shoulder_press': Pose.overheadPress,
  'seated_dumbbell_press': Pose.overheadPress,
  'cable_pushdown': Pose.pushdown,
  'rope_pushdown': Pose.pushdown,
  'tricep_kickback': Pose.kickback,
  'cable_kickback': Pose.kickback,
  'wrist_curl': Pose.curl,
  'reverse_wrist_curl': Pose.curl,
  'pendulum_squat': Pose.squat,
  'belt_squat': Pose.squat,
  'hack_squat': Pose.squat,
  'smith_squat': Pose.squat,
  'sissy_squat': Pose.squat,
  'goblet_squat': Pose.frontSquat,
  'front_squat': Pose.frontSquat,
  'thruster': Pose.frontSquat,
  'cable_pull_through': Pose.hinge,
  'hip_thrust_machine': Pose.hipThrust,
  'glute_bridge': Pose.hipThrust,
  'leg_press_calf_raise': Pose.legPress,
  'step_up': Pose.lunge,
  'hip_abduction': Pose.legExtension,
  'hip_adduction': Pose.legExtension,
  'seated_leg_curl': Pose.legExtension,
  'seated_calf_raise': Pose.calfRaise,
  'kettlebell_swing': Pose.swing,
  'kettlebell_clean': Pose.swing,
  'side_plank': Pose.plank,
  'copenhagen_plank': Pose.plank,
  'mountain_climber': Pose.pushUp,
  'ab_wheel_rollout': Pose.plank,
  'dead_bug': Pose.lyingLegRaise,
  'hollow_hold': Pose.lyingLegRaise,
  'v_up': Pose.lyingLegRaise,
  'sit_up': Pose.crunch,
  'bicycle_crunch': Pose.crunch,
  'decline_crunch': Pose.crunch,
  'woodchopper': Pose.russianTwist,
  'pallof_press': Pose.frontRaise,
  'hanging_knee_raise': Pose.hangingLegRaise,
  'treadmill_run': Pose.run,
  'walk': Pose.run,
  'sprints': Pose.run,
  'elliptical': Pose.run,
  'stair_climber': Pose.lunge,
  'rowing_machine': Pose.rower,
  'jump_rope': Pose.jump,
  'battle_ropes': Pose.push,
  'burpee': Pose.jump,
  'box_jump': Pose.jump,
  'clean': Pose.hinge,
  'clean_and_press': Pose.overheadPress,
  'snatch': Pose.overheadPress,
  'turkish_get_up': Pose.lunge,
  'sled_push': Pose.push,
  'man_maker': Pose.pushUp,
  'meadows_row': Pose.bentRow,
  'landmine_row': Pose.bentRow,
  't_bar_row': Pose.bentRow,
  'pendlay_row': Pose.bentRow,
};

Pose? _byName(String n) {
  bool has(String w) => n.contains(w);
  if (has('bench press') || has('chest press') || has('floor press')) return Pose.bench;
  if (has('push-up') || has('push up')) return Pose.pushUp;
  if (has('fly')) return Pose.benchFly;
  if (has('dip')) return Pose.dip;
  if (has('pull-up') || has('chin-up')) return Pose.hang;
  if (has('pulldown')) return Pose.pulldown;
  if (has('row')) return Pose.bentRow;
  if (has('shrug')) return Pose.shrug;
  if (has('deadlift')) return Pose.hinge;
  if (has('lateral raise')) return Pose.lateralRaise;
  if (has('front raise')) return Pose.frontRaise;
  if (has('press')) return Pose.overheadPress;
  if (has('curl')) return Pose.curl;
  if (has('extension') && has('leg')) return Pose.legExtension;
  if (has('extension') || has('skull')) return Pose.overheadExtension;
  if (has('squat')) return Pose.squat;
  if (has('lunge')) return Pose.lunge;
  if (has('leg press')) return Pose.legPress;
  if (has('hip thrust') || has('bridge')) return Pose.hipThrust;
  if (has('calf')) return Pose.calfRaise;
  if (has('plank')) return Pose.plank;
  if (has('crunch')) return Pose.crunch;
  if (has('leg raise')) return Pose.lyingLegRaise;
  if (has('twist')) return Pose.russianTwist;
  if (has('run')) return Pose.run;
  if (has('cycl') || has('bike')) return Pose.cycle;
  if (has('swim')) return Pose.swim;
  return null;
}

Pose _byGroup(GymCategory c) => switch (c) {
  GymCategory.chest => Pose.bench,
  GymCategory.back => Pose.bentRow,
  GymCategory.shoulders => Pose.overheadPress,
  GymCategory.arms => Pose.curl,
  GymCategory.legs => Pose.squat,
  GymCategory.core => Pose.crunch,
  GymCategory.cardio => Pose.run,
  GymCategory.fullBody => Pose.jump,
};
