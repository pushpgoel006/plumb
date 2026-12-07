import 'package:flutter/material.dart';

import '../../data/workout_store.dart';
import '../../engine/exercise.dart';
import '../../engine/fatigue.dart';
import '../../engine/rep_counter.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/rep_strip.dart';
import 'live_screen.dart';

/// What happened in the set, rep by rep, and what to change next time.
class SummaryScreen extends StatelessWidget {
  const SummaryScreen({super.key, required this.spec, required this.set, required this.reps});

  final ExerciseSpec spec;
  final SavedSet set;
  final List<RepRecord> reps;

  @override
  Widget build(BuildContext context) {
    final faultCounts = <String, int>{};
    for (final r in reps) {
      for (final id in r.faultIds) {
        faultCounts[id] = (faultCounts[id] ?? 0) + 1;
      }
    }
    final ranked = faultCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(top: Space.xxl, bottom: Space.xxl),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(spec.name, style: AppType.small),
                  const SizedBox(height: Space.s),
                  Text(
                    '${set.fullReps} ${set.fullReps == 1 ? 'rep' : 'reps'}',
                    style: AppType.display,
                  ),
                  const SizedBox(height: Space.m),
                  Text(_resultLine(), style: AppType.body),
                  if (averageRomPercent(spec, reps) case final rom?) ...[
                    const SizedBox(height: Space.s),
                    Text(
                      'Range of motion: $rom% of the full range on average.',
                      style: AppType.small,
                    ),
                  ],
                  if (set.fatigueWarned) ...[
                    const SizedBox(height: Space.xs),
                    Text(
                      'The fatigue warning came up, so this set went close to your limit.',
                      style: AppType.small,
                    ),
                  ],
                  const SizedBox(height: Space.xxxl),
                  Text('Rep by rep', style: AppType.heading),
                  const SizedBox(height: Space.l),
                  RepStrip(reps: reps, spec: spec),
                  const SizedBox(height: Space.s),
                  Text(
                    'Taller bars got closer to the target angle. Red bars had a form fault, '
                    'grey bars stopped short.',
                    style: AppType.small,
                  ),
                  const SizedBox(height: Space.xxxl),
                  Text('What to work on', style: AppType.heading),
                  const SizedBox(height: Space.s),
                ],
              ),
            ),
            if (ranked.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: Text(
                  'Nothing this set. Every rep reached full range with a clean position.',
                  style: AppType.body,
                ),
              )
            else
              for (final e in ranked) ...[
                _FaultRow(fault: spec.faultById(e.key), count: e.value),
                const Divider(indent: Space.gutter, endIndent: Space.gutter),
              ],
            const SizedBox(height: Space.xxxl),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pushReplacement(
                        MaterialPageRoute<void>(builder: (_) => LiveScreen(spec: spec)),
                      ),
                      child: const Text('Another set'),
                    ),
                  ),
                  const SizedBox(width: Space.m),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _resultLine() {
    final parts = <String>[];
    if (set.shortReps > 0) {
      parts.add('${set.shortReps} short of full range.');
    }
    parts.add('${set.duration.inSeconds} seconds.');
    final score = set.formScore;
    if (score != null) parts.add('Form score $score out of 100.');
    return parts.join(' ');
  }
}

class _FaultRow extends StatelessWidget {
  const _FaultRow({required this.fault, required this.count});

  final Fault? fault;
  final int count;

  @override
  Widget build(BuildContext context) {
    final f = fault;
    if (f == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.l, Space.gutter, Space.l),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(f.summary, style: AppType.bodyStrong),
                const SizedBox(height: Space.xs),
                Text(f.cue, style: AppType.small),
              ],
            ),
          ),
          const SizedBox(width: Space.l),
          Text('$count ${count == 1 ? 'rep' : 'reps'}', style: AppType.body),
        ],
      ),
    );
  }
}
