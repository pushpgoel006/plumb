import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../app.dart';
import '../../data/units.dart';
import '../../diet/diet_log.dart';
import '../../diet/food_catalog.dart';
import '../../diet/insights.dart';
import '../../diet/targets.dart';
import '../../theme/app_theme.dart';
import '../../theme/theme_mode.dart';
import '../../theme/tokens.dart';
import '../widgets/photo_card.dart';
import '../widgets/soft_card.dart';
import '../widgets/text_prompt.dart';
import 'add_food_screen.dart';
import 'diet_setup_screen.dart';

class _DietData {
  const _DietData(this.entries, this.weighIns, this.proteinFoods, this.usage);
  final List<FoodLogEntry> entries;
  final List<WeighIn> weighIns;

  /// Foods to draw protein ideas from: your own and ones you have logged,
  /// plus the staples.
  final List<FoodItem> proteinFoods;
  final Map<String, int> usage;
}

/// Diet: calories and protein against your targets for a day, the meals that
/// make them up, and your bodyweight trend.
class DietScreen extends StatefulWidget {
  const DietScreen({super.key, required this.onChanged, this.revision = 0});

  /// Called after anything is logged, so other pages refresh.
  final VoidCallback onChanged;
  final int revision;

  @override
  State<DietScreen> createState() => _DietScreenState();
}

class _DietScreenState extends State<DietScreen> {
  DateTime _day = _today();
  late Future<_DietData> _data;
  bool _loaded = false;

  // A diet day runs 4 AM to 4 AM (see dietDayOf).
  static DateTime _today() => dietToday();

  bool get _isToday => _day == _today();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _data = _load();
    }
  }

  @override
  void didUpdateWidget(DietScreen old) {
    super.didUpdateWidget(old);
    if (old.revision != widget.revision) {
      setState(() {
        _data = _load();
      });
    }
  }

  Future<_DietData> _load() async {
    final store = AppScope.storeOf(context);
    final (from, until) = dietDayRange(_day);
    final catalog = await FoodCatalog.load();
    final usage = await store.foodUsage();
    final custom = await store.customFoods();
    return _DietData(
      await store.foodLog(since: from, until: until),
      await store.bodyweights(since: _day.subtract(const Duration(days: 60))),
      [
        ...custom,
        for (final f in catalog.builtIn)
          if (f.common || usage.containsKey(f.id)) f,
      ],
      usage,
    );
  }

  /// "Not now" on the calorie suggestion hides it until the app restarts.
  bool _adjustDismissed = false;

  Future<void> _applyAdjustment(DietProfile p, CalorieAdjustment a) async {
    await saveDietProfile(p.copyWith(calorieOverride: a.newTarget));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Calorie target is now ${a.newTarget} kcal. Change it any time in your goal.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
    widget.onChanged();
  }

  /// Logs a protein idea now, in the meal for this time of day.
  Future<void> _addIdea(ProteinIdea idea) async {
    final store = AppScope.storeOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final now = DateTime.now();
    final entry = FoodLogEntry.of(idea.food, at: now, meal: Meal.at(now), amount: idea.amount);
    final id = await store.addFood(entry);
    _reload();
    widget.onChanged();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Added ${idea.text} to ${entry.meal.label.toLowerCase()}.'),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              await store.deleteFood(id);
              _reload();
              widget.onChanged();
            },
          ),
        ),
      );
  }

  void _reload() => setState(() {
    _data = _load();
  });

  void _shiftDay(int days) {
    final next = DateTime(_day.year, _day.month, _day.day + days);
    if (next.isAfter(_today())) return;
    _day = next;
    _reload();
  }

  Future<void> _setup() async {
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const DietSetupScreen()));
    if (saved == true) {
      _reload();
      widget.onChanged();
    }
  }

  Future<void> _add(Meal meal) async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddFoodScreen(meal: meal, day: _day),
      ),
    );
    if (added == true) {
      _reload();
      widget.onChanged();
    }
  }

  Future<void> _delete(FoodLogEntry e) async {
    final store = AppScope.storeOf(context);
    final messenger = ScaffoldMessenger.of(context);
    await store.deleteFood(e.id!);
    _reload();
    widget.onChanged();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Removed ${e.name}'),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              await store.addFood(e);
              _reload();
              widget.onChanged();
            },
          ),
        ),
      );
  }

  Future<void> _saveMeal(Meal meal, List<FoodLogEntry> items) async {
    final name = await showTextPrompt(
      context,
      title: 'Save as a meal',
      label: 'Name, e.g. Usual breakfast',
      initial: '${DateFormat('EEEE').format(_day)} ${meal.label.toLowerCase()}',
    );
    if (name == null || name.isEmpty || !mounted) return;
    await AppScope.storeOf(context).saveMeal(name, items);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Saved "$name". Find it under Saved meals when adding food.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _weigh(List<WeighIn> weighIns) async {
    final todays = weighIns.where((w) => w.day == _day).firstOrNull;
    final unit = weightUnit.value.label;
    final text = await showTextPrompt(
      context,
      title: _isToday ? 'Today\'s weight' : 'Weight on ${DateFormat('d MMM').format(_day)}',
      label: 'Weight ($unit)',
      helper: 'Same time each day, ideally morning.',
      initial: todays == null ? '' : weightNumber(todays.kg),
      number: true,
    );
    if (text == null || !mounted) return;
    final value = double.tryParse(text.replaceAll(',', '.'));
    final kg = value == null ? null : fromDisplayWeight(value);
    if (kg == null || kg < 30 || kg > 300) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('That doesn\'t look like a weight in $unit. Nothing was saved.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    await AppScope.storeOf(context).setBodyweight(_day, kg);
    // Protein targets follow your weight.
    final p = dietProfile.value;
    if (p != null && _isToday) await saveDietProfile(p.copyWith(weightKg: kg));
    if (!mounted) return;
    _reload();
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DietProfile?>(
      valueListenable: dietProfile,
      builder: (context, profile, _) => FutureBuilder<_DietData>(
        future: _data,
        builder: (context, snap) {
          final data = snap.data;
          final targets = profile == null ? null : DietTargets.of(profile);
          final totals = Totals.of(data?.entries ?? const []);
          return ListView(
            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, navClearance),
            children: [
              Row(
                children: [
                  Expanded(child: Text('Diet', style: AppType.display)),
                  const ThemeToggleButton(),
                  const SizedBox(width: Space.s),
                  IconButton(
                    onPressed: _setup,
                    tooltip: 'Goal and targets',
                    icon: const Icon(Icons.tune_rounded),
                    style: IconButton.styleFrom(backgroundColor: Palette.surface),
                  ),
                ],
              ),
              Row(
                children: [
                  IconButton(
                    onPressed: () => _shiftDay(-1),
                    icon: const Icon(Icons.chevron_left_rounded),
                    tooltip: 'Day before',
                  ),
                  Expanded(
                    child: Text(
                      _isToday
                          ? 'Today, ${DateFormat('d MMMM').format(_day)}'
                          : DateFormat('EEEE d MMMM').format(_day),
                      textAlign: TextAlign.center,
                      style: AppType.bodyStrong,
                    ),
                  ),
                  IconButton(
                    onPressed: _isToday ? null : () => _shiftDay(1),
                    icon: const Icon(Icons.chevron_right_rounded),
                    tooltip: 'Day after',
                  ),
                ],
              ),
              const SizedBox(height: Space.s),
              if (profile == null)
                _SetupCard(onTap: _setup)
              else
                _TargetsCard(
                  totals: totals,
                  targets: targets!,
                  goal: profile.goal,
                  ideas: _isToday && data != null
                      ? proteinIdeas(
                          targets.protein - totals.protein,
                          data.proteinFoods,
                          usage: data.usage,
                        )
                      : const [],
                  onIdea: _addIdea,
                ),
              if (profile != null && _isToday && data != null && !_adjustDismissed)
                if (suggestCalorieAdjustment(profile, data.weighIns, _day) case final adj?) ...[
                  const SizedBox(height: Space.m),
                  _AdjustCard(
                    adjustment: adj,
                    onApply: () => _applyAdjustment(profile, adj),
                    onDismiss: () => setState(() => _adjustDismissed = true),
                  ),
                ],
              for (final meal in Meal.values) ...[
                const SizedBox(height: Space.m),
                _MealCard(
                  meal: meal,
                  entries: [
                    for (final e in data?.entries ?? const <FoodLogEntry>[])
                      if (e.meal == meal) e,
                  ],
                  onAdd: () => _add(meal),
                  onDelete: _delete,
                  onSave: (items) => _saveMeal(meal, items),
                ),
              ],
              const SizedBox(height: Space.m),
              _WeightCard(
                weighIns: data?.weighIns ?? const [],
                day: _day,
                onWeigh: () => _weigh(data?.weighIns ?? const []),
              ),
              const SizedBox(height: Space.m),
              PhotoCard(day: _day),
              const SizedBox(height: Space.m),
              Text(
                'Food data: Indian Nutrient Databank (2024) and USDA FoodData Central.',
                style: AppType.small.copyWith(fontSize: 11),
                textAlign: TextAlign.center,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SetupCard extends StatelessWidget {
  const _SetupCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      color: Palette.slate,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Set your goal', style: AppType.title.copyWith(color: Palette.chalk)),
          const SizedBox(height: Space.xs),
          Text(
            'Lose fat, maintain or build muscle. Plumb works out your daily calories and '
            'protein from your goal, body and training.',
            style: AppType.body.copyWith(color: Palette.rule),
          ),
          const SizedBox(height: Space.l),
          FilledButton(onPressed: onTap, child: const Text('Set my goal')),
        ],
      ),
    );
  }
}

/// Two rings: calories and protein against the day's targets.
class _TargetsCard extends StatelessWidget {
  const _TargetsCard({
    required this.totals,
    required this.targets,
    required this.goal,
    this.ideas = const [],
    required this.onIdea,
  });
  final Totals totals;
  final DietTargets targets;
  final DietGoal goal;

  /// Ways to close the protein gap; tap one to log it.
  final List<ProteinIdea> ideas;
  final ValueChanged<ProteinIdea> onIdea;

  @override
  Widget build(BuildContext context) {
    final kcalLeft = targets.calories - totals.kcal.round();
    final proteinLeft = targets.protein - totals.protein.round();
    // Over on calories comes first; then protein running behind the
    // calories left; then plain progress.
    final line = switch ((kcalLeft, proteinLeft)) {
      (< 0, > 0) => '${-kcalLeft} kcal over your target, $proteinLeft g protein to go.',
      (< 0, _) => '${-kcalLeft} kcal over your target. Protein target hit.',
      (_, > 0) when kcalLeft < proteinLeft * 4 =>
        'Protein is behind: aim for high-protein foods like eggs, paneer, chicken or whey.',
      (_, <= 0) => 'Protein target hit. ${kcalLeft > 0 ? '$kcalLeft kcal left.' : ''}',
      _ => '$kcalLeft kcal and $proteinLeft g protein left today.',
    };
    return SoftCard(
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _Ring(
                  label: 'Calories',
                  value: totals.kcal,
                  target: targets.calories.toDouble(),
                  unit: 'kcal',
                  color: Palette.accent,
                  // Going over matters when losing fat; less so otherwise.
                  overIsBad: goal == DietGoal.lose,
                ),
              ),
              Expanded(
                child: _Ring(
                  label: 'Protein',
                  value: totals.protein,
                  target: targets.protein.toDouble(),
                  unit: 'g',
                  color: const Color(0xFF3FA66B),
                  overIsBad: false,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.m),
          Text(
            line,
            style: AppType.small.copyWith(color: Palette.slate),
            textAlign: TextAlign.center,
          ),
          if (ideas.isNotEmpty) ...[
            const SizedBox(height: Space.m),
            Text('Close the protein gap, tap to add:', style: AppType.small),
            const SizedBox(height: Space.s),
            Wrap(
              spacing: Space.s,
              runSpacing: Space.s,
              alignment: WrapAlignment.center,
              children: [
                for (final i in ideas)
                  ActionChip(
                    onPressed: () => onIdea(i),
                    avatar: Icon(Icons.add_rounded, size: 16, color: Palette.accent),
                    label: Text('${i.text} · ${i.protein.round()} g'),
                    labelStyle: AppType.small.copyWith(
                      color: Palette.slate,
                      fontWeight: FontWeight.w600,
                    ),
                    backgroundColor: Palette.chalk,
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// "Your weight has held steady… try 2,820 kcal (+300)", with Apply.
class _AdjustCard extends StatelessWidget {
  const _AdjustCard({required this.adjustment, required this.onApply, required this.onDismiss});
  final CalorieAdjustment adjustment;
  final VoidCallback onApply;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.trending_up_rounded, size: 18, color: Palette.accent2),
              const SizedBox(width: Space.s),
              Text('Calorie check', style: AppType.heading),
            ],
          ),
          const SizedBox(height: Space.xs),
          Text(adjustment.message, style: AppType.body),
          const SizedBox(height: Space.m),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: onApply,
                  child: Text('Use ${adjustment.newTarget} kcal'),
                ),
              ),
              const SizedBox(width: Space.s),
              TextButton(onPressed: onDismiss, child: const Text('Not now')),
            ],
          ),
        ],
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({
    required this.label,
    required this.value,
    required this.target,
    required this.unit,
    required this.color,
    required this.overIsBad,
  });

  final String label;
  final double value;
  final double target;
  final String unit;
  final Color color;
  final bool overIsBad;

  @override
  Widget build(BuildContext context) {
    final over = value > target;
    final c = over && overIsBad ? Palette.fault : color;
    return Semantics(
      label: '$label: ${value.round()} of ${target.round()} $unit',
      excludeSemantics: true,
      child: Column(
        children: [
          SizedBox.square(
            dimension: 132,
            child: CustomPaint(
              painter: _RingPainter(target == 0 ? 0 : value / target, c),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${value.round()}', style: AppType.title),
                    Text('of ${target.round()} $unit', style: AppType.small.copyWith(fontSize: 12)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: Space.s),
          Text(label, style: AppType.bodyStrong),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.fraction, this.color);
  final double fraction;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final rect = Offset.zero & size;
    final arc = rect.deflate(stroke / 2);
    canvas.drawArc(
      arc,
      0,
      2 * math.pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = Palette.inset,
    );
    if (fraction <= 0) return;
    canvas.drawArc(
      arc,
      -math.pi / 2,
      2 * math.pi * fraction.clamp(0.0, 1.0),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fraction != fraction || old.color != color;
}

class _MealCard extends StatelessWidget {
  const _MealCard({
    required this.meal,
    required this.entries,
    required this.onAdd,
    required this.onDelete,
    required this.onSave,
  });

  final Meal meal;
  final List<FoodLogEntry> entries;
  final VoidCallback onAdd;
  final ValueChanged<FoodLogEntry> onDelete;
  final ValueChanged<List<FoodLogEntry>> onSave;

  @override
  Widget build(BuildContext context) {
    final t = Totals.of(entries);
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.s, Space.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(meal.label, style: AppType.heading),
                    Text(
                      entries.isEmpty
                          ? 'Nothing yet'
                          : '${t.kcal.round()} kcal · ${t.protein.round()} g protein',
                      style: AppType.small.copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (entries.length > 1)
                IconButton(
                  onPressed: () => onSave(entries),
                  tooltip: 'Save as a meal',
                  icon: const Icon(Icons.bookmark_add_outlined, size: 20),
                  color: Palette.graphite,
                ),
              IconButton.filled(
                onPressed: onAdd,
                tooltip: 'Add to ${meal.label.toLowerCase()}',
                icon: const Icon(Icons.add_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: Palette.accent,
                  foregroundColor: Palette.onAccent,
                ),
              ),
            ],
          ),
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.name,
                          style: AppType.body,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${e.amountText} · ${e.kcal.round()} kcal · '
                          '${e.protein >= 10 ? e.protein.round() : e.protein.toStringAsFixed(1)} g',
                          style: AppType.small.copyWith(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => onDelete(e),
                    tooltip: 'Remove',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    color: Palette.graphite,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Bodyweight: the day's reading, the 7-day average and its trend.
class _WeightCard extends StatelessWidget {
  const _WeightCard({required this.weighIns, required this.day, required this.onWeigh});
  final List<WeighIn> weighIns;
  final DateTime day;
  final VoidCallback onWeigh;

  @override
  Widget build(BuildContext context) {
    final todays = weighIns.where((w) => w.day == day).firstOrNull;
    final avg = averageWeight(weighIns, day);
    final avgBefore = averageWeight(weighIns, day.subtract(const Duration(days: 14)));
    final recent = [
      for (final w in weighIns)
        if (!w.day.isBefore(day.subtract(const Duration(days: 30))) && !w.day.isAfter(day)) w,
    ];
    final change = avg != null && avgBefore != null ? avg - avgBefore : null;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Bodyweight', style: AppType.heading)),
              TextButton.icon(
                onPressed: onWeigh,
                icon: Icon(todays == null ? Icons.add_rounded : Icons.edit_outlined, size: 18),
                label: Text(todays == null ? 'Add weight' : formatWeight(todays.kg)),
              ),
            ],
          ),
          if (avg == null)
            Text(
              'Weigh yourself each morning. Daily weight jumps around with water and food, so '
              'Plumb shows the 7-day average.',
              style: AppType.small,
            )
          else ...[
            Text(
              '7-day average ${formatWeight(avg)}'
              '${change == null ? '' : ', ${formatWeightChange(change)} in 2 weeks'}.',
              style: AppType.body,
            ),
            if (recent.length >= 2) ...[
              const SizedBox(height: Space.m),
              SizedBox(
                height: 60,
                width: double.infinity,
                child: CustomPaint(painter: _WeightPainter([for (final w in recent) w.kg])),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _WeightPainter extends CustomPainter {
  _WeightPainter(this.values);
  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    var lo = values.reduce(math.min), hi = values.reduce(math.max);
    if (hi - lo < 1) {
      lo -= 0.5;
      hi += 0.5;
    }
    double x(int i) => 4 + (size.width - 8) * i / (values.length - 1);
    double y(double v) => 4 + (size.height - 8) * (1 - (v - lo) / (hi - lo));
    final path = Path()..moveTo(x(0), y(values.first));
    for (var i = 1; i < values.length; i++) {
      path.lineTo(x(i), y(values[i]));
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..color = Palette.slate,
    );
    for (var i = 0; i < values.length; i++) {
      canvas.drawCircle(Offset(x(i), y(values[i])), 3, Paint()..color = Palette.accent);
    }
  }

  @override
  bool shouldRepaint(_WeightPainter old) => old.values != values;
}
