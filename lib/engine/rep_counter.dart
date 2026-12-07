import 'dart:math' as math;

import 'exercise.dart';
import 'geometry.dart';
import 'pose.dart';
import 'smoothing.dart';

enum RepPhase {
  /// Waiting for the user to hold the start position (in position, joint straight).
  waiting,

  /// Joint straight, between reps.
  top,

  /// Bending, hasn't reached full depth yet.
  lowering,

  /// Reached full depth, straightening again.
  rising,
}

class RepRecord {
  const RepRecord({
    required this.index,
    required this.full,
    required this.deepestAngle,
    required this.duration,
    required this.faultIds,
  });

  /// 1-based position in the set, counting short reps too.
  final int index;

  /// True when the rep reached the target and returned to the start.
  final bool full;

  /// The joint angle closest to the target reached in the rep, in degrees.
  /// (The smallest angle for push-ups and curls, the largest for presses.)
  final double deepestAngle;
  final Duration duration;
  final List<String> faultIds;

  /// 0..100. Short reps score 0; each form fault on a full rep costs 25.
  int get score => full ? math.max(0, 100 - 25 * faultIds.length) : 0;
}

class CounterUpdate {
  const CounterUpdate({
    required this.visible,
    required this.phase,
    this.angle,
    this.completed,
    this.cue,
  });

  /// False when the tracked joints aren't in view; counting is paused.
  final bool visible;
  final RepPhase phase;

  /// Smoothed joint angle in degrees, null when not visible.
  final double? angle;

  /// Set on the frame a rep finishes (full or short).
  final RepRecord? completed;

  /// A fault to tell the user about right now.
  final Fault? cue;
}

/// Turns a stream of pose frames into reps.
///
/// A rep is: leave `spec.startAngle` → reach `spec.targetAngle` → return
/// past `spec.startAngle`. Turning back early is a short rep.
///
/// Internally every angle is mapped so "toward the target" means "smaller",
/// which lets one state machine handle both bending exercises (push-ups,
/// curls) and opening ones (presses, raises).
///
/// Real camera input is noisy, so the counter also:
/// - only starts once the user has held the start position for [settle];
/// - drops a rep in progress if the user leaves the exercise position for
///   longer than [outOfPositionGrace] (walking to the phone, standing up);
/// - ignores physically impossible angles and single-frame jumps;
/// - ignores "reps" shorter than [minRepDuration].
class RepCounter {
  RepCounter(
    this.spec, {
    this.minVisibility = 0.5,
    this.settle = const Duration(milliseconds: 500),
    this.outOfPositionGrace = const Duration(milliseconds: 1500),
    this.minRepDuration = const Duration(milliseconds: 350),
  });

  final ExerciseSpec spec;
  final double minVisibility;
  final Duration settle;
  final Duration outOfPositionGrace;
  final Duration minRepDuration;

  final List<RepRecord> reps = [];
  int get fullReps => reps.where((r) => r.full).length;
  int get shortReps => reps.length - fullReps;

  static const _entryMargin = 8.0;
  static const _turnaround = 20.0;

  /// Largest believable change in raw angle between consecutive frames.
  static const _maxJump = 45.0;

  /// After this many rejected frames in a row, accept the new value as real.
  static const _maxRejects = 3;

  late final double _sign = spec.closesFirst ? 1 : -1;
  late final double _start = _sign * spec.startAngle;
  late final double _target = _sign * spec.targetAngle;

  final _filter = OneEuroFilter();
  RepPhase _phase = RepPhase.waiting;
  Side? _side;

  double? _lastRaw;
  int _rejects = 0;
  double? _lastAngle;

  Duration? _readySince;
  Duration? _outOfPositionSince;

  double _deepest = 180;
  double _highestSinceBottom = 0;
  Duration _repStart = Duration.zero;
  PoseFrame? _deepestFrame;
  final Map<String, int> _streaks = {};
  final Set<String> _repFaults = {};

  RepPhase get phase => _phase;

  CounterUpdate update(PoseFrame frame) {
    final side = _pickSide(frame);
    if (side == null) {
      return CounterUpdate(visible: false, phase: _phase);
    }
    _side = side;

    final (a, b, c) = spec.angleJoints;
    final raw = angleAt(frame.limb(a, side)!, frame.limb(b, side)!, frame.limb(c, side)!);
    if (!_plausible(raw)) {
      return CounterUpdate(visible: true, phase: _phase, angle: _lastAngle);
    }
    final angle = _filter.filter(raw, frame.timestamp.inMicroseconds / 1e6);
    _lastAngle = angle;

    if (!_trackPosition(frame, side)) {
      return CounterUpdate(visible: true, phase: _phase, angle: angle);
    }

    // m: the angle in "smaller is toward the target" space.
    final m = _sign * angle;

    Fault? cue;
    if (_phase == RepPhase.lowering || _phase == RepPhase.rising) {
      cue = _checkThroughoutRules(frame, side);
      if (m < _deepest) {
        _deepest = m;
        _deepestFrame = frame;
      }
    }

    RepRecord? completed;
    switch (_phase) {
      case RepPhase.waiting:
        if (m >= _start) {
          final since = _readySince ??= frame.timestamp;
          if (frame.timestamp - since >= settle) _phase = RepPhase.top;
        } else {
          _readySince = null;
        }
      case RepPhase.top:
        if (m < _start - _entryMargin) _startRep(frame, m);
      case RepPhase.lowering:
        if (m <= _target) {
          _phase = RepPhase.rising;
          _highestSinceBottom = m;
        } else if (m >= _start) {
          completed = _finish(frame, full: false, extraFault: spec.shallowFault);
          if (completed != null) cue = spec.shallowFault;
          _phase = RepPhase.top;
        }
      case RepPhase.rising:
        _highestSinceBottom = math.max(_highestSinceBottom, m);
        if (m >= _start) {
          final deepFaults = _checkDeepestRules(side);
          final blocked = deepFaults.any((r) => r.blocksRep);
          completed = _finish(frame, full: !blocked);
          if (completed != null) {
            if (deepFaults.isNotEmpty) {
              cue = deepFaults.first.fault;
            } else if (completed.full && completed.faultIds.contains(spec.tempoFault?.id)) {
              cue = spec.tempoFault;
            }
          }
          _phase = RepPhase.top;
        } else if (_highestSinceBottom > _target + _turnaround + 5 &&
            _highestSinceBottom - m > _turnaround) {
          // Went back toward the target without returning to the start:
          // short rep, and the next one starts now.
          completed = _finish(frame, full: false, extraFault: spec.lockoutFault);
          if (completed != null) cue = spec.lockoutFault;
          _startRep(frame, m);
          if (m <= _target) {
            _phase = RepPhase.rising;
            _highestSinceBottom = m;
          }
        }
    }

    return CounterUpdate(
      visible: true,
      phase: _phase,
      angle: angle,
      completed: completed,
      cue: cue,
    );
  }

  /// Rejects impossible angles and sudden single-frame jumps. A jump that
  /// persists for a few frames is accepted as real movement.
  bool _plausible(double raw) {
    if (raw < spec.minPlausibleAngle) return false;
    final last = _lastRaw;
    if (last != null && (raw - last).abs() > _maxJump && _rejects < _maxRejects) {
      _rejects++;
      return false;
    }
    _rejects = 0;
    _lastRaw = raw;
    return true;
  }

  /// Returns false while the user is out of the exercise position. After the
  /// grace period, any rep in progress is dropped and counting waits again.
  bool _trackPosition(PoseFrame frame, Side side) {
    if (spec.inPosition(frame, side)) {
      _outOfPositionSince = null;
      return true;
    }
    _readySince = null;
    final since = _outOfPositionSince ??= frame.timestamp;
    if (frame.timestamp - since >= outOfPositionGrace) {
      _phase = RepPhase.waiting;
    }
    return _phase != RepPhase.waiting;
  }

  void _startRep(PoseFrame frame, double m) {
    _phase = RepPhase.lowering;
    _deepest = m;
    _deepestFrame = frame;
    _repStart = frame.timestamp;
    _streaks.clear();
    _repFaults.clear();
  }

  /// Records the rep, or returns null if it was too quick to be real.
  RepRecord? _finish(PoseFrame frame, {required bool full, Fault? extraFault}) {
    final duration = frame.timestamp - _repStart;
    if (duration < minRepDuration) return null;
    final tempo = spec.minTempo;
    final rushed = full && tempo != null && duration < tempo;
    final faults = {..._repFaults, ?extraFault?.id, if (rushed) ?spec.tempoFault?.id};
    final record = RepRecord(
      index: reps.length + 1,
      full: full,
      deepestAngle: _sign * _deepest,
      duration: duration,
      faultIds: faults.toList(),
    );
    reps.add(record);
    return record;
  }

  Fault? _checkThroughoutRules(PoseFrame frame, Side side) {
    Fault? newFault;
    for (final rule in spec.rules) {
      if (rule.phase != CheckPhase.throughout) continue;
      final id = rule.fault.id;
      if (rule.check(frame, side)) {
        final streak = (_streaks[id] ?? 0) + 1;
        _streaks[id] = streak;
        if (streak >= rule.minFrames && _repFaults.add(id)) {
          newFault ??= rule.fault;
        }
      } else {
        _streaks[id] = 0;
      }
    }
    return newFault;
  }

  List<FormRule> _checkDeepestRules(Side side) {
    final frame = _deepestFrame;
    if (frame == null) return const [];
    final failed = [
      for (final rule in spec.rules)
        if (rule.phase == CheckPhase.atDeepest && rule.check(frame, side)) rule,
    ];
    for (final rule in failed) {
      _repFaults.add(rule.fault.id);
    }
    return failed;
  }

  /// The side of the body facing the camera, or null if neither is clearly visible.
  /// Sticks with the current side unless the other is clearly better, so the
  /// angle doesn't jump between arms mid-rep.
  Side? _pickSide(PoseFrame frame) {
    for (final j in spec.extraJoints) {
      if ((frame[j]?.visibility ?? 0) < minVisibility) return null;
    }
    double score(Side s) {
      var min = 1.0;
      for (final limb in spec.trackedLimbs) {
        min = math.min(min, frame.limb(limb, s)?.visibility ?? 0);
      }
      return min;
    }

    final left = score(Side.left), right = score(Side.right);
    final current = _side;
    Side best;
    if (current == null) {
      best = left >= right ? Side.left : Side.right;
    } else {
      final other = current == Side.left ? Side.right : Side.left;
      final cur = current == Side.left ? left : right;
      final oth = current == Side.left ? right : left;
      best = oth > cur + 0.15 ? other : current;
    }
    final bestScore = best == Side.left ? left : right;
    return bestScore >= minVisibility ? best : null;
  }
}
