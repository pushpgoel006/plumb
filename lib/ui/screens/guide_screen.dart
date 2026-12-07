import 'package:flutter/material.dart';

import '../../engine/exercise.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/demo_viewer.dart';
import 'setup_screen.dart';

/// First-time guide: a 3D figure doing the exercise, with the steps listed
/// underneath. The step matching the current part of the movement is marked;
/// tapping a step pauses the figure there.
class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key, required this.spec, this.fromSetup = false});

  final ExerciseSpec spec;

  /// True when opened from the setup screen, so the button goes back there.
  final bool fromSetup;

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  void _continue() {
    final nav = Navigator.of(context);
    if (widget.fromSetup) {
      nav.pop();
    } else {
      nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => SetupScreen(spec: widget.spec)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final spec = widget.spec;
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
                Text(spec.name, style: AppType.display),
                const SizedBox(height: Space.s),
                Text(
                  '${spec.equipment.label}. Works the ${spec.muscles.toLowerCase()}.',
                  style: AppType.small,
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.xl),
          DemoViewer(
            name: spec.name,
            motion: spec.demo,
            joints: spec.angleJoints,
            steps: spec.howTo,
          ),
          const SizedBox(height: Space.xxl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('What the camera checks', style: AppType.heading),
                const SizedBox(height: Space.s),
                Text(spec.countRule, style: AppType.body),
                const SizedBox(height: Space.m),
                Text('It will tell you to:', style: AppType.small),
                const SizedBox(height: Space.xs),
                for (final f in [for (final r in spec.rules) r.fault, ?spec.tempoFault])
                  Padding(
                    padding: const EdgeInsets.only(top: Space.s),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.only(top: 9, right: Space.m),
                          color: Palette.fault,
                        ),
                        Expanded(child: Text(f.cue, style: AppType.body)),
                      ],
                    ),
                  ),
                const SizedBox(height: Space.xxl),
                FilledButton(
                  onPressed: _continue,
                  child: Text(widget.fromSetup ? 'Back to camera setup' : 'Set up the camera'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
