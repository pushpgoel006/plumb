import 'dart:math' as math;

import 'package:deep_vision/engine/exercises.dart';
import 'package:deep_vision/engine/geometry.dart';
import 'package:deep_vision/engine/mannequin.dart';
import 'package:deep_vision/engine/pose.dart';
import 'package:deep_vision/engine/rep_counter.dart';
import 'package:flutter_test/flutter_test.dart';

/// A side-on push-up frame with the given elbow angle. The left side faces the
/// camera; the right side is hidden. [hipDrop] pushes the hips down (sag).
PoseFrame pushUpFrame(double elbowDeg, Duration t, {double hipDrop = 0, bool standing = false}) {
  const shoulder = Landmark(100, 200, visibility: 0.95);
  const elbow = Landmark(100, 300, visibility: 0.95);
  final rad = elbowDeg * math.pi / 180;
  final wrist = Landmark(100 + 100 * math.sin(rad), 300 - 100 * math.cos(rad), visibility: 0.95);
  final hip = standing
      ? const Landmark(100, 450, visibility: 0.95)
      : Landmark(400, 200 + hipDrop, visibility: 0.95);
  final ankle = standing
      ? const Landmark(100, 750, visibility: 0.95)
      : const Landmark(700, 200, visibility: 0.95);
  const hidden = Landmark(0, 0, visibility: 0.1);
  return PoseFrame(
    timestamp: t,
    width: 800,
    height: 600,
    points: {
      Joint.leftShoulder: shoulder,
      Joint.leftElbow: elbow,
      Joint.leftWrist: wrist,
      Joint.leftHip: hip,
      Joint.leftAnkle: ankle,
      Joint.rightShoulder: hidden,
      Joint.rightElbow: hidden,
      Joint.rightWrist: hidden,
      Joint.rightHip: hidden,
      Joint.rightAnkle: hidden,
    },
  );
}

/// A standing, side-on arm frame for dumbbell work. [press] puts the upper arm
/// out to the side with the forearm opening upward (shoulder press);
/// otherwise the upper arm hangs and the forearm curls forward (bicep curl).
PoseFrame armFrame(double elbowDeg, Duration t, {bool press = false}) {
  const shoulder = Landmark(300, 200, visibility: 0.95);
  final elbow = press
      ? const Landmark(420, 200, visibility: 0.95)
      : const Landmark(300, 350, visibility: 0.95);
  final rad = elbowDeg * math.pi / 180;
  final wrist = press
      ? Landmark(420 - 110 * math.cos(rad), 200 - 110 * math.sin(rad), visibility: 0.95)
      : Landmark(300 + 110 * math.sin(rad), 350 - 110 * math.cos(rad), visibility: 0.95);
  const hidden = Landmark(0, 0, visibility: 0.1);
  return PoseFrame(
    timestamp: t,
    width: 800,
    height: 1000,
    points: {
      Joint.leftShoulder: shoulder,
      Joint.leftElbow: elbow,
      Joint.leftWrist: wrist,
      Joint.leftHip: const Landmark(300, 520, visibility: 0.95),
      Joint.leftKnee: const Landmark(300, 720, visibility: 0.95),
      Joint.leftAnkle: const Landmark(300, 920, visibility: 0.95),
      Joint.rightShoulder: hidden,
      Joint.rightElbow: hidden,
      Joint.rightWrist: hidden,
      Joint.rightHip: hidden,
    },
  );
}

typedef FrameBuilder = PoseFrame Function(double angle, Duration t, double hipDrop, bool standing);

PoseFrame _pushUpBuilder(double a, Duration t, double hipDrop, bool standing) =>
    pushUpFrame(a, t, hipDrop: hipDrop, standing: standing);

/// Feeds a smooth movement between angles at 30 fps.
class Driver {
  Driver(this.counter, [this.build = _pushUpBuilder]);
  final RepCounter counter;
  final FrameBuilder build;
  var _t = Duration.zero;
  final completed = <RepRecord>[];

  void hold(double angle, {int frames = 15, double hipDrop = 0, bool standing = false}) {
    for (var i = 0; i < frames; i++) {
      _step(angle, hipDrop, standing: standing);
    }
  }

  void move(double from, double to, {int frames = 30, double hipDrop = 0, bool standing = false}) {
    for (var i = 1; i <= frames; i++) {
      final k = (1 - math.cos(math.pi * i / frames)) / 2;
      _step(from + (to - from) * k, hipDrop, standing: standing);
    }
  }

  void rep(double depth, {double top = 170, double hipDrop = 0, int frames = 30}) {
    move(top, depth, hipDrop: hipDrop, frames: frames);
    hold(depth, frames: 5, hipDrop: hipDrop);
    move(depth, top, hipDrop: hipDrop, frames: frames);
    hold(top, frames: 10);
  }

  void _step(double angle, double hipDrop, {bool standing = false}) {
    _t += const Duration(microseconds: 33333);
    final u = counter.update(build(angle, _t, hipDrop, standing));
    if (u.completed != null) completed.add(u.completed!);
  }
}

void main() {
  group('geometry', () {
    test('angleAt measures the middle joint', () {
      expect(
        angleAt(const Landmark(0, 1), const Landmark(0, 0), const Landmark(1, 0)),
        closeTo(90, 1e-9),
      );
      expect(
        angleAt(const Landmark(-1, 0), const Landmark(0, 0), const Landmark(1, 0)),
        closeTo(180, 1e-9),
      );
    });

    test('offsetBelowLine is positive below, negative above', () {
      const a = Landmark(0, 0), c = Landmark(10, 0);
      expect(offsetBelowLine(a, c, const Landmark(5, 3)), 3);
      expect(offsetBelowLine(a, c, const Landmark(5, -2)), -2);
    });

    test('angleFromVertical: upright is 0, horizontal is 90', () {
      expect(angleFromVertical(const Landmark(0, 10), const Landmark(0, 0)), closeTo(0, 1e-9));
      expect(angleFromVertical(const Landmark(0, 0), const Landmark(10, 0)), closeTo(90, 1e-9));
    });
  });

  group('push-up counting', () {
    late Driver d;
    setUp(() {
      d = Driver(RepCounter(pushUp));
      d.hold(170, frames: 30);
    });

    test('does not count until the start position is held', () {
      final fresh = Driver(RepCounter(pushUp));
      fresh.hold(170, frames: 3);
      fresh.rep(80);
      expect(fresh.counter.reps, isEmpty);
    });

    test('arm movement while standing is not counted', () {
      final fresh = Driver(RepCounter(pushUp));
      fresh.hold(170, frames: 30, standing: true);
      fresh.move(170, 80, standing: true);
      fresh.move(80, 170, standing: true);
      expect(fresh.counter.reps, isEmpty);
    });

    test('standing up mid-rep drops that rep', () {
      d.move(170, 120);
      d.hold(120, frames: 60, standing: true);
      d.hold(170, frames: 30);
      expect(d.counter.reps, isEmpty);
    });

    test('impossible angles and one-frame spikes are ignored', () {
      d.hold(10, frames: 1);
      d.hold(170, frames: 5);
      d.hold(90, frames: 1);
      d.hold(170, frames: 5);
      expect(d.counter.reps, isEmpty);
    });

    test('a fast drop after a missed lockout still counts the next rep', () {
      d.move(170, 80);
      d.move(80, 130);
      d.move(130, 70, frames: 3);
      d.hold(70, frames: 5);
      d.move(70, 170);
      d.hold(170);
      expect(d.counter.shortReps, 1);
      expect(d.counter.fullReps, 1);
    });

    test('counts full reps', () {
      for (var i = 0; i < 3; i++) {
        d.rep(80);
      }
      expect(d.counter.fullReps, 3);
      expect(d.counter.shortReps, 0);
      expect(d.completed.every((r) => r.faultIds.isEmpty), isTrue);
    });

    test('a shallow rep is short, not full', () {
      d.rep(80);
      d.rep(125);
      d.rep(80);
      expect(d.counter.fullReps, 2);
      expect(d.counter.shortReps, 1);
      expect(d.completed[1].faultIds, contains(pushUp.shallowFault.id));
    });

    test('small wobbles at the top are not reps', () {
      d.move(170, 160);
      d.move(160, 170);
      expect(d.counter.reps, isEmpty);
    });

    test('sagging hips are flagged but the rep still counts', () {
      d.rep(80, hipDrop: 80);
      expect(d.counter.fullReps, 1);
      expect(d.completed.single.faultIds, contains('push_up.sag'));
      expect(d.completed.single.score, 75);
    });

    test('not locking out between reps is a short rep', () {
      d.move(170, 80);
      d.move(80, 130);
      d.move(130, 80);
      d.move(80, 170);
      d.hold(170);
      expect(d.counter.shortReps, 1);
      expect(d.counter.fullReps, 1);
      expect(d.completed.first.faultIds, contains(pushUp.lockoutFault.id));
    });

    test('pauses counting when the body is out of view', () {
      final counter = RepCounter(pushUp);
      final frame = pushUpFrame(170, Duration.zero);
      final hiddenFrame = PoseFrame(
        points: {
          for (final e in frame.points.entries)
            e.key: Landmark(e.value.x, e.value.y, visibility: 0.2),
        },
        timestamp: Duration.zero,
        width: 800,
        height: 600,
      );
      expect(counter.update(hiddenFrame).visible, isFalse);
    });
  });

  group('bicep curl (joint closes)', () {
    late Driver d;
    setUp(() {
      d = Driver(RepCounter(bicepCurl), (a, t, _, _) => armFrame(a, t));
      d.hold(170, frames: 30);
    });

    test('counts slow, full curls with no faults', () {
      for (var i = 0; i < 3; i++) {
        d.rep(50, frames: 40);
      }
      expect(d.counter.fullReps, 3);
      expect(d.completed.every((r) => r.faultIds.isEmpty), isTrue);
    });

    test('rushed curls still count but are flagged', () {
      d.rep(50, frames: 10);
      expect(d.counter.fullReps, 1);
      expect(d.completed.single.faultIds, contains(bicepCurl.tempoFault!.id));
    });

    test('a half curl is short', () {
      d.rep(100, frames: 40);
      expect(d.counter.shortReps, 1);
      expect(d.completed.single.faultIds, contains(bicepCurl.shallowFault.id));
    });
  });

  group('shoulder press (joint opens)', () {
    late Driver d;
    setUp(() {
      d = Driver(RepCounter(shoulderPress), (a, t, _, _) => armFrame(a, t, press: true));
      d.hold(85, frames: 30);
    });

    test('counts full presses', () {
      for (var i = 0; i < 2; i++) {
        d.rep(170, top: 85, frames: 40);
      }
      expect(d.counter.fullReps, 2);
      expect(d.completed.first.deepestAngle, greaterThan(160));
    });

    test('a press that stops halfway is short', () {
      d.rep(135, top: 85, frames: 40);
      expect(d.counter.fullReps, 0);
      expect(d.counter.shortReps, 1);
      expect(d.completed.single.faultIds, contains(shoulderPress.shallowFault.id));
    });
  });

  group('3D demo figure', () {
    test('standing poses rest on the floor', () {
      final s = Mannequin.solve(const MannequinPose(), Contact.feet);
      final lowest = s.points.values.map((p) => p.y).reduce(math.min);
      expect(lowest, closeTo(0, 1e-9));
      expect(s[MJ.head].y, inInclusiveRange(1.5, 1.9));
    });

    test('plank puts both hands and toes on the floor', () {
      for (final pose in [pushUp.demo.start, pushUp.demo.target]) {
        final s = Mannequin.solve(pose, Contact.handsAndFeet);
        expect(s[MJ.lWrist].y, closeTo(0, 0.02));
        expect(s[MJ.lToe].y, closeTo(0, 0.02));
      }
    });

    test('hanging keeps the hands on the bar', () {
      for (final pose in [pullUp.demo.start, pullUp.demo.target]) {
        final s = Mannequin.solve(pose, Contact.hang);
        expect(s[MJ.lWrist].y, closeTo(Mannequin.barHeight, 0.01));
      }
    });

    test('every exercise has a demo and how-to steps for each phase', () {
      for (final e in exercises) {
        final phases = e.howTo.map((s) => s.phase).toSet();
        expect(phases, containsAll(DemoPhase.values), reason: e.name);
      }
    });
  });
}
