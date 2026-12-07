import 'dart:math' as math;

/// One Euro filter (Casiez et al., 2012). Smooths jitter when the value is
/// still, and follows quickly when it moves fast. Used on joint angles so
/// pose-model noise doesn't create phantom reps.
class OneEuroFilter {
  OneEuroFilter({this.minCutoff = 1.2, this.beta = 0.015, this.derivativeCutoff = 1.0});

  final double minCutoff;
  final double beta;
  final double derivativeCutoff;

  double? _x;
  double _dx = 0;
  double? _t;

  /// [t] is in seconds and must increase between calls.
  double filter(double value, double t) {
    final prevX = _x, prevT = _t;
    if (prevX == null || prevT == null || t <= prevT) {
      _x = value;
      _t = t;
      _dx = 0;
      return value;
    }
    final dt = t - prevT;
    final aD = _alpha(derivativeCutoff, dt);
    _dx = aD * ((value - prevX) / dt) + (1 - aD) * _dx;
    final a = _alpha(minCutoff + beta * _dx.abs(), dt);
    final x = a * value + (1 - a) * prevX;
    _x = x;
    _t = t;
    return x;
  }

  void reset() {
    _x = null;
    _t = null;
    _dx = 0;
  }

  static double _alpha(double cutoff, double dt) {
    final tau = 1 / (2 * math.pi * cutoff);
    return 1 / (1 + tau / dt);
  }
}
