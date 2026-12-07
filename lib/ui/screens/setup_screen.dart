import 'package:flutter/material.dart';

import '../../engine/exercise.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/placement_diagram.dart';
import 'guide_screen.dart';
import 'live_screen.dart';

/// Where to put the phone. The steps are numbered because they are done in order.
class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key, required this.spec});

  final ExerciseSpec spec;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.s, Space.gutter, Space.xxl),
        children: [
          Text(spec.name, style: AppType.display),
          const SizedBox(height: Space.s),
          Text(spec.countRule, style: AppType.body),
          const SizedBox(height: Space.s),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => GuideScreen(spec: spec, fromSetup: true)),
              ),
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: Space.s)),
              icon: const Icon(Icons.threed_rotation),
              label: const Text('Watch how to do it'),
            ),
          ),
          const SizedBox(height: Space.xl),
          PlacementDiagram(spec: spec),
          const SizedBox(height: Space.xxl),
          for (var i = 0; i < spec.setupSteps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.l),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: Space.xxl,
                    child: Text('${i + 1}', style: AppType.title.copyWith(height: 0.95)),
                  ),
                  Expanded(child: Text(spec.setupSteps[i], style: AppType.body)),
                ],
              ),
            ),
          const SizedBox(height: Space.xl),
          FilledButton(
            onPressed: () => Navigator.of(
              context,
            ).pushReplacement(MaterialPageRoute<void>(builder: (_) => LiveScreen(spec: spec))),
            child: const Text('Start counting'),
          ),
        ],
      ),
    );
  }
}
