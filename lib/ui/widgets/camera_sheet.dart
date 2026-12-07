import 'package:flutter/material.dart';

import '../../app.dart';
import '../../engine/exercise.dart';
import '../../engine/exercises.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../screens/guide_screen.dart';
import '../screens/live_screen.dart';
import '../screens/setup_screen.dart';
import 'soft_card.dart';

/// The camera panel, opened from the camera button: "Just start moving"
/// (the camera works out the exercise), or pick one of the exercises it can
/// count. Calls [onDone] after a set, so the pages refresh.
Future<void> showCameraSheet(BuildContext context, {required VoidCallback onDone}) async {
  final best = await AppScope.storeOf(context).bestSets();
  if (!context.mounted) return;
  final navigator = Navigator.of(context);

  Future<void> open(Widget screen) async {
    navigator.pop();
    await navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
    onDone();
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Palette.chalk,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
    ),
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.m, Space.gutter, Space.xxl),
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Palette.rule,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: Space.l),
          Text('Camera', style: AppType.title),
          const SizedBox(height: Space.xs),
          Text(
            'Prop your phone up and step back. It counts the reps that reach full range, checks '
            'your form and saves each set to your log.',
            style: AppType.small,
          ),
          const SizedBox(height: Space.l),
          SoftCard(
            onTap: () => open(const LiveScreen()),
            color: Palette.slate,
            radius: Radii.inner + 4,
            padding: const EdgeInsets.fromLTRB(Space.m, Space.m, Space.l, Space.m),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(color: Palette.accent, shape: BoxShape.circle),
                  child: const Icon(Icons.auto_awesome_rounded, color: Palette.onAccent),
                ),
                const SizedBox(width: Space.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Just start moving',
                        style: AppType.heading.copyWith(color: Palette.chalk),
                      ),
                      Text(
                        'It works out which exercise you are doing.',
                        style: AppType.small.copyWith(color: Palette.rule),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Palette.rule),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xs, Space.xl, 0, Space.m),
            child: Text('Or pick one', style: AppType.heading),
          ),
          for (final spec in exercises) ...[
            _CameraExerciseRow(
              spec: spec,
              best: best[spec.id],
              // First time with an exercise: the 3D guide. After that, setup.
              onTap: () =>
                  open(best[spec.id] == null ? GuideScreen(spec: spec) : SetupScreen(spec: spec)),
            ),
            const SizedBox(height: Space.s),
          ],
        ],
      ),
    ),
  );
}

class _CameraExerciseRow extends StatelessWidget {
  const _CameraExerciseRow({required this.spec, required this.best, required this.onTap});

  final ExerciseSpec spec;
  final int? best;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      onTap: onTap,
      radius: Radii.inner + 4,
      padding: const EdgeInsets.fromLTRB(Space.m, Space.m, Space.l, Space.m),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(color: Palette.chalk, shape: BoxShape.circle),
            child: Icon(
              spec.equipment == Equipment.dumbbells
                  ? Icons.fitness_center_rounded
                  : Icons.accessibility_new_rounded,
              color: Palette.slate,
              size: 20,
            ),
          ),
          const SizedBox(width: Space.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(spec.name, style: AppType.bodyStrong),
                Text(spec.muscles, style: AppType.small.copyWith(fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: Space.s),
          if (best == null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: 5),
              decoration: BoxDecoration(
                color: Palette.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(Radii.control),
              ),
              child: Text('New', style: AppType.small.copyWith(color: Palette.accent)),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('$best', style: AppType.figure),
                Text('best set', style: AppType.small.copyWith(fontSize: 11)),
              ],
            ),
        ],
      ),
    );
  }
}
