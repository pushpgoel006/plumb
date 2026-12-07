import 'package:flutter/material.dart';

import '../../data/workout_store.dart';
import '../../engine/exercise.dart';
import '../../engine/exercises.dart';
import '../../engine/fatigue.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'soft_card.dart';

/// Average range of motion per camera set, oldest first, per exercise.
Map<ExerciseSpec, List<int>> romBySet(List<RepRow> rows) {
  final bySet = <int, List<RepRow>>{};
  for (final r in rows) {
    bySet.putIfAbsent(r.setId, () => []).add(r);
  }
  final sets = bySet.values.toList()
    ..sort((a, b) => a.first.setStartedAt.compareTo(b.first.setStartedAt));
  final out = <ExerciseSpec, List<int>>{};
  for (final reps in sets) {
    final spec = exercises.where((e) => e.id == reps.first.exerciseId).firstOrNull;
    if (spec == null) continue;
    final rom = averageRomPercent(spec, reps.map((r) => r.rep));
    if (rom != null) out.putIfAbsent(spec, () => []).add(rom);
  }
  return out;
}

/// How deep each set went, as a share of the full range. With one exercise
/// chosen: a chart of its last sets. With all: a row per exercise.
class RomCard extends StatelessWidget {
  const RomCard({super.key, required this.rom, this.only});

  final Map<ExerciseSpec, List<int>> rom;
  final ExerciseSpec? only;

  static const _shown = 12;

  @override
  Widget build(BuildContext context) {
    final spec = only;
    final entries = [
      for (final e in rom.entries)
        if (spec == null || e.key == spec) e,
    ];
    if (entries.isEmpty) return const SizedBox.shrink();
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Range of motion', style: AppType.heading),
          if (spec != null) ..._single(entries.single.value) else ..._all(entries),
        ],
      ),
    );
  }

  List<Widget> _single(List<int> all) {
    final values = all.length > _shown ? all.sublist(all.length - _shown) : all;
    final first = all.first, last = all.last;
    final change = last - first;
    return [
      Text(
        all.length == 1
            ? 'Your set covered $last% of the full range. Do another to see the trend.'
            : 'Average depth per set. Latest $last%, first $first%'
                  '${change == 0 ? '' : ' (${change > 0 ? '+' : ''}$change points)'}.',
        style: AppType.small,
      ),
      if (values.length >= 2) ...[
        const SizedBox(height: Space.l),
        Semantics(
          label: 'Range per set, oldest first: ${values.map((v) => '$v%').join(', ')}',
          excludeSemantics: true,
          child: SizedBox(
            height: 140,
            width: double.infinity,
            child: CustomPaint(painter: _RomPainter(values)),
          ),
        ),
      ],
    ];
  }

  List<Widget> _all(List<MapEntry<ExerciseSpec, List<int>>> entries) => [
    Text('Average depth of your latest set, as a share of the full range.', style: AppType.small),
    const SizedBox(height: Space.m),
    for (final e in entries)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.s),
        child: Row(
          children: [
            Expanded(child: Text(e.key.name, style: AppType.bodyStrong)),
            if (e.value.length >= 2)
              SizedBox(
                width: 72,
                height: 28,
                child: CustomPaint(
                  painter: _RomPainter(
                    e.value.length > _shown ? e.value.sublist(e.value.length - _shown) : e.value,
                    compact: true,
                  ),
                ),
              ),
            const SizedBox(width: Space.m),
            SizedBox(
              width: 52,
              child: Text('${e.value.last}%', textAlign: TextAlign.right, style: AppType.figure),
            ),
          ],
        ),
      ),
  ];
}

/// Line of range per set, with the 100% (full range) line dashed.
class _RomPainter extends CustomPainter {
  _RomPainter(this.values, {this.compact = false});
  final List<int> values;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final lo = [60, ...values].reduce((a, b) => a < b ? a : b).toDouble();
    final hi = [110, ...values].reduce((a, b) => a > b ? a : b).toDouble();
    final pad = compact ? 3.0 : 10.0;
    double x(int i) => pad + (size.width - 2 * pad) * i / (values.length - 1);
    double y(double v) => pad + (size.height - 2 * pad) * (1 - (v - lo) / (hi - lo));

    // Full range line.
    final full = y(100);
    final dash = Paint()
      ..color = Palette.rule
      ..strokeWidth = 1.5;
    for (var dx = 0.0; dx < size.width; dx += 8) {
      canvas.drawLine(Offset(dx, full), Offset(dx + 4, full), dash);
    }
    if (!compact) {
      final tp = TextPainter(
        text: TextSpan(text: 'Full range', style: AppType.small.copyWith(fontSize: 10)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(size.width - tp.width, full - tp.height - 2));
    }

    final path = Path()..moveTo(x(0), y(values[0].toDouble()));
    for (var i = 1; i < values.length; i++) {
      path.lineTo(x(i), y(values[i].toDouble()));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Palette.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = compact ? 2 : 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    for (var i = 0; i < values.length; i++) {
      if (compact && i != values.length - 1) continue;
      canvas.drawCircle(
        Offset(x(i), y(values[i].toDouble())),
        compact ? 3 : 4,
        Paint()..color = Palette.accent,
      );
    }
  }

  @override
  bool shouldRepaint(_RomPainter old) => old.values != values;
}
