import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../data/dashboard_stats.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

// ---------------------------------------------------------------------------
// Training calendar: one month, trained days filled with the accent.
// ---------------------------------------------------------------------------

class TrainingCalendar extends StatelessWidget {
  const TrainingCalendar({
    super.key,
    required this.month,
    required this.trainedDays,
    required this.today,
    this.selected,
    this.onSelect,
    this.weekBand,
  });

  /// Monday of a week to mark with a soft band across its row.
  final DateTime? weekBand;

  /// Any day in the month to show.
  final DateTime month;
  final Set<DateTime> trainedDays;
  final DateTime today;

  /// The picked day (midnight), drawn as a dark circle.
  final DateTime? selected;
  final ValueChanged<DateTime>? onSelect;

  static const _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final lead = first.weekday - DateTime.monday;
    final cells = lead + daysInMonth;
    final rows = (cells / 7).ceil();
    final todayKey = DateTime(today.year, today.month, today.day);

    return Column(
      children: [
        Row(
          children: [
            for (final d in _weekdays)
              Expanded(
                child: Text(
                  d,
                  textAlign: TextAlign.center,
                  style: AppType.small.copyWith(fontSize: 12),
                ),
              ),
          ],
        ),
        const SizedBox(height: Space.s),
        for (var r = 0; r < rows; r++)
          AnimatedContainer(
            duration: Motion.quick,
            margin: const EdgeInsets.symmetric(vertical: 1),
            decoration: BoxDecoration(
              color:
                  weekBand != null &&
                      DateTime(month.year, month.month, r * 7 - lead + 1) == weekBand
                  ? Palette.accent.withValues(alpha: 0.13)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(Radii.control),
            ),
            child: Row(
              children: [
                for (var c = 0; c < 7; c++)
                  Expanded(child: _cell(r * 7 + c - lead + 1, daysInMonth, todayKey)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _cell(int day, int daysInMonth, DateTime todayKey) {
    if (day < 1 || day > daysInMonth) return const SizedBox(height: 36);
    final date = DateTime(month.year, month.month, day);
    final trained = trainedDays.contains(date);
    final isToday = date == todayKey;
    final isSelected = date == selected;
    final future = date.isAfter(todayKey);
    final fill = isSelected
        ? Palette.slate
        : trained
        ? Palette.accent
        : Colors.transparent;
    final textColor = isSelected || trained
        ? Palette.onAccent
        : future
        ? Palette.rule
        : Palette.slate;
    return Semantics(
      label:
          '${DateFormat('d MMMM').format(date)}${trained ? ', trained' : ''}'
          '${isSelected ? ', selected' : ''}',
      button: onSelect != null && !future,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onSelect == null || future ? null : () => onSelect!(date),
        child: Center(
          child: AnimatedContainer(
            duration: Motion.quick,
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: fill,
              border: isSelected && trained
                  ? Border.all(color: Palette.accent, width: 3)
                  : isToday && !trained && !isSelected
                  ? Border.all(color: Palette.slate, width: 1.5)
                  : null,
            ),
            child: Text(
              '$day',
              style: (trained || isSelected ? AppType.bodyStrong : AppType.body).copyWith(
                fontSize: 14,
                color: textColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Improvement chart: reps per set over time, a line with a soft fill.
// ---------------------------------------------------------------------------

class ImprovementChart extends StatelessWidget {
  const ImprovementChart({super.key, required this.sessions, this.height = 160});

  final List<SessionPoint> sessions;
  final double height;

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMM');
    final first = sessions.first.at, last = sessions.last.at;
    final sameDay = first.year == last.year && first.month == last.month && first.day == last.day;
    final startLabel = sameDay ? 'First set' : fmt.format(first);
    final endLabel = sameDay ? 'Latest set' : fmt.format(last);
    return Semantics(
      label: 'Reps per set: ${sessions.map((s) => s.reps).join(', ')}',
      excludeSemantics: true,
      child: Column(
        children: [
          SizedBox(
            height: height,
            child: CustomPaint(size: Size.infinite, painter: _LinePainter(sessions)),
          ),
          const SizedBox(height: Space.s),
          Row(
            children: [
              Text(startLabel, style: AppType.small.copyWith(fontSize: 12)),
              const Spacer(),
              Text(endLabel, style: AppType.small.copyWith(fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.sessions);
  final List<SessionPoint> sessions;

  @override
  void paint(Canvas canvas, Size size) {
    final values = [for (final s in sessions) s.reps.toDouble()];
    final hi = math.max(1.0, values.reduce(math.max));
    const top = 22.0, bottom = 6.0, side = 8.0;
    double x(int i) => side + (size.width - 2 * side) * i / (values.length - 1);
    double y(double v) => top + (size.height - top - bottom) * (1 - v / hi);

    // Faint guide lines at 0 and the best.
    final guide = Paint()
      ..color = Palette.rule
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, y(0)), Offset(size.width, y(0)), guide);
    for (var dx = 0.0; dx < size.width; dx += 8) {
      canvas.drawLine(Offset(dx, y(hi)), Offset(math.min(dx + 4, size.width), y(hi)), guide);
    }

    final line = Path()..moveTo(x(0), y(values[0]));
    for (var i = 1; i < values.length; i++) {
      // Smooth curve through the points.
      final cx = (x(i - 1) + x(i)) / 2;
      line.cubicTo(cx, y(values[i - 1]), cx, y(values[i]), x(i), y(values[i]));
    }
    final fill = Path.from(line)
      ..lineTo(x(values.length - 1), y(0))
      ..lineTo(x(0), y(0))
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Palette.accent.withValues(alpha: 0.28), Palette.accent.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = Palette.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    for (var i = 0; i < values.length; i++) {
      final last = i == values.length - 1;
      final p = Offset(x(i), y(values[i]));
      canvas.drawCircle(p, last ? 7 : 4.5, Paint()..color = Palette.surface);
      canvas.drawCircle(p, last ? 5 : 3, Paint()..color = last ? Palette.accent : Palette.slate);
    }

    // Label the latest value above its point.
    final tp = TextPainter(
      text: TextSpan(text: '${sessions.last.reps}', style: AppType.bodyStrong),
      textDirection: TextDirection.ltr,
    )..layout();
    final lp = Offset(x(values.length - 1), y(values.last));
    tp.paint(
      canvas,
      Offset(
        (lp.dx - tp.width / 2).clamp(0, size.width - tp.width),
        math.max(0, lp.dy - tp.height - 8),
      ),
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.sessions != sessions;
}

// ---------------------------------------------------------------------------
// Score ring: a single accent arc around the form score.
// ---------------------------------------------------------------------------

class ScoreRing extends StatelessWidget {
  const ScoreRing({super.key, required this.score, this.size = 120});

  /// 0..100
  final int score;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _ScoreRingPainter(score / 100),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$score', style: AppType.title.copyWith(fontSize: 32)),
              Text('of 100', style: AppType.small.copyWith(fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScoreRingPainter extends CustomPainter {
  _ScoreRingPainter(this.value);
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.1;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.width / 2 - stroke / 2,
    );
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, p..color = Palette.inset);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * value.clamp(0.0, 1.0),
      false,
      p..color = Palette.accent,
    );
  }

  @override
  bool shouldRepaint(_ScoreRingPainter old) => old.value != value;
}
