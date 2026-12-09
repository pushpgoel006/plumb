import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ai/ai_settings.dart';
import '../../ai/coach_ai.dart';
import '../../gym/consistency.dart';
import '../../gym/recovery.dart';
import '../../gym/suggestion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// One line from the coach on Today, written once a day (again only if the
/// suggestion changes) and kept, so it costs almost nothing. Shows only with
/// a Groq key; stays hidden if it can't be written.
class DailyTip extends StatefulWidget {
  const DailyTip({
    super.key,
    required this.suggestion,
    required this.recovery,
    required this.daysThisWeek,
  });

  final TrainSuggestion suggestion;
  final RecoveryMap recovery;
  final int daysThisWeek;

  @override
  State<DailyTip> createState() => _DailyTipState();
}

class _DailyTipState extends State<DailyTip> {
  String? _tip;

  String get _cacheKey =>
      '${DateFormat('yyyy-MM-dd').format(DateTime.now())}|${widget.suggestion.title}';

  @override
  void initState() {
    super.initState();
    groqKey.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    groqKey.removeListener(_load);
    super.dispose();
  }

  @override
  void didUpdateWidget(DailyTip old) {
    super.didUpdateWidget(old);
    if (old.suggestion.title != widget.suggestion.title) _load();
  }

  Future<void> _load() async {
    if (groqKey.value == null) {
      if (_tip != null && mounted) setState(() => _tip = null);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final key = _cacheKey;
    if (prefs.getString('daily_tip_key') == key) {
      if (mounted) setState(() => _tip = prefs.getString('daily_tip_text'));
      return;
    }
    try {
      final tip = await CoachAi().complete(
        fast: true,
        temperature: 0.5,
        system:
            'You are the coach in Plumb, a workout app. Write ONE short, specific training tip '
            'for today, under 22 words, from the data given only. No greeting, no numbers you '
            'were not given, no diet advice, no quotation marks.',
        prompt: _facts(),
      );
      final clean = tip.trim().replaceAll(RegExp(r'^"|"$'), '');
      await prefs.setString('daily_tip_key', key);
      await prefs.setString('daily_tip_text', clean);
      if (mounted) setState(() => _tip = clean);
    } catch (_) {
      // A tip is a nice-to-have; say nothing if it fails.
    }
  }

  String _facts() {
    String list(RecoveryStatus s) =>
        widget.recovery.withStatus(s).map((m) => m.label.toLowerCase()).join(', ');
    final s = widget.suggestion;
    return [
      'Suggested today: ${s.title}. ${s.reason}',
      if (s.exercises.isNotEmpty) 'Exercises: ${s.exercises.map((e) => e.name).join(', ')}.',
      'Sore: ${list(RecoveryStatus.sore).isEmpty ? 'nothing' : list(RecoveryStatus.sore)}.',
      'Recovering: ${list(RecoveryStatus.recovering).isEmpty ? 'nothing' : list(RecoveryStatus.recovering)}.',
      'Trained ${widget.daysThisWeek} of ${weeklyGoal.value} days this week.',
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final tip = _tip;
    if (tip == null || tip.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.m),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.auto_awesome_rounded, size: 16, color: Palette.accent2),
          ),
          const SizedBox(width: Space.s),
          Expanded(
            child: Text(tip, style: AppType.small.copyWith(color: Palette.slate)),
          ),
        ],
      ),
    );
  }
}
