import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../app.dart';
import '../../data/workout_store.dart';
import '../../engine/exercise.dart';
import '../../engine/exercises.dart';
import '../../engine/fatigue.dart';
import '../../engine/pose.dart';
import '../../engine/rep_counter.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../vision/pose_camera_view.dart';
import '../widgets/angle_dial.dart';
import 'summary_screen.dart';

/// What a camera set counted, handed back to a routine.
class CameraSetResult {
  const CameraSetResult({required this.setId, required this.exerciseId, required this.fullReps});
  final int setId;
  final String exerciseId;
  final int fullReps;
}

/// The set itself: camera, skeleton, rep count, angle dial, spoken cues.
///
/// Without a [spec] the screen starts in auto-detect mode: the user just
/// starts moving and the exercise is worked out from the first reps.
class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key, this.spec, this.forRoutine = false});

  final ExerciseSpec? spec;

  /// Counting a set inside a routine: the set is saved, then the screen
  /// closes with a [CameraSetResult] so the routine can log it, instead of
  /// logging it here and showing the summary.
  final bool forRoutine;

  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> {
  late RepCounter? _counter = widget.spec == null ? null : RepCounter(widget.spec!);
  late final ExerciseDetector? _detector = widget.spec == null ? ExerciseDetector(exercises) : null;
  late FatigueMonitor? _fatigue = widget.spec == null ? null : FatigueMonitor(widget.spec!);
  late Set<Joint> _highlight = widget.spec == null ? const {} : _highlightJoints(widget.spec!);

  ExerciseSpec? get _spec => _counter?.spec;
  final _tts = FlutterTts();
  final _startedAt = DateTime.now();
  final _clock = Stopwatch()..start();

  bool _front = true;
  bool _bodyFound = false;
  bool _visible = false;
  double? _angle;
  String? _cue;
  Timer? _cueTimer;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _tts.setSpeechRate(0.55);
    // Queue cues after the rep count instead of cutting it off (Android only).
    if (Platform.isAndroid) _tts.setQueueMode(1);
  }

  @override
  void dispose() {
    _cueTimer?.cancel();
    _tts.stop();
    WakelockPlus.disable();
    super.dispose();
  }

  static Set<Joint> _highlightJoints(ExerciseSpec spec) {
    final (a, b, c) = spec.angleJoints;
    return {
      for (final side in Side.values)
        for (final l in [a, b, c]) jointFor(l, side),
    };
  }

  void _onPose(PoseFrame? frame) {
    if (frame == null) {
      setState(() {
        _bodyFound = false;
        _visible = false;
        _angle = null;
      });
      return;
    }
    final counter = _counter;
    if (counter == null) {
      _detect(frame);
      return;
    }
    final update = counter.update(frame);
    final done = update.completed;
    if (done != null) {
      HapticFeedback.selectionClick();
      _tts.speak(done.full ? '${counter.fullReps}' : 'short');
      final warning = _fatigue?.add(done);
      if (warning != null) {
        HapticFeedback.heavyImpact();
        _showCue(warning);
      }
    }
    final cue = update.cue;
    if (cue != null) _showCue(cue.cue);
    setState(() {
      _bodyFound = true;
      _visible = update.visible;
      _angle = update.angle;
    });
  }

  /// Auto-detect mode: every exercise's counter watches until one wins.
  void _detect(PoseFrame frame) {
    final found = _detector!.update(frame);
    if (found == null) {
      setState(() {
        _bodyFound = true;
        _visible = true;
        _angle = null;
      });
      return;
    }
    final fatigue = FatigueMonitor(found.spec);
    for (final r in found.reps) {
      fatigue.add(r);
    }
    HapticFeedback.mediumImpact();
    _tts.speak('${found.spec.plural}. ${found.fullReps}');
    setState(() {
      _counter = found;
      _fatigue = fatigue;
      _highlight = _highlightJoints(found.spec);
      _bodyFound = true;
    });
  }

  void _showCue(String text) {
    _tts.speak(text);
    _cueTimer?.cancel();
    _cueTimer = Timer(Motion.cueHold, () {
      if (mounted) setState(() => _cue = null);
    });
    setState(() => _cue = text);
  }

  String? get _status {
    if (_cue != null) return _cue;
    if (!_bodyFound) return 'Step back until your whole body is in view';
    final counter = _counter;
    if (counter == null) {
      final guess = _detector!.leading;
      return guess == null
          ? 'Start your exercise. The app will work out which one.'
          : 'Looks like ${guess.plural.toLowerCase()}. Keep going.';
    }
    if (!_visible) return 'Turn so the camera sees your side clearly';
    if (counter.phase == RepPhase.waiting) return counter.spec.positionCue;
    return null;
  }

  Future<void> _finish() async {
    if (_saving) return;
    setState(() => _saving = true);
    final spec = _spec;
    final reps = List<RepRecord>.of(_counter?.reps ?? const []);
    final store = AppScope.storeOf(context);
    final navigator = Navigator.of(context);
    if (spec == null || reps.isEmpty) {
      navigator.pop();
      return;
    }
    final set = SavedSet.fromReps(
      exerciseId: spec.id,
      startedAt: _startedAt,
      duration: _clock.elapsed,
      reps: reps,
      fatigueWarned: _fatigue?.warned ?? false,
    );
    final setId = await store.saveSet(set, reps);
    if (widget.forRoutine) {
      navigator.pop(CameraSetResult(setId: setId, exerciseId: spec.id, fullReps: set.fullReps));
      return;
    }
    // Into the gym log, as a set of reps on that exercise.
    await store.logCameraSet(setId, spec.id, _startedAt, LogSet(reps: set.fullReps));
    navigator.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => SummaryScreen(spec: spec, set: set, reps: reps),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Palette.slate,
        body: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PoseCameraView(onPose: _onPose, useFrontCamera: _front, highlight: _highlight),
                  SafeArea(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _TopBar(
                          title: _spec?.name ?? 'Finding your exercise',
                          onClose: () => Navigator.of(context).pop(),
                          onFlip: () => setState(() => _front = !_front),
                        ),
                        AnimatedSwitcher(
                          duration: Motion.quick,
                          child: status == null
                              ? const SizedBox.shrink()
                              : _CueBanner(
                                  key: ValueKey(status),
                                  text: status,
                                  isFault: status == _cue,
                                ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _ControlPanel(
              spec: _spec,
              full: _counter?.fullReps ?? 0,
              short: _counter?.shortReps ?? 0,
              angle: _angle,
              saving: _saving,
              onFinish: _finish,
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.onClose, required this.onFlip});

  final String title;
  final VoidCallback onClose;
  final VoidCallback onFlip;

  @override
  Widget build(BuildContext context) {
    const iconStyle = ButtonStyle(
      backgroundColor: WidgetStatePropertyAll(Palette.slate),
      foregroundColor: WidgetStatePropertyAll(Palette.chalk),
    );
    return Padding(
      padding: const EdgeInsets.all(Space.s),
      child: Row(
        children: [
          IconButton(
            onPressed: onClose,
            icon: const Icon(Icons.close),
            tooltip: 'Leave without saving',
            style: iconStyle,
          ),
          const SizedBox(width: Space.s),
          Expanded(
            child: Text(title, style: AppType.heading.copyWith(color: Palette.chalk)),
          ),
          IconButton(
            onPressed: onFlip,
            icon: const Icon(Icons.cameraswitch_outlined),
            tooltip: 'Switch camera',
            style: iconStyle,
          ),
        ],
      ),
    );
  }
}

class _CueBanner extends StatelessWidget {
  const _CueBanner({super.key, required this.text, required this.isFault});

  final String text;
  final bool isFault;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.l),
      child: Semantics(
        liveRegion: true,
        child: Container(
          decoration: BoxDecoration(
            color: Palette.chalk,
            borderRadius: BorderRadius.circular(Radii.control),
            border: Border(
              left: BorderSide(color: isFault ? Palette.fault : Palette.graphite, width: 6),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.l, Space.m),
          child: Text(text, style: AppType.bodyStrong),
        ),
      ),
    );
  }
}

class _ControlPanel extends StatelessWidget {
  const _ControlPanel({
    required this.spec,
    required this.full,
    required this.short,
    required this.angle,
    required this.saving,
    required this.onFinish,
  });

  /// Null while auto-detect is still working out the exercise.
  final ExerciseSpec? spec;
  final int full;
  final int short;
  final double? angle;
  final bool saving;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Palette.slate,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.l, Space.gutter, Space.l),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      label: '$full reps, $short short',
                      excludeSemantics: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('$full', style: AppType.counter.copyWith(color: Palette.chalk)),
                          const SizedBox(height: Space.s),
                          Text(
                            short == 0 ? 'reps' : 'reps, $short short',
                            style: AppType.body.copyWith(color: Palette.rule),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (spec case final spec?)
                    AngleDial(
                      angle: angle,
                      start: spec.startAngle,
                      target: spec.targetAngle,
                      label: spec.angleLabel,
                    )
                  else
                    const SizedBox(
                      width: 96,
                      height: 96,
                      child: Center(
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: CircularProgressIndicator(color: Palette.accent, strokeWidth: 3),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Space.l),
              FilledButton(
                onPressed: saving ? null : onFinish,
                child: Text(full + short == 0 ? 'Leave' : 'Finish set'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
