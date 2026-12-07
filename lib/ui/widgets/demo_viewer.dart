import 'package:flutter/material.dart';

import '../../engine/exercise.dart';
import '../../engine/mannequin.dart';
import '../../engine/pose.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'mannequin_stage.dart';

/// A 3D figure doing an exercise on a loop, with the how-to steps under it.
/// The step matching the current part of the movement is marked; tapping a
/// step pauses the figure there. Drag sideways to turn the figure.
class DemoViewer extends StatefulWidget {
  const DemoViewer({
    super.key,
    required this.name,
    required this.motion,
    required this.joints,
    required this.steps,
  });

  final String name;
  final DemoMotion motion;
  final (Limb, Limb, Limb) joints;
  final List<HowToStep> steps;

  @override
  State<DemoViewer> createState() => _DemoViewerState();
}

class _DemoViewerState extends State<DemoViewer> with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4500),
  )..addListener(_tick);

  late double _yaw = switch (widget.motion.contact) {
    Contact.handsAndFeet => -1.15,
    Contact.hang => -0.45,
    Contact.feet => -0.6,
    Contact.bench || Contact.seated => -1.1,
  };
  late final _highlight = MannequinHighlight(widget.joints);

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

  /// The current step is the first one for the current phase. Setup steps
  /// that share the start phase are all marked while the figure is at rest.
  bool _isCurrent(int i) {
    final steps = widget.steps;
    if (steps[i].phase != _phase) return false;
    if (_phase == DemoPhase.start) return true;
    return steps.indexWhere((s) => s.phase == _phase) == i;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _stage(),
        const SizedBox(height: Space.xl),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: Text('How to do it', style: AppType.heading),
        ),
        const SizedBox(height: Space.s),
        for (var i = 0; i < widget.steps.length; i++)
          _StepRow(
            number: i + 1,
            step: widget.steps[i],
            current: _isCurrent(i),
            onTap: () => _showStep(widget.steps[i]),
          ),
      ],
    );
  }

  Widget _stage() {
    return Semantics(
      label: '3D figure demonstrating the ${widget.name.toLowerCase()}. Drag sideways to turn it.',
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
                        motion: widget.motion,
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
