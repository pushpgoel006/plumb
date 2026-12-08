import 'package:flutter/material.dart';

import '../../data/units.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../gym/consistency.dart';
import '../widgets/backup_card.dart';
import '../widgets/rest_timer.dart';
import '../widgets/soft_card.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xxl),
        children: [
          Text('Settings', style: AppType.display),
          const SizedBox(height: Space.xl),
          SoftCard(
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
                          (states) => states.contains(WidgetState.selected)
                              ? Palette.surface
                              : Palette.slate,
                        ),
                        side: const WidgetStatePropertyAll(BorderSide.none),
                        textStyle: WidgetStatePropertyAll(AppType.bodyStrong),
                        minimumSize: const WidgetStatePropertyAll(Size.fromHeight(48)),
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.m),
                  Text(
                    'Example: 60 kg is ${formatWeight(60, WeightUnit.lb)}.',
                    style: AppType.small,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.l),
          SoftCard(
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
          ),
          const SizedBox(height: Space.l),
          SoftCard(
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
          ),
          const SizedBox(height: Space.l),
          const BackupCard(),
        ],
      ),
    );
  }
}
