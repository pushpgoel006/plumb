import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app.dart';
import '../../data/workout_store.dart';
import '../../gym/activity.dart';
import '../../gym/day_classifier.dart';
import '../../gym/gym_catalog.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../gym/strength.dart';
import '../widgets/log_sheet.dart';
import '../widgets/pr_celebration.dart';
import 'exercise_detail_screen.dart';
import '../widgets/soft_card.dart';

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
  GymCategory? _category;
  List<LogEntry> _today = const [];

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
    final entries = await store.logEntries(since: dayOf(DateTime.now()));
    if (mounted) setState(() => _today = entries);
  }

  Future<void> _log(GymExercise ex) async {
    final store = AppScope.storeOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final entryId = await showLogSheet(context, store, ex);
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
          content: Text('Logged ${ex.name.toLowerCase()}. Pick your next exercise.'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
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
        if ((_category == null || e.category == _category) &&
            (q.isEmpty ||
                e.name.toLowerCase().contains(q) ||
                e.equipment.label.toLowerCase().contains(q) ||
                e.primary.any((m) => m.label.toLowerCase().contains(q))))
          e,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final matches = _matches;
    final grouped = _category == null && _search.text.trim().isEmpty;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, 0),
          sliver: SliverList.list(
            children: [
              Text('Log', style: AppType.display),
              Text(DateFormat('EEEE d MMMM').format(DateTime.now()), style: AppType.small),
              const SizedBox(height: Space.l),
              _TodayCard(entries: _today, onDelete: _delete),
              const SizedBox(height: Space.l),
              _SearchField(controller: _search, onChanged: () => setState(() {})),
              const SizedBox(height: Space.m),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              children: [
                _CategoryChip(
                  label: 'All',
                  selected: _category == null,
                  onTap: () => setState(() => _category = null),
                ),
                for (final c in GymCategory.values)
                  _CategoryChip(
                    label: c.label,
                    selected: _category == c,
                    onTap: () => setState(() => _category = c),
                  ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.m, Space.gutter, navClearance),
          sliver: matches.isEmpty
              ? SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: Space.xl),
                    child: Text(
                      'No exercise matches "${_search.text.trim()}". Try a shorter word, like '
                      '"press" or "curl".',
                      style: AppType.body,
                    ),
                  ),
                )
              : SliverList.builder(
                  itemCount: matches.length,
                  itemBuilder: (context, i) {
                    final e = matches[i];
                    final header = grouped && (i == 0 || matches[i - 1].category != e.category);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (header)
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              Space.xs,
                              i == 0 ? Space.s : Space.xl,
                              0,
                              Space.s,
                            ),
                            child: Text(e.category.label, style: AppType.heading),
                          ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.s),
                          child: _ExerciseRow(exercise: e, onTap: () => _log(e)),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.entries, required this.onDelete});
  final List<LogEntry> entries;
  final ValueChanged<LogEntry> onDelete;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return SoftCard(
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(color: Palette.accent, shape: BoxShape.circle),
              child: const Icon(Icons.edit_note_rounded, color: Palette.onAccent),
            ),
            const SizedBox(width: Space.m),
            Expanded(
              child: Text(
                'Nothing logged today. Tap an exercise below when you do it.',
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
              Expanded(child: Text('Today', style: AppType.small)),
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
                    decoration: const BoxDecoration(color: Palette.accent, shape: BoxShape.circle),
                  ),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(Radii.inner),
                      onTap: () {
                        final ex = gymExerciseById(e.exerciseId);
                        if (ex == null) return;
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ExerciseDetailScreen(exercise: ex),
                          ),
                        );
                      },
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
          const Icon(Icons.search_rounded, color: Palette.graphite),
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

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: Space.s),
      child: Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: Motion.quick,
            padding: const EdgeInsets.symmetric(horizontal: Space.l),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? Palette.slate : Palette.surface,
              borderRadius: BorderRadius.circular(Radii.control),
              border: Border.all(color: selected ? Palette.slate : Palette.rule),
            ),
            child: Text(
              label,
              style: AppType.small.copyWith(
                color: selected ? Palette.surface : Palette.slate,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExerciseRow extends StatelessWidget {
  const _ExerciseRow({required this.exercise, required this.onTap});
  final GymExercise exercise;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muscles = exercise.primary.map((m) => m.label).join(', ');
    return SoftCard(
      onTap: onTap,
      radius: Radii.inner,
      padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.m, Space.m),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(exercise.name, style: AppType.bodyStrong)),
                    if (exercise.cameraTracked) ...[
                      const SizedBox(width: Space.s),
                      const Tooltip(
                        message: 'The camera can count this one',
                        child: Icon(Icons.videocam_outlined, size: 16, color: Palette.accent),
                      ),
                    ],
                  ],
                ),
                Text(
                  '${exercise.equipment.label}. $muscles',
                  style: AppType.small.copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(color: Palette.chalk, shape: BoxShape.circle),
            child: const Icon(Icons.add_rounded, color: Palette.slate, size: 20),
          ),
        ],
      ),
    );
  }
}
