import 'package:flutter/material.dart';

import '../../engine/lift_demos.dart';
import '../../gym/gym_catalog.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/demo_viewer.dart';

/// "Watch how to do it" for a gym lift: the 3D figure doing it, with the
/// steps underneath.
class LiftGuideScreen extends StatelessWidget {
  const LiftGuideScreen({super.key, required this.exercise});

  final GymExercise exercise;

  @override
  Widget build(BuildContext context) {
    final demo = demoFor(exercise.id)!;
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(exercise.name, style: AppType.display),
                const SizedBox(height: Space.s),
                Text('${exercise.equipment.label}. ${exercise.musclesText}', style: AppType.small),
              ],
            ),
          ),
          const SizedBox(height: Space.xl),
          DemoViewer(
            name: exercise.name,
            motion: demo.motion,
            joints: demo.joints,
            steps: demo.steps,
          ),
          const SizedBox(height: Space.xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Got it'),
            ),
          ),
        ],
      ),
    );
  }
}
