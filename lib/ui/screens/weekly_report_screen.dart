import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../ai/coach_ai.dart';
import '../../ai/weekly_report.dart';
import '../../app.dart';
import '../../diet/diet_log.dart';
import '../../diet/targets.dart';
import '../../data/workout_store.dart';
import '../../gym/muscles.dart';
import '../../gym/recovery.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/coach_text.dart';
import '../widgets/soft_card.dart';
import '../widgets/volume_heat_map.dart';

/// Works out a week's numbers from the store.
Future<WeekStats> loadWeekStats(WorkoutStore store, DateTime weekStart) async {
  final from = DateTime(weekStart.year, weekStart.month, weekStart.day - 7);
  final end = DateTime(weekStart.year, weekStart.month, weekStart.day + 7);
  final entries = await store.logEntries(until: end);
  final camera = (await store.sets(
    since: from,
    limit: 5000,
  )).where((s) => s.startedAt.isBefore(end)).toList();
  return WeekStats.compute(
    events: trainingEvents(
      cameraSets: camera,
      logEntries: [
        for (final e in entries)
          if (!e.loggedAt.isBefore(from)) e,
      ],
    ),
    entries: entries,
    cameraSets: camera,
    weekStart: weekStart,
    food: await store.foodLog(since: dietDayRange(weekStart).$1, until: dietDayRange(end).$1),
    proteinTarget: dietProfile.value == null ? null : DietTargets.of(dietProfile.value!).protein,
  );
}

/// The week before this one (Monday).
DateTime lastWeekStart([DateTime? now]) {
  final w = startOfWeek(now ?? DateTime.now());
  return DateTime(w.year, w.month, w.day - 7);
}

/// One week: the numbers, and a short report written by the local model.
class WeeklyReportScreen extends StatefulWidget {
  const WeeklyReportScreen({super.key, required this.weekStart, this.writeNow = false});

  final DateTime weekStart;

  /// Start writing the report straight away if there isn't one.
  final bool writeNow;

  @override
  State<WeeklyReportScreen> createState() => _WeeklyReportScreenState();
}

class _WeeklyReportScreenState extends State<WeeklyReportScreen> {
  late DateTime _week = widget.weekStart;
  WeekStats? _stats;
  WeeklyReport? _report;
  bool _writing = false;
  bool _loaded = false;

  bool get _finished => !_stats!.weekEnd.isAfter(DateTime.now());
  bool get _isLatest => !_week.isBefore(startOfWeek(DateTime.now()));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _load(write: widget.writeNow);
    }
  }

  Future<void> _load({bool write = false}) async {
    final store = AppScope.storeOf(context);
    final stats = await loadWeekStats(store, _week);
    final report = await store.weeklyReport(_week);
    if (!mounted) return;
    setState(() {
      _stats = stats;
      _report = report;
    });
    if (write && report == null && !stats.isEmpty) await _write();
  }

  Future<void> _write() async {
    final stats = _stats;
    if (stats == null || _writing) return;
    final store = AppScope.storeOf(context);
    setState(() => _writing = true);
    final report = await writeWeeklyReport(stats);
    // Only finished weeks are kept; the current week changes every day.
    if (_finished) await store.saveWeeklyReport(report);
    if (!mounted) return;
    setState(() {
      _report = report;
      _writing = false;
    });
  }

  void _shift(int weeks) {
    setState(() {
      _week = DateTime(_week.year, _week.month, _week.day + 7 * weeks);
      _stats = null;
      _report = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    return Scaffold(
      appBar: AppBar(title: const Text('Weekly report')),
      body: stats == null
          ? Center(child: CircularProgressIndicator(color: Palette.accent))
          : ListView(
              padding: const EdgeInsets.fromLTRB(Space.gutter, Space.s, Space.gutter, Space.xxl),
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => _shift(-1),
                      icon: const Icon(Icons.chevron_left_rounded),
                      tooltip: 'Week before',
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(_isLatest ? 'This week so far' : 'Week of', style: AppType.small),
                          Text(
                            stats.rangeText,
                            style: AppType.heading,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _isLatest ? null : () => _shift(1),
                      icon: const Icon(Icons.chevron_right_rounded),
                      tooltip: 'Week after',
                    ),
                  ],
                ),
                const SizedBox(height: Space.l),
                _WeekTable(stats: stats),
                const SizedBox(height: Space.l),
                _ReportCard(
                  report: _report,
                  writing: _writing,
                  empty: stats.isEmpty,
                  onWrite: _write,
                ),
                if (stats.dayTypes.isNotEmpty) ...[
                  const SizedBox(height: Space.l),
                  SoftCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Sessions', style: AppType.heading),
                        const SizedBox(height: Space.s),
                        CoachText(
                          [
                            '| Day | Workout |',
                            for (final (n, t) in stats.dayTypes.indexed)
                              '| ${n < stats.dayDates.length ? DateFormat('EEE d MMM').format(stats.dayDates[n]) : ''} | $t |',
                          ].join('\n'),
                        ),
                        if (stats.records.isNotEmpty) ...[
                          const SizedBox(height: Space.l),
                          Text('Records', style: AppType.heading),
                          const SizedBox(height: Space.s),
                          for (final r in stats.records)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: EdgeInsets.only(top: 3),
                                    child: Icon(
                                      Icons.emoji_events_rounded,
                                      size: 16,
                                      color: Palette.accent,
                                    ),
                                  ),
                                  const SizedBox(width: Space.s),
                                  Expanded(child: Text(r, style: AppType.body)),
                                ],
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.l),
                  _MuscleSetsCard(stats: stats),
                ],
              ],
            ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.report,
    required this.writing,
    required this.empty,
    required this.onWrite,
  });

  final WeeklyReport? report;
  final bool writing;
  final bool empty;
  final VoidCallback onWrite;

  @override
  Widget build(BuildContext context) {
    final r = report;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 18, color: Palette.accent2),
              const SizedBox(width: Space.s),
              Expanded(child: Text('Coach\'s report', style: AppType.heading)),
            ],
          ),
          const SizedBox(height: Space.s),
          if (empty)
            Text('Nothing logged this week, so there is nothing to report.', style: AppType.body)
          else if (writing)
            Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Palette.accent),
                ),
                const SizedBox(width: Space.m),
                Expanded(
                  child: Text(
                    usingGroq
                        ? 'Writing it now…'
                        : '$coachModelLabel is writing it on your PC. This can take a minute.',
                    style: AppType.body,
                  ),
                ),
              ],
            )
          else if (r == null) ...[
            Text(
              'Get a short summary of the week and what to focus on next, written by '
              '$coachWhere.',
              style: AppType.body,
            ),
            const SizedBox(height: Space.l),
            FilledButton(onPressed: onWrite, child: const Text('Write the report')),
          ] else ...[
            CoachText(r.text),
            if (!r.byCoach) ...[
              const SizedBox(height: Space.s),
              Text(
                'Written without the coach, because your PC couldn\'t be reached.',
                style: AppType.small,
              ),
            ],
            const SizedBox(height: Space.s),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onWrite,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Write it again'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MuscleSetsCard extends StatelessWidget {
  const _MuscleSetsCard({required this.stats});
  final WeekStats stats;

  @override
  Widget build(BuildContext context) {
    final muscles = MuscleGroup.values.toList()
      ..sort((a, b) => (stats.setsByMuscle[b] ?? 0).compareTo(stats.setsByMuscle[a] ?? 0));
    final top = [
      weeklySetTarget.high.toDouble(),
      ...stats.setsByMuscle.values,
    ].reduce((a, b) => a > b ? a : b);
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Sets per muscle', style: AppType.heading),
          Text(
            'Helping muscles count half. ${weeklySetTarget.low} to ${weeklySetTarget.high} a week '
            'suits most people.',
            style: AppType.small,
          ),
          const SizedBox(height: Space.m),
          for (final m in muscles)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(
                    width: 110,
                    child: Text(m.label, style: AppType.small.copyWith(color: Palette.slate)),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final v = stats.setsByMuscle[m] ?? 0;
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            height: 14,
                            width: v == 0 ? 4 : box.maxWidth * v / top,
                            decoration: BoxDecoration(
                              color: VolumeHeatMap.cellColor(v),
                              borderRadius: BorderRadius.circular(7),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  SizedBox(
                    width: 36,
                    child: Text(
                      '${(stats.setsByMuscle[m] ?? 0).round()}',
                      textAlign: TextAlign.right,
                      style: AppType.small.copyWith(
                        color: Palette.slate,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The week in numbers, as a small table: this week against the week before
/// where that is known.
class _WeekTable extends StatelessWidget {
  const _WeekTable({required this.stats});
  final WeekStats stats;

  @override
  Widget build(BuildContext context) {
    final change = stats.previousTotalSets == 0
        ? ''
        : ' (${stats.totalSets >= stats.previousTotalSets ? '+' : ''}'
              '${stats.totalSets - stats.previousTotalSets})';
    final rows = [
      '| | This week |',
      '| Days trained | ${stats.days} |',
      '| Sets | ${stats.totalSets}$change |',
      if (stats.previousTotalSets > 0) '| Sets the week before | ${stats.previousTotalSets} |',
      '| Records | ${stats.records.length} |',
      if (stats.averageForm != null) '| Camera form | ${stats.averageForm} |',
      if (stats.foodDays > 0 && stats.proteinTarget != null)
        '| Protein target hit | ${stats.proteinDaysHit} of ${stats.foodDays} days |',
      if (stats.averageKcal != null) '| Average calories | ${stats.averageKcal} kcal |',
    ];
    return SoftCard(child: CoachText(rows.join('\n')));
  }
}
