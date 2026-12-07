import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app.dart';
import '../../data/workout_store.dart';
import '../../engine/exercise.dart';
import '../../engine/exercises.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/soft_card.dart';
import 'guide_screen.dart';
import 'setup_screen.dart';

class _TrainData {
  const _TrainData({required this.weekReps, required this.last, required this.best});
  final int weekReps;
  final SavedSet? last;
  final Map<String, int> best;
}

/// Home. One sentence about this week, then the exercises as full-width rows.
class TrainScreen extends StatefulWidget {
  const TrainScreen({super.key, required this.onSetSaved});

  final VoidCallback onSetSaved;

  @override
  State<TrainScreen> createState() => _TrainScreenState();
}

class _TrainScreenState extends State<TrainScreen> {
  late Future<_TrainData> _data;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _data = _load(AppScope.storeOf(context));
  }

  Future<_TrainData> _load(WorkoutStore store) async {
    final week = await store.sets(since: startOfWeek(DateTime.now()));
    final last = await store.sets(limit: 1);
    return _TrainData(
      weekReps: week.fold(0, (sum, s) => sum + s.fullReps),
      last: last.isEmpty ? null : last.first,
      best: await store.bestSets(),
    );
  }

  /// First time with an exercise: show the 3D guide. After that, go straight to setup.
  Future<void> _open(ExerciseSpec spec, {required bool firstTime}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => firstTime ? GuideScreen(spec: spec) : SetupScreen(spec: spec),
      ),
    );
    widget.onSetSaved();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_TrainData>(
      future: _data,
      builder: (context, snap) {
        final data = snap.data;
        return ListView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xxl, Space.gutter, navClearance),
          children: [
            Text(
              DateFormat('EEEE d MMMM').format(DateTime.now()),
              textAlign: TextAlign.center,
              style: AppType.small,
            ),
            const SizedBox(height: Space.s),
            Text(_headline(data), textAlign: TextAlign.center, style: AppType.display),
            const SizedBox(height: Space.xl),
            if (data != null)
              SoftCard(
                child: Row(
                  children: [
                    Expanded(child: Text(_lastLine(data.last), style: AppType.bodyStrong)),
                    const SizedBox(width: Space.m),
                    Container(
                      width: 48,
                      height: 48,
                      decoration: const BoxDecoration(
                        color: Palette.accent,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.bolt_rounded, color: Palette.onAccent),
                    ),
                  ],
                ),
              ),
            for (final group in Equipment.values) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.xs, Space.xxl, 0, Space.m),
                child: Text(group.label, style: AppType.heading),
              ),
              for (final spec in exercises.where((e) => e.equipment == group)) ...[
                _ExerciseRow(
                  spec: spec,
                  best: data?.best[spec.id],
                  onTap: () => _open(spec, firstTime: data?.best[spec.id] == null),
                ),
                const SizedBox(height: Space.m),
              ],
            ],
          ],
        );
      },
    );
  }

  String _headline(_TrainData? data) {
    if (data == null) return ' ';
    if (data.weekReps == 0) return 'Pick an exercise to start.';
    return '${data.weekReps} ${data.weekReps == 1 ? 'rep' : 'reps'} this week.';
  }

  String _lastLine(SavedSet? last) {
    if (last == null) {
      return 'Prop your phone up, step back, and the app counts the reps that reach full range.';
    }
    final spec = exerciseById(last.exerciseId);
    final days = DateTime.now().difference(last.startedAt).inDays;
    final when = switch (days) {
      0 => 'today',
      1 => 'yesterday',
      _ => '$days days ago',
    };
    final name = last.fullReps == 1 ? spec.name.toLowerCase() : spec.plural;
    return 'Last set: ${last.fullReps} $name, $when.';
  }
}

class _ExerciseRow extends StatelessWidget {
  const _ExerciseRow({required this.spec, required this.best, required this.onTap});

  final ExerciseSpec spec;
  final int? best;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      onTap: onTap,
      radius: Radii.inner + 4,
      padding: const EdgeInsets.fromLTRB(Space.m, Space.m, Space.l, Space.m),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(color: Palette.chalk, shape: BoxShape.circle),
            child: Icon(
              spec.equipment == Equipment.dumbbells
                  ? Icons.fitness_center_rounded
                  : Icons.accessibility_new_rounded,
              color: Palette.slate,
            ),
          ),
          const SizedBox(width: Space.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(spec.name, style: AppType.heading),
                Text(spec.muscles, style: AppType.small),
              ],
            ),
          ),
          const SizedBox(width: Space.s),
          if (best == null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: 6),
              decoration: BoxDecoration(
                color: Palette.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(Radii.control),
              ),
              child: Text('New', style: AppType.small.copyWith(color: Palette.accent)),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('$best', style: AppType.figure),
                Text('best set', style: AppType.small.copyWith(fontSize: 12)),
              ],
            ),
        ],
      ),
    );
  }
}
