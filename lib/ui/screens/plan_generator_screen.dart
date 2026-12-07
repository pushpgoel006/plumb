import 'package:flutter/material.dart';

import '../../ai/coach_ai.dart';
import '../../ai/plan_generator.dart';
import '../../app.dart';
import '../../gym/day_classifier.dart';
import '../../gym/gym_catalog.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/soft_card.dart';

/// Pick days, goal and equipment; the local model writes a week of routines
/// to save. Pops true when routines were saved.
class PlanGeneratorScreen extends StatefulWidget {
  const PlanGeneratorScreen({super.key});

  @override
  State<PlanGeneratorScreen> createState() => _PlanGeneratorScreenState();
}

class _PlanGeneratorScreenState extends State<PlanGeneratorScreen> {
  int _days = 3;
  PlanGoal _goal = PlanGoal.muscle;
  final Set<Equipment> _equipment = {
    Equipment.barbell,
    Equipment.dumbbell,
    Equipment.cable,
    Equipment.machine,
    Equipment.bodyweight,
    Equipment.ezBar,
  };

  bool _working = false;
  bool _saving = false;
  GeneratedPlan? _plan;

  Future<void> _make() async {
    setState(() {
      _working = true;
      _plan = null;
    });
    final store = AppScope.storeOf(context);
    final entries = await store.logEntries(
      since: DateTime.now().subtract(const Duration(days: 120)),
    );
    final usage = <String, int>{};
    final lastWeights = <String, double>{};
    for (final e in entries) {
      usage[e.exerciseId] = (usage[e.exerciseId] ?? 0) + 1;
      final weights = [for (final s in e.sets) ?s.weightKg];
      if (weights.isNotEmpty) lastWeights[e.exerciseId] = weights.reduce((a, b) => a > b ? a : b);
    }
    final plan = await generatePlan(
      PlanRequest(days: _days, goal: _goal, equipment: _equipment),
      usage: usage,
      lastWeights: lastWeights,
    );
    if (!mounted) return;
    setState(() {
      _plan = plan;
      _working = false;
    });
  }

  Future<void> _save() async {
    final plan = _plan;
    if (plan == null) return;
    setState(() => _saving = true);
    final store = AppScope.storeOf(context);
    final navigator = Navigator.of(context);
    for (final r in plan.routines) {
      await store.saveRoutine(r);
    }
    navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Scaffold(
      appBar: AppBar(title: const Text('Make a plan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.s, Space.gutter, Space.xxl),
        children: [
          Text(
            '$coachModelLabel on your PC builds a week of routines from the exercises you can do. '
            'You can edit them after saving.',
            style: AppType.body,
          ),
          const SizedBox(height: Space.xl),
          Text('Days a week', style: AppType.heading),
          const SizedBox(height: Space.s),
          Wrap(
            spacing: Space.s,
            children: [
              for (var d = 2; d <= 6; d++)
                ChoiceChip(
                  label: Text('$d'),
                  selected: _days == d,
                  onSelected: _working ? null : (_) => setState(() => _days = d),
                ),
            ],
          ),
          const SizedBox(height: Space.xl),
          Text('Goal', style: AppType.heading),
          const SizedBox(height: Space.s),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final g in PlanGoal.values)
                ChoiceChip(
                  label: Text(g.label),
                  selected: _goal == g,
                  onSelected: _working ? null : (_) => setState(() => _goal = g),
                ),
            ],
          ),
          const SizedBox(height: Space.xl),
          Text('Equipment you have', style: AppType.heading),
          const SizedBox(height: Space.s),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final e in Equipment.values)
                if (e != Equipment.other)
                  FilterChip(
                    label: Text(e.label),
                    selected: _equipment.contains(e),
                    onSelected: _working
                        ? null
                        : (on) => setState(() => on ? _equipment.add(e) : _equipment.remove(e)),
                  ),
            ],
          ),
          const SizedBox(height: Space.xl),
          FilledButton.icon(
            onPressed: _working || _equipment.isEmpty ? null : _make,
            icon: _working
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Palette.onAccent),
                  )
                : const Icon(Icons.auto_awesome_rounded),
            label: Text(
              _working
                  ? 'Writing your plan…'
                  : plan == null
                  ? 'Make my plan'
                  : 'Make another',
            ),
          ),
          if (_working) ...[
            const SizedBox(height: Space.s),
            Text(
              'This can take a minute on a PC without a graphics card.',
              style: AppType.small,
              textAlign: TextAlign.center,
            ),
          ],
          if (plan != null) ...[
            const SizedBox(height: Space.xxl),
            Text('Your plan', style: AppType.title),
            if (plan.note case final note?) ...[
              const SizedBox(height: Space.xs),
              Text(note, style: AppType.small),
            ],
            const SizedBox(height: Space.m),
            for (final (i, r) in plan.routines.indexed) ...[
              SoftCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Day ${i + 1}', style: AppType.small),
                    Text(r.name, style: AppType.heading),
                    Text(
                      classifyDay([
                        for (final it in r.items) ?gymExerciseById(it.exerciseId),
                      ]).label,
                      style: AppType.small,
                    ),
                    const SizedBox(height: Space.s),
                    for (final it in r.items)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                gymExerciseById(it.exerciseId)!.name,
                                style: AppType.bodyStrong,
                              ),
                            ),
                            Text(it.targetText ?? '', style: AppType.small),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: Space.m),
            ],
            const SizedBox(height: Space.s),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(
                'Save ${plan.routines.length} ${plan.routines.length == 1 ? 'routine' : 'routines'}',
              ),
            ),
          ],
        ],
      ),
    );
  }
}
