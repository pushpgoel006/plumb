import 'package:flutter/material.dart';

import '../../ai/ai_settings.dart';
import '../../ai/coach_ai.dart' show CoachUnavailable;
import '../../ai/voice.dart';
import 'voice_sheet.dart';
import 'package:intl/intl.dart';

import '../../data/workout_store.dart';
import '../../engine/exercises.dart' as camera;
import '../../gym/gym_catalog.dart';
import '../../gym/set_fields.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../screens/exercise_detail_screen.dart';
import '../screens/setup_screen.dart';
import '../../engine/lift_demos.dart';
import '../screens/lift_guide_screen.dart';
import 'exercise_icon.dart';
import 'sets_editor.dart';

/// Bottom sheet for logging one exercise. Weights and reps are optional:
/// tapping Next with nothing filled in logs just the exercise.
///
/// Returns the new entry's id, or null when nothing was logged. With
/// [editing], changes that entry's sets instead and returns its id.
Future<int?> showLogSheet(
  BuildContext context,
  WorkoutStore store,
  GymExercise exercise, {
  LogEntry? editing,
  DateTime? at,
}) async {
  final last = editing == null ? await store.lastLogEntry(exercise.id) : null;
  if (!context.mounted) return null;
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Palette.chalk,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
    ),
    builder: (_) =>
        _LogSheet(store: store, exercise: exercise, last: last, editing: editing, at: at),
  );
}

class _LogSheet extends StatefulWidget {
  const _LogSheet({
    required this.store,
    required this.exercise,
    required this.last,
    this.editing,
    this.at,
  });

  /// When the exercise is logged; now when null (a past day passes midday).
  final DateTime? at;
  final WorkoutStore store;
  final GymExercise exercise;
  final LogEntry? last;
  final LogEntry? editing;

  @override
  State<_LogSheet> createState() => _LogSheetState();
}

class _LogSheetState extends State<_LogSheet> {
  late final _sets = SetsEditorController(
    initial: widget.editing?.sets ?? const [],
    fields: setFieldsFor(widget.exercise),
  );
  bool _saving = false;

  @override
  void dispose() {
    _sets.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final sets = _sets.sets;
    final editing = widget.editing;
    final int id;
    if (editing != null) {
      await widget.store.updateLogEntry(editing.id, sets);
      id = editing.id;
    } else {
      id = await widget.store.addLogEntry(widget.exercise.id, widget.at ?? DateTime.now(), sets);
    }
    if (mounted) Navigator.of(context).pop(id);
  }

  /// Fills the sets from speech: "80 for 8, then 70 for 10, drop to 50 for 12".
  Future<void> _voice() async {
    final said = await listenForText(
      context,
      example: '"80 for 8, then 70 for 10, drop to 50 for 12"',
    );
    if (said == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final sets = await parseSpokenSets(said, widget.exercise);
      if (!mounted) return;
      if (sets.isEmpty) {
        messenger.showSnackBar(SnackBar(content: Text('Heard "$said" but found no sets in it.')));
        return;
      }
      _sets.fillFrom(sets);
      messenger.showSnackBar(SnackBar(content: Text('Heard "$said". Check the sets, then save.')));
    } on CoachUnavailable catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ex = widget.exercise;
    final last = widget.last;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.m, Space.gutter, Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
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
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ExerciseIcon(ex, size: 52),
                const SizedBox(width: Space.m),
                Expanded(
                  child: Text(
                    widget.editing == null ? ex.name : 'Edit ${ex.name.toLowerCase()}',
                    style: AppType.title,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Text('${ex.equipment.label}. ${ex.musclesText}', style: AppType.small),
            if (demoFor(ex.id) != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute<void>(builder: (_) => LiftGuideScreen(exercise: ex))),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: Space.s),
                  ),
                  icon: const Icon(Icons.threed_rotation),
                  label: const Text('Watch how to do it'),
                ),
              ),
            if (last != null) ...[
              const SizedBox(height: Space.m),
              Material(
                color: Palette.surface,
                borderRadius: BorderRadius.circular(Radii.inner),
                child: InkWell(
                  borderRadius: BorderRadius.circular(Radii.inner),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ExerciseDetailScreen(exercise: widget.exercise),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Space.m, Space.s, Space.s, Space.s),
                    child: Row(
                      children: [
                        Icon(Icons.history_rounded, size: 18, color: Palette.graphite),
                        const SizedBox(width: Space.s),
                        Expanded(
                          child: Text(
                            'Last time, ${DateFormat('d MMM').format(last.loggedAt)}: '
                            '${last.summary}',
                            style: AppType.small.copyWith(color: Palette.slate),
                          ),
                        ),
                        const SizedBox(width: Space.s),
                        Text(
                          'Progress',
                          style: AppType.small.copyWith(
                            color: Palette.accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: Palette.accent, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: Space.l),
            if (groqKey.value != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _voice,
                  icon: const Icon(Icons.mic_none_rounded, size: 20),
                  label: const Text('Say your sets'),
                ),
              )
            else
              const SizedBox(height: Space.s),
            SetsEditor(controller: _sets, hints: last?.sets ?? const [], exercise: ex),
            const SizedBox(height: Space.s),
            if (widget.editing == null)
              Text(
                '${_optionalLine(setFieldsFor(ex))} Tap Next to log just the exercise.',
                style: AppType.small,
              ),
            const SizedBox(height: Space.l),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(widget.editing == null ? 'Next' : 'Save changes'),
            ),
            if (ex.cameraTracked && widget.editing == null) ...[
              const SizedBox(height: Space.s),
              Center(
                child: TextButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SetupScreen(spec: camera.exerciseById(ex.id)),
                      ),
                    );
                  },
                  icon: const Icon(Icons.videocam_outlined),
                  label: const Text('Count reps with the camera instead'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// "Weight and reps are optional.", "Time and distance are optional.",
/// "Reps are optional."
String _optionalLine(List<SetField> fields) {
  String name(SetField f) => switch (f) {
    SetField.weight => 'weight',
    SetField.reps => 'reps',
    SetField.minutes || SetField.seconds => 'time',
    SetField.km || SetField.meters => 'distance',
  };
  final names = fields.map(name).toList();
  final text = names.join(' and ');
  final plural = names.length > 1 || names.first == 'reps';
  return '${text[0].toUpperCase()}${text.substring(1)} ${plural ? 'are' : 'is'} optional.';
}
