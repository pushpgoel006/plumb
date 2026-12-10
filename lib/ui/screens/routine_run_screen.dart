import 'dart:async';

import 'package:flutter/material.dart';

import '../../ai/ai_settings.dart';
import '../../ai/coach_ai.dart' show CoachUnavailable;
import '../../ai/workout_recap.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../app.dart';
import '../../data/routines.dart';
import '../../data/workout_store.dart';
import '../../gym/set_fields.dart';
import '../../gym/day_classifier.dart';
import '../../gym/gym_catalog.dart';
import '../../gym/overload.dart';
import '../../gym/strength.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../engine/exercise.dart';
import '../../engine/exercises.dart';
import '../widgets/pr_celebration.dart';
import '../widgets/rest_timer.dart';
import 'live_screen.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../widgets/sets_editor.dart';
import '../widgets/soft_card.dart';

enum _StepState { pending, done, skipped }

/// Runs a routine as a workout: one exercise at a time, pre-filled with the
/// routine's targets, then a summary. Pops true when anything was logged.
class RoutineRunScreen extends StatefulWidget {
  const RoutineRunScreen({super.key, required this.routine});

  final Routine routine;

  @override
  State<RoutineRunScreen> createState() => _RoutineRunScreenState();
}

class _RoutineRunScreenState extends State<RoutineRunScreen> {
  late final List<GymExercise> _exercises = [
    for (final it in widget.routine.items) ?gymExerciseById(it.exerciseId),
  ];
  late final List<RoutineItem> _items = [
    for (final it in widget.routine.items)
      if (gymExerciseById(it.exerciseId) != null) it,
  ];
  late final _states = List.filled(_items.length, _StepState.pending);
  final _logged = <int, LogEntry>{};
  final _last = <String, LogEntry?>{};
  final _started = DateTime.now();
  int _records = 0;

  /// The coach's short review, written when the workout finishes (with Groq).
  Future<String>? _recap;

  int? _workoutId;
  int _step = 0;
  bool _finished = false;
  bool _saving = false;
  late SetsEditorController _sets;
  Timer? _clock;
  final _rest = RestTimer();

  /// Camera sets counted for each step, linked to its entry when logged.
  final _cameraSets = <int, List<int>>{};

  @override
  void initState() {
    super.initState();
    _sets = SetsEditorController(initial: _plannedFor(0), fields: _fieldsFor(0));
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_finished) setState(() {});
    });
    // The rest timer and the counter need the screen on.
    WakelockPlus.enable();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_workoutId == null) _begin();
  }

  Future<void> _begin() async {
    final store = AppScope.storeOf(context);
    _workoutId = -1; // reserve, so this runs once
    final id = await store.startWorkout(routineId: widget.routine.id);
    for (final ex in _exercises) {
      _last[ex.id] = await store.lastLogEntry(ex.id);
    }
    if (!mounted) return;
    setState(() => _workoutId = id);
    // Now that last times are known, fill the first exercise with its target.
    _goTo(_step);
  }

  @override
  void dispose() {
    _clock?.cancel();
    _rest.dispose();
    WakelockPlus.disable();
    _sets.dispose();
    super.dispose();
  }

  /// Progressive overload from last time, when there was a last time.
  OverloadTarget? _targetFor(int i) {
    if (i >= _items.length) return null;
    final last = _last[_exercises[i].id];
    return last == null ? null : nextTarget(_exercises[i], last.sets, item: _items[i]);
  }

  /// The sets to start from: the overload target, else the routine's targets.
  List<LogSet> _plannedFor(int i) {
    if (i >= _items.length) return const [];
    final target = _targetFor(i);
    if (target != null) return target.plannedSets;
    final it = _items[i];
    return it.targetSets == null && it.targetReps == null && it.targetWeightKg == null
        ? const []
        : it.plannedSets;
  }

  List<SetField> _fieldsFor(int i) =>
      i < _exercises.length ? setFieldsFor(_exercises[i]) : const [SetField.weight, SetField.reps];

  void _goTo(int i) {
    final old = _sets;
    _sets = SetsEditorController(initial: _plannedFor(i), fields: _fieldsFor(i));
    setState(() => _step = i);
    // The old editor is still on screen until this frame finishes.
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  /// Next step not yet done or skipped, after [from]; wraps round once.
  int? _nextPending(int from) {
    for (var k = 1; k <= _items.length; k++) {
      final i = (from + k) % _items.length;
      if (_states[i] == _StepState.pending) return i;
    }
    return null;
  }

  Future<void> _logAndNext() async {
    final id = _workoutId;
    if (_saving || id == null || id < 0) return;
    setState(() => _saving = true);
    final store = AppScope.storeOf(context);
    final ex = _exercises[_step];
    final entryId = await store.addLogEntry(ex.id, DateTime.now(), _sets.sets, workoutId: id);
    for (final setId in _cameraSets[_step] ?? const <int>[]) {
      await store.linkCameraSet(setId, entryId);
    }
    final all = await store.logEntries(exerciseId: ex.id);
    _logged[_step] = all.firstWhere((e) => e.id == entryId);
    _states[_step] = _StepState.done;
    final records = recordsFromNewEntry(all, entryId);
    _records += records.length;
    if (!mounted) return;
    setState(() => _saving = false);
    if (records.isNotEmpty) await showPrCelebration(context, ex, records);
    _advance();
  }

  /// Counts a set with the camera; its reps go into the next set not done.
  Future<void> _countWithCamera(ExerciseSpec spec) async {
    _rest.stop();
    final result = await Navigator.of(context).push<CameraSetResult>(
      MaterialPageRoute(builder: (_) => LiveScreen(spec: spec, forRoutine: true)),
    );
    if (result == null || !mounted) return;
    (_cameraSets[_step] ??= []).add(result.setId);
    _sets.recordReps(result.fullReps);
    _rest.start();
  }

  void _skip() {
    _states[_step] = _StepState.skipped;
    _advance();
  }

  void _advance() {
    _rest.stop();
    final next = _nextPending(_step);
    if (next == null) {
      _finish();
    } else {
      _goTo(next);
    }
  }

  Future<void> _finish() async {
    final store = AppScope.storeOf(context);
    final id = _workoutId;
    if (id != null && id > 0) {
      if (_logged.isEmpty) {
        await store.discardEmptyWorkout(id);
      } else {
        await store.finishWorkout(id);
        if (groqKey.value != null) {
          _recap = writeWorkoutRecap(
            [
              for (var i = 0; i < _items.length; i++)
                if (_logged[i] case final LogEntry e)
                  (exercise: _exercises[i], today: e, before: _last[_exercises[i].id]),
            ],
            records: _records,
            minutes: DateTime.now().difference(_started).inMinutes,
          );
        }
      }
    }
    if (mounted) setState(() => _finished = true);
  }

  /// Leaving mid-workout: finish now with what's logged, or keep going.
  Future<void> _confirmLeave() async {
    if (_finished) {
      Navigator.of(context).pop(_logged.isNotEmpty);
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Finish this workout?'),
        content: Text(
          _logged.isEmpty
              ? 'Nothing is logged yet, so the workout won\'t be saved.'
              : '${_logged.length} of ${_items.length} exercises are logged and stay saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep going'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Finish now'),
          ),
        ],
      ),
    );
    if (leave != true || !mounted) return;
    await _finish();
    if (mounted) Navigator.of(context).pop(_logged.isNotEmpty);
  }

  String get _elapsed {
    final d = DateTime.now().difference(_started);
    final m = d.inMinutes, s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: _confirmLeave,
            tooltip: _finished ? 'Done' : 'Finish workout',
            icon: Icon(_finished ? Icons.arrow_back_rounded : Icons.close_rounded),
          ),
          title: Text(widget.routine.name),
          actions: [
            if (!_finished)
              Padding(
                padding: const EdgeInsets.only(right: Space.gutter),
                child: Center(
                  child: Row(
                    children: [
                      Icon(Icons.timer_outlined, size: 18, color: Palette.graphite),
                      const SizedBox(width: 4),
                      Text(_elapsed, style: AppType.bodyStrong),
                    ],
                  ),
                ),
              ),
          ],
        ),
        body: _items.isEmpty
            ? Center(child: Text('This routine has no exercises.', style: AppType.body))
            : _finished
            ? _summary()
            : _stepView(),
      ),
    );
  }

  Widget _stepView() {
    final ex = _exercises[_step];
    final item = _items[_step];
    final last = _last[ex.id];
    final remaining = [
      for (var i = 0; i < _items.length; i++)
        if (i != _step && _states[i] == _StepState.pending) i,
    ];
    final isLast = remaining.isEmpty;
    final spec = ex.cameraTracked ? exercises.where((s) => s.id == ex.id).firstOrNull : null;
    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.s, Space.gutter, Space.huge),
          children: [
            _ProgressBar(states: _states, current: _step),
            const SizedBox(height: Space.l),
            Text('Exercise ${_step + 1} of ${_items.length}', style: AppType.small),
            Text(ex.name, style: AppType.display.copyWith(fontSize: 32)),
            const SizedBox(height: Space.xs),
            Text(ex.musclesText, style: AppType.small),
            const SizedBox(height: Space.m),
            Wrap(
              spacing: Space.s,
              runSpacing: Space.s,
              children: [
                if (_targetFor(_step) case final o?)
                  _Pill(
                    icon: o.increased ? Icons.trending_up_rounded : Icons.flag_outlined,
                    text: o.reason,
                  )
                else if (item.targetText case final t?)
                  _Pill(icon: Icons.flag_outlined, text: 'Target $t'),
                if (last != null)
                  _Pill(
                    icon: Icons.history_rounded,
                    text: 'Last time ${DateFormat('d MMM').format(last.loggedAt)}: ${last.summary}',
                  ),
              ],
            ),
            if (spec != null) ...[
              const SizedBox(height: Space.m),
              OutlinedButton.icon(
                onPressed: () => _countWithCamera(spec),
                icon: const Icon(Icons.videocam_outlined),
                label: const Text('Count a set with the camera'),
              ),
            ],
            const SizedBox(height: Space.xl),
            SetsEditor(
              key: ValueKey(_step),
              controller: _sets,
              hints: last?.sets ?? const [],
              exercise: ex,
              onSetDone: (_) => _rest.start(),
            ),
            const SizedBox(height: Space.l),
            FilledButton(
              onPressed: _saving || (_workoutId ?? -1) < 0 ? null : _logAndNext,
              child: Text(isLast ? 'Log and finish' : 'Log and next'),
            ),
            TextButton(onPressed: _saving ? null : _skip, child: const Text('Skip this exercise')),
            if (remaining.isNotEmpty) ...[
              const SizedBox(height: Space.l),
              Text('Up next', style: AppType.heading),
              const SizedBox(height: Space.s),
              for (final i in remaining)
                InkWell(
                  borderRadius: BorderRadius.circular(Radii.inner),
                  onTap: () => _goTo(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.s, horizontal: Space.xs),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: Palette.inset, shape: BoxShape.circle),
                          child: Text(
                            '${i + 1}',
                            style: AppType.small.copyWith(color: Palette.slate),
                          ),
                        ),
                        const SizedBox(width: Space.m),
                        Expanded(child: Text(_exercises[i].name, style: AppType.body)),
                        if (_items[i].targetText case final t?)
                          Text(t, style: AppType.small.copyWith(fontSize: 12)),
                      ],
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 80),
          ],
        ),
        Positioned(left: 0, right: 0, bottom: 0, child: RestTimerBar(timer: _rest)),
      ],
    );
  }

  Widget _summary() {
    final done = [
      for (var i = 0; i < _items.length; i++)
        if (_logged[i] case final LogEntry e) (_exercises[i], e),
    ];
    final focus = classifyDay([for (final d in done) d.$1]);
    final minutes = DateTime.now().difference(_started).inMinutes;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.l, Space.gutter, Space.huge),
      children: [
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: Palette.accent, shape: BoxShape.circle),
            child: Icon(Icons.check_rounded, color: Palette.onAccent, size: 40),
          ),
        ),
        const SizedBox(height: Space.l),
        Text(
          done.isEmpty ? 'Workout not saved' : 'Workout done',
          textAlign: TextAlign.center,
          style: AppType.display.copyWith(fontSize: 34),
        ),
        if (done.isNotEmpty) Text(focus.label, textAlign: TextAlign.center, style: AppType.heading),
        const SizedBox(height: Space.xl),
        if (done.isNotEmpty)
          SoftCard(
            child: Row(
              children: [
                _Stat(label: 'Time', value: '${minutes < 1 ? '<1' : minutes} min'),
                _Stat(label: 'Exercises', value: '${done.length} of ${_items.length}'),
                _Stat(label: 'Records', value: '$_records'),
              ],
            ),
          ),
        if (_recap != null) ...[
          const SizedBox(height: Space.m),
          SoftCard(
            child: FutureBuilder<String>(
              future: _recap,
              builder: (context, snap) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded, size: 18, color: Palette.accent2),
                      const SizedBox(width: Space.s),
                      Text('Coach’s take', style: AppType.bodyStrong),
                    ],
                  ),
                  const SizedBox(height: Space.s),
                  Text(
                    snap.hasData
                        ? snap.data!
                        : snap.hasError
                        ? (snap.error is CoachUnavailable
                              ? (snap.error! as CoachUnavailable).message
                              : 'The recap couldn’t be written this time.')
                        : 'Looking at today against last time…',
                    style: AppType.body,
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: Space.l),
        for (final (ex, entry) in done)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.s),
            child: SoftCard(
              radius: Radii.inner,
              padding: const EdgeInsets.all(Space.l),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(ex.name, style: AppType.bodyStrong),
                  Text(entry.summary, style: AppType.small),
                ],
              ),
            ),
          ),
        const SizedBox(height: Space.l),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(done.isNotEmpty),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.states, required this.current});
  final List<_StepState> states;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label:
          '${states.where((s) => s == _StepState.done).length} of ${states.length} exercises done',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < states.length; i++)
            Expanded(
              child: AnimatedContainer(
                duration: Motion.quick,
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
                  color: switch (states[i]) {
                    _StepState.done => Palette.accent,
                    _StepState.skipped => Palette.rule,
                    _StepState.pending => i == current ? Palette.slate : Palette.inset,
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: 6),
    decoration: BoxDecoration(
      color: Palette.surface,
      borderRadius: BorderRadius.circular(Radii.inner),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: Palette.graphite),
        const SizedBox(width: 6),
        Flexible(
          child: Text(text, style: AppType.small.copyWith(color: Palette.slate)),
        ),
      ],
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(value, style: AppType.figure),
        Text(label, style: AppType.small.copyWith(fontSize: 12)),
      ],
    ),
  );
}
