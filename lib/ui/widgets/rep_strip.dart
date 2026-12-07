import 'package:flutter/material.dart';

import '../../engine/exercise.dart';
import '../../engine/rep_counter.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// One bar per rep. Taller bars went deeper. Slate = clean, red = form fault,
/// light grey = short of full range.
class RepStrip extends StatelessWidget {
  const RepStrip({super.key, required this.reps, required this.spec, this.height = 120});

  final List<RepRecord> reps;
  final ExerciseSpec spec;
  final double height;

  /// 0..1: how far toward (and slightly past) the target the rep went.
  /// Works for both closing and opening exercises, since the signs cancel.
  double _depth(RepRecord r) {
    final range = spec.startAngle - spec.targetAngle;
    final reached = (spec.startAngle - r.deepestAngle) / range;
    return (reached / 1.25).clamp(0.08, 1.0);
  }

  Color _color(RepRecord r) {
    if (!r.full) return Palette.rule;
    if (r.faultIds.isNotEmpty) return Palette.fault;
    return Palette.slate;
  }

  String _describe(RepRecord r) {
    final kind = r.full ? 'full' : 'short';
    final faults = r.faultIds.map((id) => spec.faultById(id)?.summary).nonNulls.join(', ');
    return 'Rep ${r.index}, $kind, reached ${r.deepestAngle.round()} degrees'
        '${faults.isEmpty ? '' : ', $faults'}';
  }

  @override
  Widget build(BuildContext context) {
    if (reps.isEmpty) return const SizedBox.shrink();
    final labelEvery = reps.length <= 15 ? 1 : 5;
    return SizedBox(
      height: height + 22,
      child: LayoutBuilder(
        builder: (context, box) {
          const gap = 3.0;
          final barWidth = ((box.maxWidth - gap * (reps.length - 1)) / reps.length).clamp(
            4.0,
            28.0,
          );
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final r in reps)
                Padding(
                  padding: const EdgeInsets.only(right: gap),
                  child: Semantics(
                    label: _describe(r),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Container(width: barWidth, height: height * _depth(r), color: _color(r)),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 18,
                          width: barWidth,
                          child: (r.index % labelEvery == 0 || r.index == 1)
                              ? Text(
                                  '${r.index}',
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.visible,
                                  softWrap: false,
                                  style: AppType.small.copyWith(fontSize: 12),
                                )
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
