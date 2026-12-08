import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app.dart';
import '../../data/units.dart';
import '../../diet/targets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/soft_card.dart';

/// Asks the goal and a few body numbers, shows the daily calorie and protein
/// targets they give, and lets you type your own instead. Pops true on save.
class DietSetupScreen extends StatefulWidget {
  const DietSetupScreen({super.key});

  @override
  State<DietSetupScreen> createState() => _DietSetupScreenState();
}

class _DietSetupScreenState extends State<DietSetupScreen> {
  late final DietProfile? _old = dietProfile.value;
  late DietGoal _goal = _old?.goal ?? DietGoal.maintain;
  late Sex _sex = _old?.sex ?? Sex.male;
  late Activity _activity = _old?.activity ?? Activity.moderate;
  late final _age = TextEditingController(text: _old == null ? '' : '${_old.age}');
  late final _height = TextEditingController(
    text: _old == null ? '' : _old.heightCm.round().toString(),
  );
  late final _weight = TextEditingController(text: _old == null ? '' : weightNumber(_old.weightKg));
  late bool _own = _old?.calorieOverride != null || _old?.proteinOverride != null;
  late final _calories = TextEditingController(text: _old?.calorieOverride?.toString() ?? '');
  late final _protein = TextEditingController(text: _old?.proteinOverride?.toString() ?? '');
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_age, _height, _weight, _calories, _protein]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _num(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));

  /// The profile as typed, or null while something is missing.
  DietProfile? get _profile {
    final age = _num(_age), height = _num(_height), weight = _num(_weight);
    if (age == null || height == null || weight == null) return null;
    if (age < 13 || age > 100 || height < 120 || height > 230) return null;
    final kg = fromDisplayWeight(weight);
    if (kg < 30 || kg > 300) return null;
    return DietProfile(
      goal: _goal,
      sex: _sex,
      age: age.round(),
      heightCm: height,
      weightKg: kg,
      activity: _activity,
      calorieOverride: _own ? _num(_calories)?.round() : null,
      proteinOverride: _own ? _num(_protein)?.round() : null,
    );
  }

  Future<void> _save() async {
    final p = _profile;
    if (p == null || _saving) return;
    setState(() => _saving = true);
    final store = AppScope.storeOf(context);
    final navigator = Navigator.of(context);
    await saveDietProfile(p);
    // The weight typed here is also today's weigh-in.
    final today = DateTime.now();
    final weighIns = await store.bodyweights(since: DateTime(today.year, today.month, today.day));
    if (weighIns.isEmpty) await store.setBodyweight(today, p.weightKg);
    navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final p = _profile;
    final targets = p == null ? null : DietTargets.of(p);
    final unit = weightUnit.value.label;
    return Scaffold(
      appBar: AppBar(title: Text(_old == null ? 'Set your goal' : 'Your goal and targets')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.s, Space.gutter, Space.xxl),
        children: [
          Text(
            'Plumb tracks two numbers: calories and protein. Your targets come from your goal, '
            'body and how active you are.',
            style: AppType.body,
          ),
          const SizedBox(height: Space.xl),
          Text('Goal', style: AppType.heading),
          const SizedBox(height: Space.s),
          for (final g in DietGoal.values) ...[
            _ChoiceCard(
              title: g.label,
              subtitle: g.description,
              selected: _goal == g,
              onTap: () => setState(() => _goal = g),
            ),
            const SizedBox(height: Space.s),
          ],
          const SizedBox(height: Space.l),
          Text('About you', style: AppType.heading),
          const SizedBox(height: Space.s),
          SegmentedButton<Sex>(
            segments: const [
              ButtonSegment(value: Sex.male, label: Text('Male')),
              ButtonSegment(value: Sex.female, label: Text('Female')),
            ],
            selected: {_sex},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _sex = s.single),
          ),
          const SizedBox(height: Space.m),
          Row(
            children: [
              Expanded(
                child: _Field(controller: _age, label: 'Age', onChanged: _refresh),
              ),
              const SizedBox(width: Space.m),
              Expanded(
                child: _Field(controller: _height, label: 'Height (cm)', onChanged: _refresh),
              ),
              const SizedBox(width: Space.m),
              Expanded(
                child: _Field(
                  controller: _weight,
                  label: 'Weight ($unit)',
                  decimal: true,
                  onChanged: _refresh,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.xl),
          Text('How active you are', style: AppType.heading),
          const SizedBox(height: Space.s),
          for (final a in Activity.values) ...[
            _ChoiceCard(
              title: a.label,
              selected: _activity == a,
              onTap: () => setState(() => _activity = a),
            ),
            const SizedBox(height: Space.s),
          ],
          const SizedBox(height: Space.l),
          SoftCard(
            color: Palette.slate,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your daily targets', style: AppType.small.copyWith(color: Palette.rule)),
                const SizedBox(height: Space.xs),
                if (targets == null)
                  Text(
                    'Fill in your age, height and weight to see them.',
                    style: AppType.body.copyWith(color: Palette.chalk),
                  )
                else ...[
                  Text(
                    '${targets.calories} kcal  ·  ${targets.protein} g protein',
                    style: AppType.title.copyWith(color: Palette.chalk),
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    'You burn about ${targets.maintenance} kcal a day. '
                    '${switch (_goal) {
                      DietGoal.lose => 'Eating 20% less loses about 0.5 kg a week.',
                      DietGoal.maintain => 'Eating about that keeps your weight steady.',
                      DietGoal.gain => 'Eating 10% more builds muscle with little fat.',
                    }}',
                    style: AppType.small.copyWith(color: Palette.rule),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: Space.m),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _own,
            onChanged: (v) => setState(() => _own = v),
            title: Text('Set my own numbers', style: AppType.bodyStrong),
            subtitle: Text('For example from a coach or dietitian.', style: AppType.small),
          ),
          if (_own)
            Row(
              children: [
                Expanded(
                  child: _Field(
                    controller: _calories,
                    label: 'Calories (kcal)',
                    onChanged: _refresh,
                  ),
                ),
                const SizedBox(width: Space.m),
                Expanded(
                  child: _Field(controller: _protein, label: 'Protein (g)', onChanged: _refresh),
                ),
              ],
            ),
          const SizedBox(height: Space.xl),
          FilledButton(onPressed: p == null || _saving ? null : _save, child: const Text('Save')),
        ],
      ),
    );
  }

  void _refresh() => setState(() {});
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? Palette.slate : Palette.surface,
        borderRadius: BorderRadius.circular(Radii.inner),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.inner),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.l, Space.m),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppType.bodyStrong.copyWith(
                          color: selected ? Palette.chalk : Palette.slate,
                        ),
                      ),
                      if (subtitle case final s?)
                        Text(
                          s,
                          style: AppType.small.copyWith(
                            color: selected ? Palette.rule : Palette.graphite,
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(
                  selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  color: selected ? Palette.accent : Palette.rule,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.onChanged,
    this.decimal = false,
  });

  final TextEditingController controller;
  final String label;
  final VoidCallback onChanged;
  final bool decimal;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: (_) => onChanged(),
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: [
        FilteringTextInputFormatter.allow(decimal ? RegExp(r'[0-9.,]') : RegExp(r'[0-9]')),
        LengthLimitingTextInputFormatter(5),
      ],
      style: AppType.bodyStrong,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Palette.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.inner),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}
