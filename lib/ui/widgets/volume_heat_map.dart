import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../gym/muscles.dart';
import '../../gym/recovery.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'soft_card.dart';

/// Sets per muscle per week for the last eight weeks: one row per muscle,
/// one cell per week, darker for more sets. Tap a row for that muscle.
class VolumeHeatMap extends StatelessWidget {
  const VolumeHeatMap({super.key, required this.weeks, required this.onMuscle});

  final List<WeekVolume> weeks;
  final ValueChanged<MuscleGroup> onMuscle;

  /// Cell colour: grey for none, then pale to deep orange; 10 to 20 sets is
  /// the full accent.
  static Color cellColor(double sets) {
    if (sets <= 0) return Palette.inset;
    if (sets < 5) return Palette.accentPale;
    if (sets < weeklySetTarget.low) return Palette.accentSoft;
    if (sets <= weeklySetTarget.high) return Palette.accent;
    return const Color(0xFFA63A1F);
  }

  @override
  Widget build(BuildContext context) {
    final thisWeek = weeks.last.sets;
    final inRange = MuscleGroup.values
        .where((m) => (thisWeek[m] ?? 0) >= weeklySetTarget.low)
        .length;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Weekly volume', style: AppType.heading),
          Text(
            'Sets per muscle each week. Helping muscles count half. '
            '$inRange of ${MuscleGroup.values.length} muscles are in the '
            '${weeklySetTarget.low} to ${weeklySetTarget.high} set range this week.',
            style: AppType.small,
          ),
          const SizedBox(height: Space.l),
          Row(
            children: [
              const SizedBox(width: 108),
              for (final w in weeks)
                Expanded(
                  child: Center(
                    child: Text(
                      DateFormat('d/M').format(w.weekStart),
                      style: AppType.small.copyWith(fontSize: 10),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.xs),
          for (final m in MuscleGroup.values)
            Semantics(
              button: true,
              label:
                  '${m.label}: ${weeks.map((w) => (w.sets[m] ?? 0).round()).join(', ')} sets per week',
              excludeSemantics: true,
              child: InkWell(
                onTap: () => onMuscle(m),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 108,
                        child: Text(
                          m.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.small.copyWith(color: Palette.slate, fontSize: 13),
                        ),
                      ),
                      for (final w in weeks)
                        Expanded(
                          child: Container(
                            height: 22,
                            margin: const EdgeInsets.all(1.5),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: cellColor(w.sets[m] ?? 0),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: (w.sets[m] ?? 0) >= weeklySetTarget.low
                                ? Text(
                                    '${(w.sets[m]!).round()}',
                                    style: AppType.small.copyWith(
                                      color: Palette.onAccent,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: Space.m),
          Wrap(
            spacing: Space.m,
            runSpacing: Space.xs,
            children: [
              _key(cellColor(0), 'None'),
              _key(cellColor(2), 'Under 5'),
              _key(cellColor(7), '5 to 9'),
              _key(cellColor(12), '10 to 20'),
              _key(cellColor(25), 'Over 20'),
            ],
          ),
        ],
      ),
    );
  }

  static Widget _key(Color c, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)),
      ),
      const SizedBox(width: 4),
      Text(label, style: AppType.small.copyWith(fontSize: 11)),
    ],
  );
}
