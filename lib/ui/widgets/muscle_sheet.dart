import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../gym/activity.dart';
import '../../gym/gym_catalog.dart';
import '../../gym/muscles.dart';
import '../../gym/recovery.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../screens/exercise_detail_screen.dart';

/// Recovery colours: green = fresh, amber = recovering, red = sore.
abstract final class RecoveryColors {
  static const fresh = Color(0xFF3FA66B);
  static const recovering = Color(0xFFE39B2D);
  static const sore = Color(0xFFD5402D);

  static Color of(RecoveryStatus s) => switch (s) {
    RecoveryStatus.fresh => fresh,
    RecoveryStatus.recovering => recovering,
    RecoveryStatus.sore => sore,
  };

  /// Brighter versions for the 3D model, whose grey texture darkens them.
  static Color model(RecoveryStatus s) => switch (s) {
    RecoveryStatus.fresh => const Color(0xFF74EB8C),
    RecoveryStatus.recovering => const Color(0xFFFFC233),
    RecoveryStatus.sore => const Color(0xFFFF2A1A),
  };
}

/// Small coloured pill: "Fresh", "Recovering", "Sore".
class RecoveryPill extends StatelessWidget {
  const RecoveryPill(this.status, {super.key});
  final RecoveryStatus status;

  @override
  Widget build(BuildContext context) {
    final c = RecoveryColors.of(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(Radii.control),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            status.label,
            style: AppType.small.copyWith(color: c, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Everything about one muscle: recovery, when it was last trained, weekly
/// sets over two months, and the exercises for it.
Future<void> showMuscleSheet(
  BuildContext context, {
  required MuscleGroup muscle,
  required RecoveryMap recovery,
  required List<TrainingEvent> events,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
    ),
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.92,
      builder: (context, scroll) =>
          _MuscleSheet(muscle: muscle, recovery: recovery, events: events, scroll: scroll),
    ),
  );
}

class _MuscleSheet extends StatelessWidget {
  const _MuscleSheet({
    required this.muscle,
    required this.recovery,
    required this.events,
    required this.scroll,
  });

  final MuscleGroup muscle;
  final RecoveryMap recovery;
  final List<TrainingEvent> events;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final r = recovery.muscles[muscle]!;
    final weeks = volumeByWeek(events, recovery.now);
    final thisWeek = weeks.last.sets[muscle] ?? 0;
    final last = r.lastTrained;

    // What worked it on the last day it was trained.
    final lastDay = last == null ? null : dayOf(last);
    final lastExercises = lastDay == null
        ? const <GymExercise>[]
        : {
            for (final e in events)
              if (dayOf(e.at) == lastDay && e.setsFor(muscle) > 0) e.exercise.id: e.exercise,
          }.values.toList();

    final used = <String, int>{};
    for (final e in events) {
      if (e.exercise.primary.contains(muscle)) used[e.exercise.id] = (used[e.exercise.id] ?? 0) + 1;
    }
    final forIt = [
      for (final e in gymExercises)
        if (e.primary.contains(muscle) && e.category != GymCategory.cardio) e,
    ]..sort((a, b) => (used[b.id] ?? 0).compareTo(used[a.id] ?? 0));

    return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.m, Space.gutter, Space.xxl),
      children: [
        Center(
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: Palette.rule, borderRadius: BorderRadius.circular(2)),
          ),
        ),
        const SizedBox(height: Space.l),
        Row(
          children: [
            Expanded(child: Text(muscle.label, style: AppType.title)),
            RecoveryPill(r.status),
          ],
        ),
        const SizedBox(height: Space.s),
        Text(_statusLine(r), style: AppType.body),
        if (lastDay != null) ...[
          const SizedBox(height: Space.xs),
          Text(
            'Last trained ${_dayText(lastDay, recovery.now)}'
            '${lastExercises.isEmpty ? '' : ': ${lastExercises.map((e) => e.name).join(', ')}'}.',
            style: AppType.small,
          ),
        ],
        const SizedBox(height: Space.xl),
        Text('Weekly sets', style: AppType.heading),
        Text(
          '${_sets(thisWeek)} this week. Most people grow best with '
          '${weeklySetTarget.low} to ${weeklySetTarget.high} a week.',
          style: AppType.small,
        ),
        const SizedBox(height: Space.m),
        SizedBox(
          height: 120,
          child: _WeekBars(weeks: weeks, muscle: muscle),
        ),
        const SizedBox(height: Space.xl),
        Text(
          used.isEmpty ? 'Exercises for it' : 'Exercises for it, yours first',
          style: AppType.heading,
        ),
        const SizedBox(height: Space.s),
        for (final e in forIt.take(6))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(e.name, style: AppType.bodyStrong),
            subtitle: Text(
              used[e.id] == null
                  ? e.equipment.label
                  : '${e.equipment.label}. Logged ${used[e.id]} ${used[e.id] == 1 ? 'time' : 'times'}',
              style: AppType.small,
            ),
            trailing: const Icon(Icons.chevron_right_rounded, color: Palette.graphite),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => ExerciseDetailScreen(exercise: e))),
          ),
      ],
    );
  }

  static String _statusLine(MuscleRecovery r) => switch (r.status) {
    RecoveryStatus.fresh => 'Ready to train.',
    RecoveryStatus.recovering =>
      'Recovering. Fresh again in ${recoveryTimeText(r.hoursToFresh)}. Light work is fine.',
    RecoveryStatus.sore =>
      'Still worked from recent training. Give it ${recoveryTimeText(r.hoursToFresh)}.',
  };

  static String _dayText(DateTime day, DateTime now) {
    final diff = (dayOf(now).difference(day).inHours / 24).round();
    return switch (diff) {
      0 => 'today',
      1 => 'yesterday',
      < 7 => 'on ${DateFormat('EEEE').format(day)}',
      _ => 'on ${DateFormat('d MMMM').format(day)}',
    };
  }
}

String _sets(double n) {
  final text = n == n.roundToDouble() ? '${n.round()}' : n.toStringAsFixed(1);
  return '$text ${n == 1 ? 'set' : 'sets'}';
}

/// One bar per week; the 10 to 20 set band shaded behind.
class _WeekBars extends StatelessWidget {
  const _WeekBars({required this.weeks, required this.muscle});
  final List<WeekVolume> weeks;
  final MuscleGroup muscle;

  @override
  Widget build(BuildContext context) {
    final values = [for (final w in weeks) w.sets[muscle] ?? 0];
    // Scale to the data (at least 12 sets tall), so small weeks are readable;
    // the 10 to 20 band is cut off at the top when it doesn't fit.
    final top = [12.0, ...values].reduce((a, b) => a > b ? a : b) * 1.3;
    return Semantics(
      label: 'Sets per week, oldest first: ${values.map((v) => v.round()).join(', ')}',
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) {
          const labelH = 18.0;
          final h = box.maxHeight - labelH;
          double y(double v) => h * (1 - v / top);
          return Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: y(weeklySetTarget.high.toDouble()).clamp(0.0, h),
                height:
                    y(weeklySetTarget.low.toDouble()) -
                    y(weeklySetTarget.high.toDouble()).clamp(0.0, h),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: RecoveryColors.fresh.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < weeks.length; i++)
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (values[i] > 0)
                            Text(
                              '${values[i].round()}',
                              style: AppType.small.copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: Palette.slate,
                              ),
                            ),
                          Container(
                            height: values[i] == 0
                                ? 3
                                : (h - y(values[i])).clamp(3.0, h),
                            margin: const EdgeInsets.symmetric(horizontal: 5),
                            decoration: BoxDecoration(
                              color: i == weeks.length - 1
                                  ? Palette.accent
                                  : values[i] == 0
                                  ? Palette.rule
                                  : Palette.accentSoft,
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                          SizedBox(
                            height: labelH,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Text(
                                DateFormat('d/M').format(weeks[i].weekStart),
                                style: AppType.small.copyWith(fontSize: 10),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
