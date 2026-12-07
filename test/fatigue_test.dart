import 'dart:math' as math;

import 'package:deep_vision/engine/exercises.dart';
import 'package:deep_vision/engine/fatigue.dart';
import 'package:deep_vision/engine/pose.dart';
import 'package:deep_vision/engine/rep_counter.dart';
import 'package:flutter_test/flutter_test.dart';

import 'engine_test.dart' show armFrame, pushUpFrame;

RepRecord rep(int i, {int ms = 1500, double deepest = 80, bool full = true}) => RepRecord(
  index: i,
  full: full,
  deepestAngle: deepest,
  duration: Duration(milliseconds: ms),
  faultIds: const [],
);

/// Feeds smooth reps into the detector at 30 fps.
class _Feed {
  _Feed(this.detector, this.build);
  final ExerciseDetector detector;
  final PoseFrame Function(double angle, Duration t) build;
  var _t = Duration.zero;
  RepCounter? found;

  void hold(double a, int frames) {
    for (var i = 0; i < frames; i++) {
      _step(a);
    }
  }

  void move(double from, double to, int frames) {
    for (var i = 1; i <= frames; i++) {
      final k = (1 - math.cos(math.pi * i / frames)) / 2;
      _step(from + (to - from) * k);
    }
  }

  void _step(double a) {
    _t += const Duration(microseconds: 33333);
    found ??= detector.update(build(a, _t));
  }
}

void main() {
  group('range of motion', () {
    test('is 0 at the start angle and 1 at the target, both directions', () {
      expect(romFraction(pushUp, pushUp.startAngle), 0);
      expect(romFraction(pushUp, pushUp.targetAngle), closeTo(1, 1e-9));
      expect(romFraction(shoulderPress, shoulderPress.targetAngle), closeTo(1, 1e-9));
      final half = (shoulderPress.startAngle + shoulderPress.targetAngle) / 2;
      expect(romFraction(shoulderPress, half), closeTo(0.5, 1e-9));
      // Deeper than the target is still full range, not more.
      expect(romFraction(pushUp, pushUp.targetAngle - 20), 1);
    });

    test('averages as a percentage', () {
      final reps = [rep(1, deepest: pushUp.targetAngle), rep(2, deepest: pushUp.startAngle)];
      expect(averageRomPercent(pushUp, reps), 50);
      expect(averageRomPercent(pushUp, const []), isNull);
    });
  });

  group('fatigue warning', () {
    test('steady reps never warn', () {
      final m = FatigueMonitor(pushUp);
      for (var i = 1; i <= 12; i++) {
        expect(m.add(rep(i, deepest: pushUp.targetAngle - 5)), isNull);
      }
      expect(m.warned, isFalse);
    });

    test('warns once when reps slow down', () {
      final m = FatigueMonitor(pushUp);
      final out = [
        for (var i = 1; i <= 8; i++) m.add(rep(i, ms: i <= 5 ? 1400 : 2400, deepest: 80)),
      ];
      expect(out.whereType<String>().toList(), [FatigueMonitor.slowingMessage]);
      expect(m.warned, isTrue);
    });

    test('warns when the range shrinks', () {
      final m = FatigueMonitor(pushUp);
      final deep = pushUp.targetAngle - 5;
      final shallow = pushUp.targetAngle + 20;
      String? last;
      for (var i = 1; i <= 7; i++) {
        last ??= m.add(rep(i, deepest: i <= 5 ? deep : shallow));
      }
      expect(last, FatigueMonitor.shrinkingMessage);
    });

    test('warns when reps start cutting short', () {
      final m = FatigueMonitor(pushUp);
      for (var i = 1; i <= 5; i++) {
        m.add(rep(i));
      }
      m.add(rep(6, full: false));
      expect(m.add(rep(7, full: false)), FatigueMonitor.shrinkingMessage);
    });

    test('a slow first rep does not trigger it', () {
      final m = FatigueMonitor(pushUp);
      m.add(rep(1, ms: 4000));
      for (var i = 2; i <= 8; i++) {
        expect(m.add(rep(i)), isNull);
      }
    });
  });

  group('auto-detect', () {
    test('recognises push-ups and keeps the reps', () {
      final f = _Feed(ExerciseDetector(exercises), (a, t) => pushUpFrame(a, t));
      f.hold(170, 30);
      for (var i = 0; i < 3; i++) {
        f.move(170, 70, 30);
        f.hold(70, 5);
        f.move(70, 170, 30);
        f.hold(170, 10);
      }
      expect(f.found?.spec.id, 'push_up');
      expect(f.found!.fullReps, greaterThanOrEqualTo(2));
    });

    test('recognises bicep curls', () {
      final f = _Feed(ExerciseDetector(exercises), (a, t) => armFrame(a, t));
      f.hold(170, 30);
      for (var i = 0; i < 3; i++) {
        f.move(170, 50, 40);
        f.hold(50, 5);
        f.move(50, 170, 40);
        f.hold(170, 10);
      }
      expect(f.found?.spec.id, 'bicep_curl');
    });

    test('standing still detects nothing', () {
      final d = ExerciseDetector(exercises);
      final f = _Feed(d, (a, t) => armFrame(a, t));
      f.hold(170, 200);
      expect(f.found, isNull);
      expect(d.leading, isNull);
    });
  });
}
