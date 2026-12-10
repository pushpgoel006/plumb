import 'package:flutter/material.dart';

import '../../ai/weekly_report.dart';
import '../../app.dart';
import '../../data/workout_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../screens/weekly_report_screen.dart';
import 'soft_card.dart';

/// On Today: last week's report, or this week so far when last week was empty.
class WeeklyReportCard extends StatefulWidget {
  const WeeklyReportCard({super.key, required this.onOpen});

  final Future<void> Function(Widget screen) onOpen;

  @override
  State<WeeklyReportCard> createState() => _WeeklyReportCardState();
}

class _WeeklyReportCardState extends State<WeeklyReportCard> {
  late Future<(WeekStats, WeeklyReport?)?> _data;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _data = _load(AppScope.storeOf(context));
  }

  Future<(WeekStats, WeeklyReport?)?> _load(WorkoutStore store) async {
    final last = await loadWeekStats(store, lastWeekStart());
    if (!last.isEmpty) return (last, await store.weeklyReport(last.weekStart));
    final now = await loadWeekStats(store, startOfWeek(DateTime.now()));
    return now.isEmpty ? null : (now, null);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _data,
      builder: (context, snap) {
        final data = snap.data;
        if (data == null) return const SizedBox.shrink();
        final (stats, report) = data;
        final thisWeek = !stats.weekStart.isBefore(startOfWeek(DateTime.now()));
        // A report in points previews its first point, without the bullet.
        final preview =
            report?.text.split('\n').first.replaceFirst(RegExp(r'^•\s*'), '') ??
            '${stats.days} ${stats.days == 1 ? 'day' : 'days'}, ${stats.totalSets} sets'
                '${stats.records.isEmpty ? '' : ', ${stats.records.length} '
                          '${stats.records.length == 1 ? 'record' : 'records'}'}.';
        return SoftCard(
          onTap: () => widget.onOpen(
            WeeklyReportScreen(weekStart: stats.weekStart, writeNow: report == null && !thisWeek),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(thisWeek ? 'This week so far' : 'Last week', style: AppType.small),
                    Text(
                      report == null && !thisWeek ? 'Your weekly report is ready' : 'Weekly report',
                      style: AppType.heading,
                    ),
                    const SizedBox(height: Space.xs),
                    Text(
                      preview,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.small.copyWith(color: Palette.slate),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.m),
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: Palette.accent, shape: BoxShape.circle),
                child: Icon(Icons.article_outlined, color: Palette.onAccent, size: 22),
              ),
            ],
          ),
        );
      },
    );
  }
}
