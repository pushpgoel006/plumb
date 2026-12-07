import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../gym/gym_catalog.dart';
import '../../gym/strength.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Shows the personal-record card over a burst of confetti.
/// Returns true if the user tapped "See progress".
Future<bool> showPrCelebration(
  BuildContext context,
  GymExercise exercise,
  List<PersonalRecord> records,
) async {
  HapticFeedback.heavyImpact();
  final reduceMotion = MediaQuery.of(context).disableAnimations;
  final result = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 320),
    transitionBuilder: (context, anim, _, child) => ScaleTransition(
      scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
      child: FadeTransition(opacity: anim, child: child),
    ),
    pageBuilder: (context, _, _) => Stack(
      children: [
        if (!reduceMotion) const Positioned.fill(child: IgnorePointer(child: _Confetti())),
        Center(
          child: _RecordCard(exercise: exercise, records: records),
        ),
      ],
    ),
  );
  return result ?? false;
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({required this.exercise, required this.records});
  final GymExercise exercise;
  final List<PersonalRecord> records;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: Space.xl),
        padding: const EdgeInsets.fromLTRB(Space.xl, Space.xl, Space.xl, Space.l),
        decoration: BoxDecoration(
          color: Palette.surface,
          borderRadius: BorderRadius.circular(Radii.sheet),
          boxShadow: Shadows.lifted,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFFD66B), Color(0xFFE0A31B)],
                ),
              ),
              child: const Icon(Icons.emoji_events_rounded, color: Colors.white, size: 40),
            ),
            const SizedBox(height: Space.l),
            Text(
              records.length == 1 ? 'New personal record' : '${records.length} new records',
              style: AppType.title,
              textAlign: TextAlign.center,
            ),
            Text(exercise.name, style: AppType.body.copyWith(color: Palette.graphite)),
            const SizedBox(height: Space.l),
            for (final r in records)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(r.kind.label, style: AppType.body)),
                    Text(r.text, style: AppType.bodyStrong),
                  ],
                ),
              ),
            const SizedBox(height: Space.l),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('See progress'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep going'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A one-shot confetti burst from the top of the screen.
class _Confetti extends StatefulWidget {
  const _Confetti();

  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _Piece {
  _Piece(math.Random r)
    : x = r.nextDouble(),
      delay = r.nextDouble() * 0.25,
      speed = 0.55 + r.nextDouble() * 0.6,
      drift = (r.nextDouble() - 0.5) * 0.35,
      spin = (r.nextDouble() - 0.5) * 14,
      size = 6 + r.nextDouble() * 7,
      color = const [
        Palette.accent,
        Color(0xFFFFC23D),
        Color(0xFF2E2E30),
        Color(0xFFF59A7E),
        Colors.white,
      ][r.nextInt(5)];

  final double x, delay, speed, drift, spin, size;
  final Color color;
}

class _ConfettiState extends State<_Confetti> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))
    ..forward();
  final _pieces = List.generate(90, (_) => _Piece(math.Random()));

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _anim,
    builder: (context, _) => CustomPaint(painter: _ConfettiPainter(_pieces, _anim.value)),
  );
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, this.t);
  final List<_Piece> pieces;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in pieces) {
      final local = ((t - p.delay) / (1 - p.delay)).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final fall = local * p.speed;
      final x = (p.x + p.drift * local + math.sin(local * 9 + p.x * 10) * 0.02) * size.width;
      final y = -20 + fall * (size.height + 40) * 1.1;
      final fade = local > 0.8 ? (1 - local) / 0.2 : 1.0;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.spin * local);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.5),
          const Radius.circular(1.5),
        ),
        Paint()..color = p.color.withValues(alpha: fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
