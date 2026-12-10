import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app.dart';
import '../../data/routines.dart';
import '../../data/workout_store.dart';
import '../../gym/muscles.dart';
import '../../gym/recovery.dart';
import '../../gym/splits.dart';
import '../../gym/suggestion.dart';
import '../../theme/app_theme.dart';
import '../../theme/theme_mode.dart';
import '../../theme/tokens.dart';
import '../widgets/settings_button.dart';
import '../widgets/anatomy_model.dart';
import '../widgets/front_back_switch.dart';
import '../widgets/muscle_sheet.dart';
import '../widgets/soft_card.dart';
import '../widgets/daily_tip.dart';
import '../widgets/weekly_report_card.dart';
import '../../diet/diet_log.dart';
import '../../diet/targets.dart';
import '../../gym/activity.dart' show dayOf;
import '../../gym/consistency.dart';
import 'routine_run_screen.dart';

class _TodayData {
  const _TodayData({
    required this.events,
    required this.recovery,
    required this.suggestion,
    required this.eaten,
  });

  final List<TrainingEvent> events;
  final RecoveryMap recovery;
  final TrainSuggestion suggestion;

  /// Calories and protein logged today.
  final Totals eaten;
}

/// Home. How recovered each muscle is, what to train today, what you have
/// eaten against your targets, and the weekly report.
class TodayScreen extends StatefulWidget {
  const TodayScreen({
    super.key,
    required this.onSetSaved,
    required this.onOpenDiet,
    this.revision = 0,
  });

  final VoidCallback onSetSaved;

  /// Switches to the Diet tab.
  final VoidCallback onOpenDiet;

  /// Bumped when something is logged; the page reloads its numbers without
  /// being rebuilt, so the 3D model stays loaded.
  final int revision;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> with AutomaticKeepAliveClientMixin {
  late Future<_TodayData> _data;
  bool _back = false;
  bool _loaded = false;
  final _scroll = ScrollController();

  // Stay alive when swiped away, so the 3D model isn't reloaded each time.
  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _reload();
    }
  }

  @override
  void didUpdateWidget(TodayScreen old) {
    super.didUpdateWidget(old);
    if (old.revision != widget.revision) setState(_reload);
  }

  @override
  void initState() {
    super.initState();
    trainingSplit.addListener(_splitChanged);
  }

  void _splitChanged() {
    if (mounted) setState(_reload);
  }

  @override
  void dispose() {
    trainingSplit.removeListener(_splitChanged);
    _scroll.dispose();
    super.dispose();
  }

  void _reload() {
    final first = !_scroll.hasClients;
    _data = _load(AppScope.storeOf(context)).then((d) {
      // The 3D view can pull the page down as it takes focus; start at the top.
      if (first) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) _scroll.jumpTo(0);
        });
      }
      return d;
    });
  }

  Future<_TodayData> _load(WorkoutStore store) async {
    final now = DateTime.now();
    final events = trainingEvents(
      cameraSets: await store.sets(since: now.subtract(const Duration(days: 120)), limit: 5000),
      logEntries: await store.logEntries(since: now.subtract(const Duration(days: 120))),
    );
    final recovery = RecoveryMap.compute(events, now);
    return _TodayData(
      events: events,
      recovery: recovery,
      suggestion: suggestTraining(
        recovery: recovery,
        events: events,
        routines: await store.routines(),
        split: trainingSplit.value,
      ),
      eaten: Totals.of(await () {
        final (from, until) = dietDayRange(dietToday());
        return store.foodLog(since: from, until: until);
      }()),
    );
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    widget.onSetSaved();
  }

  /// Starts the suggestion as a workout. A matching routine runs as saved;
  /// otherwise each exercise is filled in from the last time you did it.
  Future<void> _start(TrainSuggestion s) async {
    if (s.routine != null) return _push(RoutineRunScreen(routine: s.toRoutine()));
    final store = AppScope.storeOf(context);
    final items = <RoutineItem>[];
    for (final e in s.exercises) {
      final last = await store.lastLogEntry(e.id);
      final fromLast = last == null ? null : routineItemsFromEntries([last]).firstOrNull;
      items.add(
        RoutineItem(
          exerciseId: e.id,
          targetSets: fromLast?.targetSets ?? 3,
          targetReps: fromLast?.targetReps,
          targetWeightKg: fromLast?.targetWeightKg,
        ),
      );
    }
    if (!mounted) return;
    await _push(
      RoutineRunScreen(
        routine: Routine(name: s.title, items: items),
      ),
    );
  }

  void _tapMuscle(_TodayData data, MuscleGroup m) =>
      showMuscleSheet(context, muscle: m, recovery: data.recovery, events: data.events);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<_TodayData>(
      future: _data,
      builder: (context, snap) {
        final data = snap.data;
        return ListView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, navClearance),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(DateFormat('EEEE d MMMM').format(DateTime.now()), style: AppType.small),
                      Text('Today', style: AppType.display),
                    ],
                  ),
                ),
                const ThemeToggleButton(),
                const SizedBox(width: Space.s),
                SettingsButton(onClosed: widget.onSetSaved),
              ],
            ),
            const SizedBox(height: Space.l),
            if (data == null)
              const SizedBox(height: 460)
            else ...[
              _RecoveryCard(
                recovery: data.recovery,
                back: _back,
                onFace: ({required bool back}) => setState(() => _back = back),
                onMuscle: (m) => _tapMuscle(data, m),
              ),
              const SizedBox(height: Space.l),
              DailyTip(
                suggestion: data.suggestion,
                recovery: data.recovery,
                daysThisWeek: Consistency.of(
                  {for (final e in data.events) dayOf(e.at)},
                  weeklyGoal.value,
                  DateTime.now(),
                ).daysThisWeek,
              ),
              _SuggestionCard(suggestion: data.suggestion, onStart: () => _start(data.suggestion)),
              const SizedBox(height: Space.l),
              _DietLine(eaten: data.eaten, onTap: widget.onOpenDiet),
              const SizedBox(height: Space.l),
              _GoalCard(trainingDays: {for (final e in data.events) dayOf(e.at)}),
              const SizedBox(height: Space.l),
              WeeklyReportCard(key: ValueKey(widget.revision), onOpen: _push),
            ],
          ],
        );
      },
    );
  }
}

/// The body coloured by recovery: green fresh, amber recovering, red sore.
class _RecoveryCard extends StatelessWidget {
  const _RecoveryCard({
    required this.recovery,
    required this.back,
    required this.onFace,
    required this.onMuscle,
  });

  final RecoveryMap recovery;
  final bool back;
  final void Function({required bool back}) onFace;
  final ValueChanged<MuscleGroup> onMuscle;

  @override
  Widget build(BuildContext context) {
    final sore = recovery.withStatus(RecoveryStatus.sore);
    final recovering = recovery.withStatus(RecoveryStatus.recovering);
    final notFresh = [...sore, ...recovering];
    return SoftCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.card)),
            child: Semantics(
              label: notFresh.isEmpty
                  ? 'Recovery map. Every muscle is fresh.'
                  : 'Recovery map. Sore: ${sore.map((m) => m.label).join(', ')}. '
                        'Recovering: ${recovering.map((m) => m.label).join(', ')}.',
              child: Container(
                height: 440,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF3B4140), Color(0xFF161918)],
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AnatomyModel(
                        colors: {
                          for (final r in recovery.muscles.values)
                            r.muscle: RecoveryColors.model(r.status),
                        },
                        back: back,
                        onMuscleTap: onMuscle,
                      ),
                    ),
                    Positioned(
                      top: Space.m,
                      left: Space.m,
                      child: FrontBackSwitch(back: back, onChanged: onFace),
                    ),
                    Positioned(
                      top: Space.m + 6,
                      right: Space.l,
                      child: Text(
                        'Recovery',
                        style: AppType.small.copyWith(color: const Color(0xFFD2D8D5)),
                      ),
                    ),
                    Positioned(
                      bottom: Space.m,
                      left: Space.l,
                      child: Text(
                        'Tap a muscle. Drag to turn.',
                        style: AppType.small.copyWith(color: const Color(0xFFA9B0AD), fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.l + 2, Space.l, Space.l + 2, Space.l + 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    for (final s in RecoveryStatus.values) ...[
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: RecoveryColors.of(s),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(s.label, style: AppType.small.copyWith(fontSize: 12)),
                      const SizedBox(width: Space.l),
                    ],
                  ],
                ),
                const SizedBox(height: Space.m),
                if (notFresh.isEmpty)
                  Text('Every muscle is fresh.', style: AppType.bodyStrong)
                else
                  Wrap(
                    spacing: Space.s,
                    runSpacing: Space.s,
                    children: [
                      for (final m in notFresh)
                        ActionChip(
                          onPressed: () => onMuscle(m),
                          avatar: CircleAvatar(
                            backgroundColor: RecoveryColors.of(recovery.status(m)),
                            radius: 5,
                          ),
                          label: Text(m.label),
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
            ),
          ),
        ],
      ),
    );
  }
}

/// "What should I train today?" with the answer and a button to start it.
class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({required this.suggestion, required this.onStart});
  final TrainSuggestion suggestion;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final s = suggestion;
    final routine = s.routine;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.lightbulb_outline_rounded, size: 18, color: Palette.accent),
              const SizedBox(width: Space.s),
              Text('What should I train today?', style: AppType.small),
            ],
          ),
          const SizedBox(height: Space.xs),
          Text(s.title, style: AppType.title),
          const SizedBox(height: Space.s),
          Text(s.reason, style: AppType.body),
          if (!s.isRest) ...[
            const SizedBox(height: Space.l),
            if (routine != null)
              Text('Your routine "${routine.name}" fits.', style: AppType.bodyStrong)
            else
              for (final e in s.exercises)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.xs),
                  child: Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: Palette.accent, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: Space.m),
                      Expanded(child: Text(e.name, style: AppType.bodyStrong)),
                    ],
                  ),
                ),
            const SizedBox(height: Space.l),
            FilledButton.icon(
              onPressed: onStart,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(routine == null ? 'Start this workout' : 'Start ${routine.name}'),
            ),
          ],
        ],
      ),
    );
  }
}

/// One line about food today: calories and protein against your targets, or
/// a prompt to set them. Tapping opens the Diet tab.
class _DietLine extends StatelessWidget {
  const _DietLine({required this.eaten, required this.onTap});
  final Totals eaten;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DietProfile?>(
      valueListenable: dietProfile,
      builder: (context, profile, _) {
        final t = profile == null ? null : DietTargets.of(profile);
        final proteinShare = t == null || t.protein == 0 ? 0.0 : eaten.protein / t.protein;
        return SoftCard(
          onTap: onTap,
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(color: Color(0xFF3FA66B), shape: BoxShape.circle),
                child: Icon(Icons.restaurant_rounded, color: Palette.onAccent, size: 22),
              ),
              const SizedBox(width: Space.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Diet today', style: AppType.small),
                    Text(
                      t == null
                          ? 'Set a calorie and protein goal'
                          : 'Protein ${eaten.protein.round()} of ${t.protein} g · '
                                '${eaten.kcal.round()} of ${t.calories} kcal',
                      style: AppType.bodyStrong,
                    ),
                    if (t != null) ...[
                      const SizedBox(height: Space.xs),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: proteinShare.clamp(0.0, 1.0),
                          minHeight: 6,
                          color: const Color(0xFF3FA66B),
                          backgroundColor: Palette.inset,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: Palette.graphite),
            ],
          ),
        );
      },
    );
  }
}

/// This week against your training-days goal, with a dot per day and the
/// streak of weeks in a row that met it.
class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.trainingDays});
  final Set<DateTime> trainingDays;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: weeklyGoal,
      builder: (context, goal, _) {
        final now = DateTime.now();
        final c = Consistency.of(trainingDays, goal, now);
        final monday = startOfWeek(now);
        final today = dayOf(now);
        return SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('This week', style: AppType.small),
                        Text(
                          c.metThisWeek
                              ? 'Goal met: ${c.daysThisWeek} of $goal days'
                              : '${c.daysThisWeek} of $goal training days',
                          style: AppType.heading,
                        ),
                      ],
                    ),
                  ),
                  if (c.streak > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: 6),
                      decoration: BoxDecoration(
                        color: Palette.accent2.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(Radii.control),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.local_fire_department_rounded,
                            size: 18,
                            color: Palette.accent2,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${c.streak} ${c.streak == 1 ? 'week' : 'weeks'}',
                            style: AppType.small.copyWith(
                              color: Palette.slate,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Space.m),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (var i = 0; i < 7; i++)
                    () {
                      final d = DateTime(monday.year, monday.month, monday.day + i);
                      final trained = trainingDays.contains(d);
                      final isToday = d == today;
                      return Column(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              // Gold once the week's goal is met, like the logo's top plate.
                              color: trained
                                  ? (c.metThisWeek ? Palette.accent2 : Palette.accent)
                                  : Palette.inset,
                              border: isToday ? Border.all(color: Palette.slate, width: 2) : null,
                            ),
                            child: trained
                                ? Icon(Icons.check_rounded, size: 18, color: Palette.onAccent)
                                : null,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            DateFormat('E').format(d).substring(0, 1),
                            style: AppType.small.copyWith(fontSize: 11),
                          ),
                        ],
                      );
                    }(),
                ],
              ),
              if (c.streak == 0 && !c.metThisWeek) ...[
                const SizedBox(height: Space.s),
                Text(
                  'Hit $goal days this week to start a streak. Change the goal in Settings.',
                  style: AppType.small,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
