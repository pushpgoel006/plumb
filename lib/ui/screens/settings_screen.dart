import 'package:flutter/material.dart';

import '../../data/units.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../gym/consistency.dart';
import '../../gym/splits.dart';
import '../../ai/ai_settings.dart';
import '../../reminders/reminders.dart';
import '../widgets/ai_key_card.dart';
import '../widgets/gym_reminder_card.dart';
import '../widgets/backup_card.dart';
import '../widgets/rest_timer.dart';
import '../widgets/soft_card.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _open(BuildContext context, String title, Widget section) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.s, Space.gutter, Space.xxl),
            children: [section],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Every setting is a row; tapping it opens that setting on its own page.
    final rows = <(IconData, String, Listenable?, String Function(), Widget)>[
      (
        Icons.auto_awesome_rounded,
        'AI',
        groqKey,
        () => groqKey.value == null ? 'Not set up' : 'Groq connected',
        const AiKeyCard(),
      ),
      (
        Icons.notifications_active_outlined,
        'Gym reminder',
        gymReminder,
        () {
          final r = gymReminder.value;
          if (!r.enabled) return 'Off';
          final t = TimeOfDay(hour: r.minutes ~/ 60, minute: r.minutes % 60);
          return 'Gym at ${t.format(context)} · ${r.days.length} days';
        },
        const GymReminderCard(),
      ),
      (
        Icons.flag_outlined,
        'Weekly training goal',
        weeklyGoal,
        () => '${weeklyGoal.value} days a week',
        const _GoalSection(),
      ),
      (
        Icons.view_week_outlined,
        'Training split',
        trainingSplit,
        () => trainingSplit.value.label,
        const _SplitSection(),
      ),
      (
        Icons.timer_outlined,
        'Rest between sets',
        restSeconds,
        () => restText(restSeconds.value),
        const _RestSection(),
      ),
      (
        Icons.scale_outlined,
        'Weight unit',
        weightUnit,
        () => weightUnit.value.label,
        const _UnitSection(),
      ),
      (Icons.cloud_upload_outlined, 'Backup', null, () => 'Export or restore', const BackupCard()),
    ];
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xxl),
        children: [
          Text('Settings', style: AppType.display),
          const SizedBox(height: Space.xl),
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: Space.s),
            child: Column(
              children: [
                for (final (i, (icon, title, listen, summary, section)) in rows.indexed) ...[
                  if (i > 0) Divider(height: 1, indent: 64, color: Palette.rule),
                  ListenableBuilder(
                    listenable: listen ?? const AlwaysStoppedAnimation(0),
                    builder: (context, _) => ListTile(
                      onTap: () => _open(context, title, section),
                      leading: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(color: Palette.highlight, shape: BoxShape.circle),
                        child: Icon(icon, size: 20, color: Palette.accent),
                      ),
                      title: Text(title, style: AppType.bodyStrong),
                      subtitle: Text(summary(), style: AppType.small),
                      trailing: Icon(Icons.chevron_right_rounded, color: Palette.graphite),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _UnitSection extends StatelessWidget {
  const _UnitSection();

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: ValueListenableBuilder<WeightUnit>(
        valueListenable: weightUnit,
        builder: (context, unit, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Weight unit', style: AppType.heading),
            const SizedBox(height: Space.xs),
            Text(
              'Used everywhere you log or see weights. Your history converts '
              'automatically.',
              style: AppType.small,
            ),
            const SizedBox(height: Space.l),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<WeightUnit>(
                segments: const [
                  ButtonSegment(value: WeightUnit.kg, label: Text('Kilograms (kg)')),
                  ButtonSegment(value: WeightUnit.lb, label: Text('Pounds (lb)')),
                ],
                selected: {unit},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setWeightUnit(s.single),
                style: ButtonStyle(
                  backgroundColor: WidgetStateProperty.resolveWith(
                    (states) =>
                        states.contains(WidgetState.selected) ? Palette.slate : Palette.chalk,
                  ),
                  foregroundColor: WidgetStateProperty.resolveWith(
                    (states) =>
                        states.contains(WidgetState.selected) ? Palette.surface : Palette.slate,
                  ),
                  side: const WidgetStatePropertyAll(BorderSide.none),
                  textStyle: WidgetStatePropertyAll(AppType.bodyStrong),
                  minimumSize: const WidgetStatePropertyAll(Size.fromHeight(48)),
                ),
              ),
            ),
            const SizedBox(height: Space.m),
            Text('Example: 60 kg is ${formatWeight(60, WeightUnit.lb)}.', style: AppType.small),
          ],
        ),
      ),
    );
  }
}

class _RestSection extends StatelessWidget {
  const _RestSection();

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: ValueListenableBuilder<int>(
        valueListenable: restSeconds,
        builder: (context, rest, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Rest between sets', style: AppType.heading),
            const SizedBox(height: Space.xs),
            Text(
              'When you tick a set off during a workout, a timer counts this down and '
              'vibrates when it is time for the next set.',
              style: AppType.small,
            ),
            const SizedBox(height: Space.l),
            Wrap(
              spacing: Space.s,
              children: [
                for (final c in restChoices)
                  ChoiceChip(
                    label: Text(restText(c)),
                    selected: rest == c,
                    onSelected: (_) => setRestSeconds(c),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GoalSection extends StatelessWidget {
  const _GoalSection();

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: ValueListenableBuilder<int>(
        valueListenable: weeklyGoal,
        builder: (context, goal, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Weekly training goal', style: AppType.heading),
            const SizedBox(height: Space.xs),
            Text(
              'How many days a week you aim to train. Weeks that hit it build your streak.',
              style: AppType.small,
            ),
            const SizedBox(height: Space.l),
            Wrap(
              spacing: Space.s,
              children: [
                for (var d = 2; d <= 7; d++)
                  ChoiceChip(
                    label: Text('$d'),
                    selected: goal == d,
                    onSelected: (_) => setWeeklyGoal(d),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SplitSection extends StatelessWidget {
  const _SplitSection();

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: ValueListenableBuilder<TrainingSplit>(
        valueListenable: trainingSplit,
        builder: (context, current, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Training split', style: AppType.heading),
            const SizedBox(height: Space.xs),
            Text(
              'How "What should I train today?" picks the day. A split goes in order, '
              'and skips ahead when the next day would work a sore muscle.',
              style: AppType.small,
            ),
            const SizedBox(height: Space.m),
            for (final split in TrainingSplit.values)
              RadioListTile<TrainingSplit>(
                value: split,
                groupValue: current,
                onChanged: (v) => setTrainingSplit(v!),
                contentPadding: EdgeInsets.zero,
                title: Text(split.label, style: AppType.bodyStrong),
                subtitle: Text(split.description, style: AppType.small),
              ),
          ],
        ),
      ),
    );
  }
}
