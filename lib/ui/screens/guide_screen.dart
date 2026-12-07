import 'package:flutter/material.dart';

import '../../engine/exercise.dart';
import '../../engine/mannequin.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/mannequin_stage.dart';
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

class _GuideScreenState extends State<GuideScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4500),
  )..addListener(_tick);

  late double _yaw = switch (widget.spec.demo.contact) {
    Contact.handsAndFeet => -1.15,
    Contact.hang => -0.45,
    Contact.feet => -0.6,
  };
  late final _highlight = MannequinHighlight(widget.spec.angleJoints);

  DemoPhase _phase = DemoPhase.start;
  bool _playing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (!reduceMotion && !_playing && _loop.value == 0) _play();
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  void _tick() {
    final (_, phase) = DemoMotion.at(_loop.value);
    if (phase != _phase) setState(() => _phase = phase);
  }

  void _play() {
    _loop.repeat();
    setState(() => _playing = true);
  }

  void _pause() {
    _loop.stop();
    setState(() => _playing = false);
  }

  void _showStep(HowToStep step) {
    _loop.stop();
    _loop.value = DemoMotion.middleOf(step.phase);
    setState(() {
      _playing = false;
      _phase = step.phase;
    });
  }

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
          _stage(spec),
          const SizedBox(height: Space.xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Text('How to do it', style: AppType.heading),
          ),
          const SizedBox(height: Space.s),
          for (var i = 0; i < spec.howTo.length; i++)
            _StepRow(
              number: i + 1,
              step: spec.howTo[i],
              current: _isCurrent(i),
              onTap: () => _showStep(spec.howTo[i]),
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

  /// The current step is the first one for the current phase. Setup steps
  /// that share the start phase are all marked while the figure is at rest.
  bool _isCurrent(int i) {
    final steps = widget.spec.howTo;
    if (steps[i].phase != _phase) return false;
    if (_phase == DemoPhase.start) return true;
    return steps.indexWhere((s) => s.phase == _phase) == i;
  }

  Widget _stage(ExerciseSpec spec) {
    return Semantics(
      label: '3D figure demonstrating the ${spec.name.toLowerCase()}. Drag sideways to turn it.',
      child: GestureDetector(
        onHorizontalDragUpdate: (d) => setState(() => _yaw -= d.delta.dx * 0.012),
        child: AspectRatio(
          aspectRatio: 1,
          child: ColoredBox(
            color: Palette.slate,
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _loop,
                    builder: (context, _) {
                      final (blend, _) = DemoMotion.at(_loop.value);
                      return MannequinStage(
                        motion: spec.demo,
                        blend: blend,
                        yaw: _yaw,
                        highlight: _highlight,
                      );
                    },
                  ),
                ),
                Positioned(
                  left: Space.l,
                  bottom: Space.m,
                  child: Text('Drag to turn', style: AppType.small.copyWith(color: Palette.rule)),
                ),
                Positioned(
                  right: Space.s,
                  top: Space.s,
                  child: IconButton(
                    onPressed: _playing ? _pause : _play,
                    tooltip: _playing ? 'Pause' : 'Play',
                    icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                    style: const ButtonStyle(
                      backgroundColor: WidgetStatePropertyAll(Palette.slateRaised),
                      foregroundColor: WidgetStatePropertyAll(Palette.chalk),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.number,
    required this.step,
    required this.current,
    required this.onTap,
  });

  final int number;
  final HowToStep step;
  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: current,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: Motion.quick,
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: current ? Palette.accent : Colors.transparent, width: 4),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(Space.gutter - 4, Space.m, Space.gutter, Space.m),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: Space.xxl,
                child: Text(
                  '$number',
                  style: AppType.title.copyWith(
                    height: 0.95,
                    color: current ? Palette.slate : Palette.graphite,
                  ),
                ),
              ),
              Expanded(child: Text(step.text, style: current ? AppType.bodyStrong : AppType.body)),
            ],
          ),
        ),
      ),
    );
  }
}
