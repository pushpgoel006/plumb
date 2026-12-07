import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../engine/mannequin.dart';
import '../../engine/pose.dart';
import '../../theme/tokens.dart';

MJ _pick(Limb l, bool left) => switch (l) {
  Limb.shoulder => left ? MJ.lShoulder : MJ.rShoulder,
  Limb.elbow => left ? MJ.lElbow : MJ.rElbow,
  Limb.wrist => left ? MJ.lWrist : MJ.rWrist,
  Limb.hip => left ? MJ.lHip : MJ.rHip,
  Limb.knee => left ? MJ.lKnee : MJ.rKnee,
  Limb.ankle => left ? MJ.lAnkle : MJ.rAnkle,
};

/// What to mark on the mannequin for a measured angle a-b-c: the three
/// joints, and the two limbs that form the angle, on both sides of the body.
class MannequinHighlight {
  MannequinHighlight((Limb, Limb, Limb) angle)
    : joints = {
        for (final left in [true, false]) ...[
          _pick(angle.$1, left),
          _pick(angle.$2, left),
          _pick(angle.$3, left),
        ],
      },
      bones = {
        for (final left in [true, false]) ...[
          (_pick(angle.$1, left), _pick(angle.$2, left)),
          (_pick(angle.$2, left), _pick(angle.$3, left)),
        ],
      };

  final Set<MJ> joints;
  final Set<(MJ, MJ)> bones;

  bool hasBone(MJ a, MJ b) => bones.contains((a, b)) || bones.contains((b, a));
}

/// Renders the 3D demo figure at [blend] between the motion's start (0) and
/// target (1) poses, seen from [yaw] radians around the vertical axis.
class MannequinStage extends StatelessWidget {
  const MannequinStage({
    super.key,
    required this.motion,
    required this.blend,
    required this.yaw,
    this.highlight,
  });

  final DemoMotion motion;
  final double blend;
  final double yaw;
  final MannequinHighlight? highlight;

  @override
  Widget build(BuildContext context) {
    final pose = MannequinPose.lerp(motion.start, motion.target, blend);
    final skeleton = Mannequin.solve(pose, motion.contact);
    // Frame the figure on its whole range of movement so it doesn't drift as it moves.
    final framing = [
      Mannequin.solve(motion.start, motion.contact),
      Mannequin.solve(motion.target, motion.contact),
    ];
    // Clip so the floor grid can't spill outside the stage.
    return ClipRect(
      child: CustomPaint(
        painter: _MannequinPainter(
          skeleton: skeleton,
          framing: framing,
          yaw: yaw,
          highlight: highlight,
          dumbbells: motion.dumbbells,
          bar: motion.contact == Contact.hang,
          motion: motion,
        ),
        size: Size.infinite,
      ),
    );
  }
}

/// Torso direction (pelvis to neck) and the direction the chest faces.
(Vec3, Vec3) _torsoAxes(Skeleton s) {
  final t = (s[MJ.neck] - s[MJ.pelvis]).normalized;
  return (t, Vec3(0, -t.z, t.y));
}

/// Line segments of the equipment for [motion] around skeleton [s]: bench,
/// seat, barbell, plates and cable. Each is (from, to, radius, kind).
List<(Vec3, Vec3, double, int)> propSegments(DemoMotion motion, Skeleton s) {
  const pad = 0, metal = 1, plate = 2, wire = 3;
  final out = <(Vec3, Vec3, double, int)>[];
  final (t, f) = _torsoAxes(s);
  final pelvis = s[MJ.pelvis], neck = s[MJ.neck];
  final hands = (s[MJ.lWrist] + s[MJ.rWrist]) * 0.5;

  if (motion.contact == Contact.bench) {
    final a = pelvis - t * 0.15 - f * 0.14, b = neck + t * 0.08 - f * 0.14;
    out.add((a, b, 0.07, pad));
    for (final end in [a, b]) {
      out.add((Vec3(end.x, end.y - 0.07, end.z), Vec3(end.x, 0, end.z), 0.025, metal));
    }
  }
  if (motion.contact == Contact.seated) {
    final y = pelvis.y - 0.12;
    final a = Vec3(pelvis.x, y, pelvis.z - 0.12), b = Vec3(pelvis.x, y, pelvis.z + 0.28);
    out.add((a, b, 0.07, pad));
    out.add((
      Vec3(pelvis.x, y - 0.07, pelvis.z + 0.08),
      Vec3(pelvis.x, 0, pelvis.z + 0.08),
      0.03,
      metal,
    ));
  }
  if (motion.barbell != Barbell.none) {
    final c = motion.barbell == Barbell.hands ? hands : neck - t * 0.04 - f * 0.09;
    out.add((c - Vec3.left * 0.85, c + Vec3.left * 0.85, 0.016, metal));
    for (final sign in [-1.0, 1.0]) {
      out.add((c + Vec3.left * (sign * 0.6), c + Vec3.left * (sign * 0.68), 0.2, plate));
    }
  }
  switch (motion.cable) {
    case CableFrom.above:
      out.add((hands, Vec3(hands.x, Mannequin.barHeight, hands.z), 0.008, wire));
      out.add((hands - Vec3.left * 0.2, hands + Vec3.left * 0.2, 0.016, metal));
    case CableFrom.front:
      final anchor = Vec3(hands.x, 0.35, s[MJ.lToe].z + 0.35);
      out.add((hands, anchor, 0.008, wire));
      out.add((hands - Vec3.left * 0.12, hands + Vec3.left * 0.12, 0.016, metal));
    case CableFrom.none:
      break;
  }
  return out;
}

class _Item {
  _Item(this.depth, this.draw);
  final double depth;
  final void Function(Canvas) draw;
}

class _MannequinPainter extends CustomPainter {
  _MannequinPainter({
    required this.skeleton,
    required this.framing,
    required this.yaw,
    required this.highlight,
    required this.dumbbells,
    required this.bar,
    required this.motion,
  });

  final DemoMotion motion;

  final Skeleton skeleton;
  final List<Skeleton> framing;
  final double yaw;
  final MannequinHighlight? highlight;
  final bool dumbbells;
  final bool bar;

  static const _bones = [
    (MJ.lShoulder, MJ.lElbow, 0.048),
    (MJ.lElbow, MJ.lWrist, 0.04),
    (MJ.rShoulder, MJ.rElbow, 0.048),
    (MJ.rElbow, MJ.rWrist, 0.04),
    (MJ.lHip, MJ.lKnee, 0.068),
    (MJ.lKnee, MJ.lAnkle, 0.052),
    (MJ.lAnkle, MJ.lToe, 0.034),
    (MJ.rHip, MJ.rKnee, 0.068),
    (MJ.rKnee, MJ.rAnkle, 0.052),
    (MJ.rAnkle, MJ.rToe, 0.034),
    (MJ.lShoulder, MJ.rShoulder, 0.055),
    (MJ.lHip, MJ.rHip, 0.07),
    (MJ.pelvis, MJ.neck, 0.1),
    (MJ.neck, MJ.head, 0.04),
  ];

  static const _tilt = 0.22; // camera looks slightly down
  static const _distance = 4.2;
  static const _far = Color(0xFF7F8B91);
  static const _tapeFar = Color(0xFFA9432A);

  @override
  void paint(Canvas canvas, Size size) {
    // Centre and scale from the figure's full range of motion.
    var minX = double.infinity, maxX = -double.infinity;
    var minY = 0.0, maxY = -double.infinity;
    var minZ = double.infinity, maxZ = -double.infinity;
    for (final s in framing) {
      for (final p in [
        ...s.points.values,
        for (final seg in propSegments(motion, s)) ...[seg.$1, seg.$2],
      ]) {
        minX = math.min(minX, p.x);
        maxX = math.max(maxX, p.x);
        maxY = math.max(maxY, p.y);
        minZ = math.min(minZ, p.z);
        maxZ = math.max(maxZ, p.z);
      }
    }
    if (bar) maxY = math.max(maxY, Mannequin.barHeight + 0.1);
    final center = Vec3((minX + maxX) / 2, (minY + maxY) / 2, (minZ + maxZ) / 2);
    final extent = math.max(maxY - minY, math.max(maxX - minX, maxZ - minZ)) + 0.5;
    final focal = math.min(size.width, size.height) * _distance / extent;

    Vec3 view(Vec3 p) => (p - center).rotY(yaw).rotX(_tilt);
    Offset project(Vec3 v) {
      final zc = _distance - v.z;
      return Offset(size.width / 2 + focal * v.x / zc, size.height / 2 - focal * v.y / zc);
    }

    double scaleAt(Vec3 v) => focal / (_distance - v.z);

    _paintFloor(canvas, center, view, project);

    // Depth range of the figure, for shading far limbs darker.
    var nearZ = -double.infinity, farZ = double.infinity;
    for (final p in skeleton.points.values) {
      final z = view(p).z;
      nearZ = math.max(nearZ, z);
      farZ = math.min(farZ, z);
    }
    double shade(double z) => nearZ == farZ ? 0 : ((nearZ - z) / (nearZ - farZ)).clamp(0, 1);

    final items = <_Item>[];

    void capsule(Vec3 a, Vec3 b, double radius, Color near, Color far) {
      final va = view(a), vb = view(b);
      final mid = (va + vb) * 0.5;
      final color = Color.lerp(near, far, shade(mid.z))!;
      items.add(
        _Item(mid.z, (c) {
          c.drawLine(
            project(va),
            project(vb),
            Paint()
              ..color = color
              ..strokeWidth = 2 * radius * scaleAt(mid)
              ..strokeCap = StrokeCap.round,
          );
        }),
      );
    }

    for (final (a, b, r) in _bones) {
      final lit = highlight?.hasBone(a, b) ?? false;
      capsule(
        skeleton[a],
        skeleton[b],
        r,
        lit ? Palette.accent : Palette.chalk,
        lit ? _tapeFar : _far,
      );
    }

    // Head.
    final head = view(skeleton[MJ.head]);
    final headColor = Color.lerp(Palette.chalk, _far, shade(head.z))!;
    items.add(
      _Item(head.z, (c) {
        c.drawCircle(
          project(head),
          Mannequin.headRadius * scaleAt(head),
          Paint()..color = headColor,
        );
      }),
    );

    // Highlighted joints as rings, drawn just in front of their limbs.
    for (final j in highlight?.joints ?? const <MJ>{}) {
      final v = view(skeleton[j]);
      items.add(
        _Item(v.z + 0.001, (c) {
          final o = project(v);
          final r = 0.055 * scaleAt(v);
          c.drawCircle(o, r, Paint()..color = Palette.accent);
          c.drawCircle(
            o,
            r,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = math.max(1.5, r * 0.3)
              ..color = Palette.slate,
          );
        }),
      );
    }

    if (dumbbells) {
      for (final (elbow, wrist) in [(MJ.lElbow, MJ.lWrist), (MJ.rElbow, MJ.rWrist)]) {
        final w = skeleton[wrist];
        final fa = (w - skeleton[elbow]).normalized;
        var h = Vec3.left - fa * Vec3.left.dot(fa);
        if (h.length < 0.3) h = Vec3.forward - fa * Vec3.forward.dot(fa);
        h = h.normalized;
        capsule(w - h * 0.1, w + h * 0.1, 0.016, Palette.rule, _far);
        for (final sign in [-1.0, 1.0]) {
          capsule(
            w + h * (sign * 0.09),
            w + h * (sign * 0.14),
            0.055,
            Palette.graphite,
            const Color(0xFF3B474D),
          );
        }
      }
    }

    if (bar) {
      final z = (skeleton[MJ.lWrist].z + skeleton[MJ.rWrist].z) / 2;
      capsule(
        Vec3(center.x - 0.75, Mannequin.barHeight, z),
        Vec3(center.x + 0.75, Mannequin.barHeight, z),
        0.02,
        Palette.rule,
        _far,
      );
    }

    const kinds = [
      (Color(0xFF3B474D), Color(0xFF283136)), // bench and seat pads
      (Palette.rule, _far), // bar and frame
      (Palette.graphite, Color(0xFF3B474D)), // plates
      (Palette.rule, _far), // cable
    ];
    for (final (a, b, r, kind) in propSegments(motion, skeleton)) {
      capsule(a, b, r, kinds[kind].$1, kinds[kind].$2);
    }

    items.sort((a, b) => a.depth.compareTo(b.depth));
    for (final item in items) {
      item.draw(canvas);
    }
  }

  void _paintFloor(
    Canvas canvas,
    Vec3 center,
    Vec3 Function(Vec3) view,
    Offset Function(Vec3) project,
  ) {
    const half = 1.4, step = 0.35;
    final grid = Paint()
      ..color = Palette.graphite.withValues(alpha: 0.55)
      ..strokeWidth = 1;
    for (var d = -half; d <= half + 1e-6; d += step) {
      canvas.drawLine(
        project(view(Vec3(center.x + d, 0, center.z - half))),
        project(view(Vec3(center.x + d, 0, center.z + half))),
        grid,
      );
      canvas.drawLine(
        project(view(Vec3(center.x - half, 0, center.z + d))),
        project(view(Vec3(center.x + half, 0, center.z + d))),
        grid,
      );
    }

    // Soft contact shadow under the body.
    final pelvis = skeleton[MJ.pelvis];
    final shadow = Path();
    for (var i = 0; i <= 32; i++) {
      final a = i / 32 * 2 * math.pi;
      final o = project(view(Vec3(pelvis.x + 0.38 * math.cos(a), 0, pelvis.z + 0.3 * math.sin(a))));
      i == 0 ? shadow.moveTo(o.dx, o.dy) : shadow.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(shadow, Paint()..color = const Color(0x40000000));
  }

  @override
  bool shouldRepaint(_MannequinPainter old) =>
      old.skeleton != skeleton || old.yaw != yaw || old.highlight != highlight;
}
