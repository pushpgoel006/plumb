import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app.dart';
import '../../data/workout_store.dart';
import '../../gym/activity.dart';
import '../../gym/day_classifier.dart';
import '../../gym/gym_catalog.dart';
import '../../gym/recovery.dart';
import '../../gym/splits.dart';
import '../../gym/suggestion.dart';
import '../../theme/app_theme.dart';
import '../../theme/theme_mode.dart';
import '../../theme/tokens.dart';
import '../../gym/strength.dart';
import '../widgets/exercise_icon.dart';
import '../widgets/category_icon.dart';
import '../widgets/settings_button.dart';
import '../widgets/log_sheet.dart';
import '../widgets/pr_celebration.dart';
import 'exercise_detail_screen.dart';
import '../widgets/soft_card.dart';
import '../../data/routines.dart';
import 'routine_editor_screen.dart';
import 'plan_generator_screen.dart';
import 'routine_run_screen.dart';
import '../../engine/exercises.dart';
import 'guide_screen.dart';
import 'setup_screen.dart';

/// Gym log: pick any exercise, log weight and reps (or just the exercise).
/// Today's entries sit at the top with the day's muscle focus.
class LogScreen extends StatefulWidget {
  const LogScreen({super.key, required this.onLogged});

  /// Called after anything is logged or deleted, so other pages refresh.
  final VoidCallback onLogged;

  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  final _search = TextEditingController();
  List<LogEntry> _today = const [];

  /// The day shown and logged to: today, or a past day being edited.
  DateTime _day = dayOf(DateTime.now());

  bool get _isToday => _day == dayOf(DateTime.now());

  void _shiftDay(int days) {
    final next = DateTime(_day.year, _day.month, _day.day + days);
    if (next.isAfter(dayOf(DateTime.now()))) return;
    setState(() => _day = next);
    _loadToday();
  }

  List<Routine> _routines = const [];

  /// How often each exercise was logged lately, for the "Yours" lists.
  Map<String, int> _usage = const {};

  /// Groups opened, and groups showing every exercise rather than the top few.
  final Set<GymCategory> _open = {};
  final Set<GymCategory> _showAll = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadToday();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadToday() async {
    final store = AppScope.storeOf(context);
    final entries = await store.logEntries(
      since: _day,
      until: DateTime(_day.year, _day.month, _day.day + 1),
    );
    final routines = await store.routines();
    final recent = await store.logEntries(
      since: DateTime.now().subtract(const Duration(days: 180)),
    );
    final usage = <String, int>{};
    for (final e in recent) {
      usage[e.exerciseId] = (usage[e.exerciseId] ?? 0) + 1;
    }
    // The routine "What should I train today?" would start, for the Next chip.
    final now = DateTime.now();
    final events = trainingEvents(
      cameraSets: await store.sets(since: now.subtract(const Duration(days: 120)), limit: 5000),
      logEntries: recent,
    );
    final next = routines.isEmpty
        ? null
        : suggestTraining(
            recovery: RecoveryMap.compute(events, now),
            events: events,
            routines: routines,
            split: trainingSplit.value,
          ).routine;
    if (mounted) {
      setState(() {
        _today = entries;
        _routines = routines;
        _usage = usage;
        _nextRoutine = next;
      });
    }
  }

  Future<void> _openEditor(Routine? routine) async {
    final changed = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => RoutineEditorScreen(routine: routine)));
    if (changed == true) await _loadToday();
  }

  Future<void> _makePlan() async {
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const PlanGeneratorScreen()));
    if (saved == true) await _loadToday();
  }

  Future<void> _startRoutine(Routine routine) async {
    final logged = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => RoutineRunScreen(routine: routine)));
    if (logged == true) {
      await _loadToday();
      widget.onLogged();
    }
  }

  Future<void> _log(GymExercise ex) async {
    final store = AppScope.storeOf(context);
    final messenger = ScaffoldMessenger.of(context);
    // A past day is logged at midday, so it lands on that day.
    final entryId = await showLogSheet(
      context,
      store,
      ex,
      at: _isToday ? null : DateTime(_day.year, _day.month, _day.day, 12),
    );
    if (entryId == null || !mounted) return;
    await _loadToday();
    widget.onLogged();

    // Personal records: celebrate, and offer the progress page.
    final records = recordsFromNewEntry(await store.logEntries(exerciseId: ex.id), entryId);
    if (records.isNotEmpty && mounted) {
      final open = await showPrCelebration(context, ex, records);
      if (open && mounted) {
        await Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => ExerciseDetailScreen(exercise: ex)));
      }
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            _isToday
                ? 'Logged ${ex.name.toLowerCase()}. Pick your next exercise.'
                : 'Added ${ex.name.toLowerCase()} to ${DateFormat('EEEE d MMMM').format(_day)}.',
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  /// Counts a set with the camera. The first time with an exercise shows the
  /// 3D guide; after that it goes straight to the phone setup. The set lands
  /// in today's log.
  Future<void> _camera(GymExercise ex) async {
    final spec = exercises.where((s) => s.id == ex.id).firstOrNull;
    if (spec == null) return;
    final store = AppScope.storeOf(context);
    final firstTime = (await store.sets(exerciseId: ex.id, limit: 1)).isEmpty;
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => firstTime ? GuideScreen(spec: spec) : SetupScreen(spec: spec),
      ),
    );
    await _loadToday();
    widget.onLogged();
  }

  /// Fixes a logged entry's sets.
  Future<void> _edit(LogEntry entry) async {
    final ex = gymExerciseById(entry.exerciseId);
    if (ex == null) return;
    final store = AppScope.storeOf(context);
    final id = await showLogSheet(context, store, ex, editing: entry);
    if (id == null || !mounted) return;
    await _loadToday();
    widget.onLogged();
  }

  Future<void> _delete(LogEntry entry) async {
    final store = AppScope.storeOf(context);
    final messenger = ScaffoldMessenger.of(context);
    await store.deleteLogEntry(entry.id);
    await _loadToday();
    widget.onLogged();
    final name = gymExerciseById(entry.exerciseId)?.name ?? 'Exercise';
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Removed $name'),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              await store.addLogEntry(entry.exerciseId, entry.loggedAt, entry.sets);
              await _loadToday();
              widget.onLogged();
            },
          ),
        ),
      );
  }

  List<GymExercise> get _matches {
    final q = _search.text.trim().toLowerCase();
    return [
      for (final e in gymExercises)
        if (e.name.toLowerCase().contains(q) ||
            e.equipment.label.toLowerCase().contains(q) ||
            e.primary.any((m) => m.label.toLowerCase().contains(q)))
          e,
    ];
  }

  bool _routinesOpen = false;

  /// The routine to do next, when your split or routines point to one.
  Routine? _nextRoutine;

  void _toggle(GymCategory c) => setState(() => _open.contains(c) ? _open.remove(c) : _open.add(c));

  @override
  Widget build(BuildContext context) {
    final searching = _search.text.trim().isNotEmpty;
    final matches = searching ? _matches : const <GymExercise>[];
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, 0),
          sliver: SliverList.list(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Workout', style: AppType.display),
                        Text(
                          DateFormat('EEEE d MMMM').format(DateTime.now()),
                          style: AppType.small,
                        ),
                      ],
                    ),
                  ),
                  const ThemeToggleButton(),
                  const SizedBox(width: Space.s),
                  SettingsButton(
                    onClosed: () async {
                      // A restore may have replaced everything.
                      await _loadToday();
                      widget.onLogged();
                    },
                  ),
                ],
              ),
              const SizedBox(height: Space.l),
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
              _TodayCard(
                entries: _today,
                day: _day,
                isToday: _isToday,
                onDelete: _delete,
                onEdit: _edit,
              ),
              const SizedBox(height: Space.l),
              _SearchField(controller: _search, onChanged: () => setState(() {})),
              const SizedBox(height: Space.m),
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, 0),
          sliver: searching
              ? (matches.isEmpty
                    ? SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(top: Space.xl),
                          child: Text(
                            'No exercise matches "${_search.text.trim()}". Try a shorter word, '
                            'like "press" or "curl".',
                            style: AppType.body,
                          ),
                        ),
                      )
                    : SliverList.builder(
                        itemCount: matches.length,
                        itemBuilder: (context, i) => Padding(
                          padding: const EdgeInsets.only(bottom: Space.s),
                          child: SoftCard(
                            radius: Radii.inner,
                            padding: EdgeInsets.zero,
                            child: _ExerciseRow(
                              exercise: matches[i],
                              uses: _usage[matches[i].id],
                              onTap: () => _log(matches[i]),
                              onCamera: () => _camera(matches[i]),
                            ),
                          ),
                        ),
                      ))
              : SliverList.list(
                  children: [
                    for (final c in GymCategory.values)
                      Padding(
                        padding: const EdgeInsets.only(bottom: Space.m),
                        child: _ExerciseGroup(
                          category: c,
                          open: _open.contains(c),
                          showAll: _showAll.contains(c),
                          usage: _usage,
                          onToggle: () => _toggle(c),
                          onShowAll: () => setState(
                            () => _showAll.contains(c) ? _showAll.remove(c) : _showAll.add(c),
                          ),
                          onLog: _log,
                          onCamera: _camera,
                        ),
                      ),
                  ],
                ),
        ),
        // Routines at the end, folded but highlighted.
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.s, Space.gutter, navClearance),
          sliver: SliverToBoxAdapter(
            child: searching
                ? const SizedBox.shrink()
                : _RoutinesSection(
                    open: _routinesOpen,
                    onToggle: () => setState(() => _routinesOpen = !_routinesOpen),
                    routines: _routines,
                    next: _nextRoutine,
                    canSaveToday: _today.isNotEmpty,
                    saveLabel: _isToday ? 'Save today as a routine' : 'Save this day as a routine',
                    onStart: _startRoutine,
                    onEdit: (r) => _openEditor(r),
                    onNew: () => _openEditor(null),
                    onPlan: _makePlan,
                    onSaveToday: () =>
                        _openEditor(Routine(name: '', items: routineItemsFromEntries(_today))),
                  ),
          ),
        ),
      ],
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.entries,
    required this.day,
    required this.isToday,
    required this.onDelete,
    required this.onEdit,
  });
  final List<LogEntry> entries;
  final DateTime day;
  final bool isToday;
  final ValueChanged<LogEntry> onDelete;
  final ValueChanged<LogEntry> onEdit;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return SoftCard(
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: Palette.accent, shape: BoxShape.circle),
              child: Icon(Icons.edit_note_rounded, color: Palette.onAccent),
            ),
            const SizedBox(width: Space.m),
            Expanded(
              child: Text(
                isToday
                    ? 'Nothing logged today. Tap an exercise below when you do it.'
                    : 'Nothing logged on this day. Tap an exercise below to add it here.',
                style: AppType.body,
              ),
            ),
          ],
        ),
      );
    }
    final focus = classifyDay({for (final e in entries) ?gymExerciseById(e.exerciseId)}.toList());
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isToday ? 'Today' : DateFormat('EEEE d MMMM').format(day),
                  style: AppType.small,
                ),
              ),
              Text(
                '${entries.length} ${entries.length == 1 ? 'exercise' : 'exercises'}',
                style: AppType.small,
              ),
            ],
          ),
          Text(focus.label, style: AppType.title),
          const SizedBox(height: Space.s),
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.only(top: Space.s),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(right: Space.m),
                    decoration: BoxDecoration(color: Palette.accent, shape: BoxShape.circle),
                  ),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(Radii.inner),
                      onTap: () => onEdit(e),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            gymExerciseById(e.exerciseId)?.name ?? e.exerciseId,
                            style: AppType.bodyStrong,
                          ),
                          Text(e.summary, style: AppType.small.copyWith(fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => onEdit(e),
                    tooltip: 'Edit',
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    color: Palette.graphite,
                  ),
                  IconButton(
                    onPressed: () => onDelete(e),
                    tooltip: 'Remove',
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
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

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});
  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      padding: const EdgeInsets.only(left: Space.l, right: Space.xs),
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(Radii.control),
        boxShadow: Shadows.card,
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, color: Palette.graphite),
          const SizedBox(width: Space.s),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: (_) => onChanged(),
              style: AppType.body,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search ${gymExercises.length} exercises',
                hintStyle: AppType.body.copyWith(color: Palette.graphite),
                border: InputBorder.none,
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(
              onPressed: () {
                controller.clear();
                onChanged();
              },
              tooltip: 'Clear search',
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
        ],
      ),
    );
  }
}

/// One muscle group, closed by default so the page stays short. Open, it
/// lists what you do most, then the lifts most coaches prescribe, with the
/// rest folded under "More".
class _ExerciseGroup extends StatelessWidget {
  const _ExerciseGroup({
    required this.category,
    required this.open,
    required this.showAll,
    required this.usage,
    required this.onToggle,
    required this.onShowAll,
    required this.onLog,
    required this.onCamera,
  });

  final GymCategory category;
  final bool open;
  final bool showAll;
  final Map<String, int> usage;
  final VoidCallback onToggle;
  final VoidCallback onShowAll;
  final ValueChanged<GymExercise> onLog;
  final ValueChanged<GymExercise> onCamera;

  @override
  Widget build(BuildContext context) {
    final all = [
      for (final e in gymExercises)
        if (e.category == category) e,
    ];
    final yours = [
      for (final e in all)
        if ((usage[e.id] ?? 0) > 0) e,
    ]..sort((a, b) => usage[b.id]!.compareTo(usage[a.id]!));
    final top = yours.take(3).toList();
    final recommended = [
      for (final id in recommendedIds[category] ?? const <String>[])
        if (gymExerciseById(id) case final e? when !top.contains(e)) e,
    ];
    final rest = [
      for (final e in all)
        if (!top.contains(e) && !recommended.contains(e)) e,
    ];

    Widget label(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.l, Space.xs),
      child: Text(
        text.toUpperCase(),
        style: AppType.small.copyWith(
          fontSize: 11,
          letterSpacing: 0.8,
          fontWeight: FontWeight.w700,
          color: Palette.graphite,
        ),
      ),
    );
    Widget rows(List<GymExercise> list) => Column(
      children: [
        for (final e in list)
          _ExerciseRow(
            exercise: e,
            uses: usage[e.id],
            onTap: () => onLog(e),
            onCamera: () => onCamera(e),
          ),
      ],
    );

    return SoftCard(
      padding: EdgeInsets.zero,
      radius: Radii.inner + 4,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            child: InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(Radii.inner + 4),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.m, Space.m, Space.l, Space.m),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: open ? Palette.accent : Palette.chalk,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        categoryIcon(category),
                        size: 20,
                        color: open ? Palette.onAccent : Palette.slate,
                      ),
                    ),
                    const SizedBox(width: Space.m),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(category.label, style: AppType.heading),
                          Text(
                            top.isEmpty
                                ? '${all.length} exercises'
                                : '${all.length} exercises. You do ${top.first.name.toLowerCase()} most',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.small.copyWith(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    AnimatedRotation(
                      turns: open ? 0.5 : 0,
                      duration: Motion.quick,
                      child: Icon(Icons.expand_more_rounded, color: Palette.graphite),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !open
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Divider(height: 1, color: Palette.rule),
                      if (top.isNotEmpty) ...[label('Yours'), rows(top)],
                      if (recommended.isNotEmpty) ...[label('Recommended'), rows(recommended)],
                      if (rest.isNotEmpty) ...[
                        if (showAll) ...[label('More'), rows(rest)],
                        TextButton.icon(
                          onPressed: onShowAll,
                          icon: Icon(
                            showAll ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                          ),
                          label: Text(
                            showAll
                                ? 'Show fewer'
                                : 'More ${category.label.toLowerCase()} '
                                      'exercises (${rest.length})',
                          ),
                        ),
                      ],
                      const SizedBox(height: Space.s),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// One exercise: tap to log it. Exercises the camera can count also get a
/// camera button that starts a counted set.
class _ExerciseRow extends StatelessWidget {
  const _ExerciseRow({
    required this.exercise,
    required this.onTap,
    required this.onCamera,
    this.uses,
  });
  final GymExercise exercise;
  final VoidCallback onTap;
  final VoidCallback onCamera;
  final int? uses;

  @override
  Widget build(BuildContext context) {
    final muscles = exercise.primary.map((m) => m.label).join(', ');
    final u = uses;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.l, Space.s, Space.m, Space.s),
        child: Row(
          children: [
            ExerciseIcon(exercise, size: 40),
            const SizedBox(width: Space.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(exercise.name, style: AppType.bodyStrong),
                  Text(
                    u == null
                        ? '${exercise.equipment.label}. $muscles'
                        : '${exercise.equipment.label}. Logged $u ${u == 1 ? 'time' : 'times'}',
                    style: AppType.small.copyWith(fontSize: 12),
                  ),
                ],
              ),
            ),
            if (exercise.cameraTracked)
              IconButton(
                onPressed: onCamera,
                tooltip: 'Count with the camera',
                icon: Icon(Icons.videocam_outlined, color: Palette.accent, size: 22),
              ),
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: Palette.chalk, shape: BoxShape.circle),
              child: Icon(Icons.add_rounded, color: Palette.slate, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

/// Saved routines: start one in a tap, edit it, or make a new one.
class _RoutinesSection extends StatelessWidget {
  const _RoutinesSection({
    required this.open,
    required this.onToggle,
    required this.saveLabel,
    this.next,
    required this.routines,
    required this.canSaveToday,
    required this.onStart,
    required this.onEdit,
    required this.onNew,
    required this.onPlan,
    required this.onSaveToday,
  });

  final bool open;
  final VoidCallback onToggle;
  final Routine? next;
  final String saveLabel;
  final VoidCallback onPlan;
  final List<Routine> routines;
  final bool canSaveToday;
  final ValueChanged<Routine> onStart;
  final ValueChanged<Routine> onEdit;
  final VoidCallback onNew;
  final VoidCallback onSaveToday;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SoftCard(
          onTap: onToggle,
          color: Palette.highlight,
          padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.m, Space.m),
          child: Row(
            children: [
              Icon(Icons.playlist_play_rounded, color: Palette.accent),
              const SizedBox(width: Space.m),
              Expanded(
                child: Text(
                  routines.isEmpty ? 'Routines' : 'Routines · ${routines.length}',
                  style: AppType.bodyStrong,
                ),
              ),
              if (next case final r?)
                FilledButton.icon(
                  onPressed: () => onStart(r),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: Text('Next: ${r.name}', overflow: TextOverflow.ellipsis),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    maximumSize: const Size(170, 40),
                    padding: const EdgeInsets.symmetric(horizontal: Space.m),
                  ),
                )
              else
                TextButton.icon(
                  onPressed: onNew,
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: const Text('New'),
                  style: TextButton.styleFrom(minimumSize: const Size(0, 36)),
                ),
              AnimatedRotation(
                turns: open ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: Icon(Icons.expand_more_rounded, color: Palette.graphite),
              ),
            ],
          ),
        ),
        if (!open)
          const SizedBox.shrink()
        else if (routines.isEmpty) ...[
          const SizedBox(height: Space.s),
          SoftCard(
            onTap: onNew,
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: Palette.chalk, shape: BoxShape.circle),
                  child: Icon(Icons.playlist_add_rounded, color: Palette.slate),
                ),
                const SizedBox(width: Space.m),
                Expanded(
                  child: Text(
                    'Save the workouts you repeat, like "Push day A", and log them in one '
                    'tap, step by step.',
                    style: AppType.body,
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          const SizedBox(height: Space.s),
          for (final r in routines) ...[
            _RoutineCard(routine: r, onStart: () => onStart(r), onEdit: () => onEdit(r)),
            const SizedBox(height: Space.s),
          ],
        ],
        const SizedBox(height: Space.xs),
        Wrap(
          children: [
            TextButton.icon(
              onPressed: onPlan,
              icon: Icon(Icons.auto_awesome_rounded, size: 20, color: Palette.accent2),
              label: const Text('Make a plan with AI'),
            ),
            if (canSaveToday)
              TextButton.icon(
                onPressed: onSaveToday,
                icon: const Icon(Icons.bookmark_add_outlined, size: 20),
                label: Text(saveLabel),
              ),
          ],
        ),
      ],
    );
  }
}

class _RoutineCard extends StatelessWidget {
  const _RoutineCard({required this.routine, required this.onStart, required this.onEdit});
  final Routine routine;
  final VoidCallback onStart;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final names = [for (final it in routine.items) gymExerciseById(it.exerciseId)?.name ?? '?'];
    final preview = names.length <= 3
        ? names.join(', ')
        : '${names.take(3).join(', ')} and ${names.length - 3} more';
    final focus = classifyDay([
      for (final it in routine.items) ?gymExerciseById(it.exerciseId),
    ]).label;
    return SoftCard(
      onTap: onEdit,
      radius: Radii.inner + 4,
      padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.m, Space.m),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(routine.name, style: AppType.heading)),
                    if (routine.source == 'ai') ...[
                      const SizedBox(width: Space.s),
                      Icon(Icons.auto_awesome_rounded, size: 16, color: Palette.accent2),
                    ],
                  ],
                ),
                Text(
                  '${names.length} ${names.length == 1 ? 'exercise' : 'exercises'}. $focus',
                  style: AppType.small.copyWith(fontSize: 12, color: Palette.slate),
                ),
                Text(
                  preview,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.small.copyWith(fontSize: 12),
                ),
                const SizedBox(height: Space.s),
                Row(
                  children: [
                    for (final ex in [
                      for (final it in routine.items) ?gymExerciseById(it.exerciseId),
                    ].take(5))
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: ExerciseIcon(ex, size: 28),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.s),
          FilledButton.icon(
            onPressed: routine.items.isEmpty ? null : onStart,
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Start'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: Space.l),
            ),
          ),
        ],
      ),
    );
  }
}
