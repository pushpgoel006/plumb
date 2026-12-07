import 'dart:math' as math;

/// A body point in upright image pixels (x right, y down).
class Landmark {
  const Landmark(this.x, this.y, {this.visibility = 1});

  final double x;
  final double y;

  /// 0..1, how sure the pose model is that this point is in view.
  final double visibility;
}

/// Angle in degrees at [b], formed by the segments b→a and b→c. Range 0..180.
double angleAt(Landmark a, Landmark b, Landmark c) {
  final abx = a.x - b.x, aby = a.y - b.y;
  final cbx = c.x - b.x, cby = c.y - b.y;
  final mag = math.sqrt(abx * abx + aby * aby) * math.sqrt(cbx * cbx + cby * cby);
  if (mag == 0) return 180;
  final cos = ((abx * cbx + aby * cby) / mag).clamp(-1.0, 1.0);
  return math.acos(cos) * 180 / math.pi;
}

/// Angle in degrees between the segment from→to and straight up. 0 = upright.
double angleFromVertical(Landmark from, Landmark to) {
  final dx = to.x - from.x, dy = to.y - from.y;
  final len = math.sqrt(dx * dx + dy * dy);
  if (len == 0) return 0;
  return math.acos((-dy / len).clamp(-1.0, 1.0)) * 180 / math.pi;
}

/// How far [p] sits below the line through [a] and [c], in pixels.
/// Positive means lower on screen (larger y), negative means higher.
double offsetBelowLine(Landmark a, Landmark c, Landmark p) {
  final run = c.x - a.x;
  if (run.abs() < 1e-6) return 0;
  final t = (p.x - a.x) / run;
  return p.y - (a.y + t * (c.y - a.y));
}
