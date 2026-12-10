import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../app.dart';
import '../../data/units.dart';
import '../../data/workout_store.dart';
import '../../engine/exercises.dart' as camera;
import '../../gym/gym_catalog.dart';
import '../../gym/strength.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/exercise_icon.dart';
import '../widgets/soft_card.dart';
import 'guide_screen.dart';

enum _Metric {
  oneRepMax('Est. 1RM'),
  topWeight('Top weight'),
  volume('Volume');

  const _Metric(this.label);
  final String label;

  double? of(StrengthSession s) => switch (this) {
    _Metric.oneRepMax => s.bestOneRepMax,
    _Metric.topWeight => s.topSet?.weightKg,
    _Metric.volume => s.volume > 0 ? s.volume : null,
  };
}

/// One exercise's strength story: the overload trend, a progression chart,
/// personal records and every session.
class ExerciseDetailScreen extends StatefulWidget {
  const ExerciseDetailScreen({super.key, required this.exercise});

  final GymExercise exercise;

  @override
  State<ExerciseDetailScreen> createState() => _ExerciseDetailScreenState();
}

class _ExerciseDetailScreenState extends State<ExerciseDetailScreen> {
  late Future<List<StrengthSession>> _sessions;
  _Metric _metric = _Metric.oneRepMax;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sessions = AppScope.storeOf(
      context,
    ).logEntries(exerciseId: widget.exercise.id).then(sessionsFrom);
  }

  @override
  Widget build(BuildContext context) {
    final ex = widget.exercise;
    return Scaffold(
      appBar: AppBar(),
      body: FutureBuilder<List<StrengthSession>>(
        future: _sessions,
        builder: (context, snap) {
          final sessions = snap.data;
          return ListView(
            padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.huge),
            children: [
              Row(
                children: [
                  ExerciseIcon(ex, size: 64),
                  const SizedBox(width: Space.l),
                  Expanded(child: Text(ex.name, style: AppType.display)),
                ],
              ),
              const SizedBox(height: Space.xs),
              Text(
                '${ex.equipment.label}. ${ex.musclesText}'
                '${ex.perHand && !ex.oneSided ? ' Weights are per hand.' : ''}',
                style: AppType.small,
              ),
              const SizedBox(height: Space.xl),
              if (sessions == null)
                const SizedBox(height: 300)
              else if (sessions.isEmpty)
                _empty()
              else
                ..._content(sessions),
              if (ex.cameraTracked) ...[
                const SizedBox(height: Space.l),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          GuideScreen(spec: camera.exerciseById(ex.id), fromSetup: true),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: const StadiumBorder(),
                    foregroundColor: Palette.slate,
                    side: BorderSide(color: Palette.rule),
                  ),
                  icon: const Icon(Icons.threed_rotation),
                  label: const Text('Watch how to do it'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _empty() => SoftCard(
    padding: const EdgeInsets.all(Space.xl),
    child: Text(
      'You haven\'t logged this yet. Log it from the Log tab with weight and reps, and your '
      'progression shows up here.',
      style: AppType.body,
    ),
  );

  List<Widget> _content(List<StrengthSession> sessions) {
    final weighted = sessions.where((s) => s.hasWeights).toList();
    final trend = overloadTrend(sessions);
    final records = recordHistory(sessions);
    final recordDays = {for (final r in records) r.$1.day};
    return [
      _BestsCard(sessions: sessions),
      const SizedBox(height: Space.l),
      _TrendCard(trend: trend),
      const SizedBox(height: Space.l),
      if (weighted.length >= 2) ...[
        _ChartCard(
          sessions: weighted,
          metric: _metric,
          recordDays: recordDays,
          onMetric: (m) => setState(() => _metric = m),
        ),
        const SizedBox(height: Space.l),
      ],
      if (records.isNotEmpty) ...[_RecordsCard(records: records), const SizedBox(height: Space.l)],
      Padding(
        padding: const EdgeInsets.only(left: Space.xs, top: Space.s, bottom: Space.m),
        child: Text('History', style: AppType.heading),
      ),
      for (final s in sessions.reversed) ...[
        _SessionCard(
          session: s,
          records: [
            for (final r in records)
              if (r.$1.day == s.day) r.$2,
          ],
        ),
        const SizedBox(height: Space.s),
      ],
    ];
  }
}

/// Best estimated 1RM, heaviest set and session count, side by side.
class _BestsCard extends StatelessWidget {
  const _BestsCard({required this.sessions});
  final List<StrengthSession> sessions;

  @override
  Widget build(BuildContext context) {
    final e1 = [for (final s in sessions) ?s.bestOneRepMax];
    LogSet? heaviest;
    for (final s in sessions) {
      final t = s.topSet;
      if (t != null && (heaviest == null || t.weightKg! > heaviest.weightKg!)) heaviest = t;
    }

    Widget stat(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppType.small.copyWith(fontSize: 12)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: AppType.figure),
          ),
        ],
      ),
    );

    Widget divider() => Container(
      width: 1,
      height: 40,
      margin: const EdgeInsets.symmetric(horizontal: Space.m),
      color: Palette.rule,
    );

    return SoftCard(
      child: Row(
        children: [
          stat(
            'Best est. 1RM',
            e1.isEmpty ? '–' : formatWeight(e1.reduce(math.max).roundToDouble()),
          ),
          divider(),
          stat('Heaviest set', heaviest?.text ?? '–'),
          divider(),
          stat('Sessions', '${sessions.length}'),
        ],
      ),
    );
  }
}

/// The overload verdict in a coloured card.
class _TrendCard extends StatelessWidget {
  const _TrendCard({required this.trend});
  final OverloadTrend trend;

  @override
  Widget build(BuildContext context) {
    final (icon, tint, title) = switch (trend.status) {
      OverloadStatus.progressing => (Icons.trending_up_rounded, Palette.accent, 'Progressing'),
      OverloadStatus.holding => (Icons.trending_flat_rounded, Palette.graphite, 'Holding'),
      OverloadStatus.stalled => (
        Icons.pause_circle_outline_rounded,
        const Color(0xFFC98A12),
        'Stalled',
      ),
      OverloadStatus.dropping => (Icons.trending_down_rounded, Palette.fault, 'Dropping'),
      OverloadStatus.starting => (Icons.flag_outlined, Palette.graphite, 'Getting started'),
    };
    return Container(
      padding: const EdgeInsets.all(Space.l + 2),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: tint.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
            child: Icon(icon, color: Palette.onAccent, size: 22),
          ),
          const SizedBox(width: Space.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Overload: $title', style: AppType.bodyStrong),
                Text(trend.message, style: AppType.body.copyWith(fontSize: 15)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.sessions,
    required this.metric,
    required this.recordDays,
    required this.onMetric,
  });

  final List<StrengthSession> sessions;
  final _Metric metric;
  final Set<DateTime> recordDays;
  final ValueChanged<_Metric> onMetric;

  @override
  Widget build(BuildContext context) {
    final points = [
      for (final s in sessions)
        if (metric.of(s) case final double v) (s.day, v, recordDays.contains(s.day)),
    ];
    final fmt = DateFormat('d MMM');
    return SoftCard(
      padding: const EdgeInsets.all(Space.l + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Progression', style: AppType.heading),
          const SizedBox(height: Space.s),
          Wrap(
            spacing: Space.s,
            children: [
              for (final m in _Metric.values)
                ChoiceChip(
                  label: Text(m.label),
                  selected: m == metric,
                  onSelected: (_) => onMetric(m),
                  showCheckmark: false,
                  labelStyle: AppType.small.copyWith(
                    color: m == metric ? Palette.onAccent : Palette.slate,
                    fontWeight: FontWeight.w600,
                  ),
                  selectedColor: Palette.slate,
                  backgroundColor: Palette.chalk,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                ),
            ],
          ),
          const SizedBox(height: Space.l),
          if (points.length < 2)
            SizedBox(
              height: 120,
              child: Center(
                child: Text(
                  metric == _Metric.topWeight
                      ? 'Log weights to see this chart.'
                      : 'Log weight and reps together to see this chart.',
                  style: AppType.small,
                ),
              ),
            )
          else ...[
            Semantics(
              label:
                  '${metric.label} by session: ${points.map((p) => '${fmt.format(p.$1)} ${formatWeight(p.$2.roundToDouble())}').join(', ')}',
              excludeSemantics: true,
              child: SizedBox(
                height: 180,
                child: CustomPaint(size: Size.infinite, painter: _LinePainter(points)),
              ),
            ),
            const SizedBox(height: Space.s),
            Row(
              children: [
                Text(fmt.format(points.first.$1), style: AppType.small.copyWith(fontSize: 12)),
                const Spacer(),
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Palette.surface,
                    border: Border.all(color: Palette.accent, width: 3),
                  ),
                ),
                const SizedBox(width: 6),
                Text('Record', style: AppType.small.copyWith(fontSize: 12)),
                const Spacer(),
                Text(fmt.format(points.last.$1), style: AppType.small.copyWith(fontSize: 12)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.points);
  final List<(DateTime, double, bool)> points;

  @override
  void paint(Canvas canvas, Size size) {
    final values = [for (final p in points) p.$2];
    var lo = values.reduce(math.min), hi = values.reduce(math.max);
    final pad = math.max((hi - lo) * 0.15, 2.5);
    lo -= pad;
    hi += pad;
    const top = 24.0, bottom = 8.0, side = 10.0;
    // Space points by date so gaps between sessions show.
    final t0 = points.first.$1.millisecondsSinceEpoch.toDouble();
    final t1 = points.last.$1.millisecondsSinceEpoch.toDouble();
    double x(int i) => t1 == t0
        ? size.width / 2
        : side + (size.width - 2 * side) * (points[i].$1.millisecondsSinceEpoch - t0) / (t1 - t0);
    double y(double v) => top + (size.height - top - bottom) * (1 - (v - lo) / (hi - lo));

    final grid = Paint()
      ..color = Palette.rule.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final gy = top + (size.height - top - bottom) * i / 3;
      canvas.drawLine(Offset(0, gy), Offset(size.width, gy), grid);
    }

    final path = Path()..moveTo(x(0), y(values[0]));
    for (var i = 1; i < points.length; i++) {
      final cx = (x(i - 1) + x(i)) / 2;
      path.cubicTo(cx, y(values[i - 1]), cx, y(values[i]), x(i), y(values[i]));
    }
    final fill = Path.from(path)
      ..lineTo(x(points.length - 1), size.height - bottom)
      ..lineTo(x(0), size.height - bottom)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Palette.accent.withValues(alpha: 0.22), Palette.accent.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = Palette.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    for (var i = 0; i < points.length; i++) {
      final p = Offset(x(i), y(values[i]));
      final record = points[i].$3;
      canvas.drawCircle(p, record ? 7 : 4.5, Paint()..color = Palette.surface);
      canvas.drawCircle(
        p,
        record ? 5.5 : 3,
        record
            ? (Paint()
                ..color = Palette.accent
                ..style = PaintingStyle.stroke
                ..strokeWidth = 3)
            : (Paint()..color = Palette.slate),
      );
    }

    // Latest value above the last point.
    final tp = TextPainter(
      text: TextSpan(
        text: formatWeight(values.last.roundToDouble()),
        style: AppType.small.copyWith(color: Palette.slate, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final lp = Offset(x(points.length - 1), y(values.last));
    tp.paint(
      canvas,
      Offset(
        (lp.dx - tp.width / 2).clamp(0, size.width - tp.width),
        math.max(0, lp.dy - tp.height - 10),
      ),
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.points != points;
}

/// The current best for each kind of record, with when it was set.
class _RecordsCard extends StatelessWidget {
  const _RecordsCard({required this.records});
  final List<(StrengthSession, PersonalRecord)> records;

  @override
  Widget build(BuildContext context) {
    final latest = <PrKind, (StrengthSession, PersonalRecord)>{};
    for (final r in records) {
      latest[r.$2.kind] = r; // later records replace earlier ones
    }
    final fmt = DateFormat('d MMM yyyy');
    return SoftCard(
      padding: const EdgeInsets.all(Space.l + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Personal records', style: AppType.heading),
          const SizedBox(height: Space.s),
          for (final kind in PrKind.values)
            if (latest[kind] case final r?)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.s),
                child: Row(
                  children: [
                    const Icon(Icons.emoji_events_rounded, color: Color(0xFFE0A31B), size: 22),
                    const SizedBox(width: Space.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(kind.label, style: AppType.small),
                          Text(r.$2.text, style: AppType.bodyStrong),
                        ],
                      ),
                    ),
                    Text(fmt.format(r.$1.day), style: AppType.small.copyWith(fontSize: 12)),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.session, required this.records});
  final StrengthSession session;
  final List<PersonalRecord> records;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final e1 = s.bestOneRepMax;
    return SoftCard(
      radius: Radii.inner,
      padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.l, Space.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(DateFormat('EEE d MMM yyyy').format(s.day), style: AppType.bodyStrong),
              ),
              if (e1 != null)
                Text(
                  'Est. 1RM ${formatWeight(e1.roundToDouble())}',
                  style: AppType.small.copyWith(fontSize: 12),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            s.sets.isEmpty ? 'Logged without sets' : s.sets.map((x) => x.text).join(',  '),
            style: AppType.small.copyWith(color: Palette.slate),
          ),
          if (records.isNotEmpty) ...[
            const SizedBox(height: Space.s),
            Wrap(
              spacing: Space.xs,
              runSpacing: Space.xs,
              children: [for (final r in records) _PrBadge(text: r.kind.label)],
            ),
          ],
        ],
      ),
    );
  }
}

class _PrBadge extends StatelessWidget {
  const _PrBadge({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: Space.s, vertical: 3),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF1D1),
      borderRadius: BorderRadius.circular(Radii.control),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.emoji_events_rounded, size: 14, color: Color(0xFFB57C0A)),
        const SizedBox(width: 4),
        Text(
          text,
          style: AppType.small.copyWith(
            fontSize: 11.5,
            color: const Color(0xFF8A5C00),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}
