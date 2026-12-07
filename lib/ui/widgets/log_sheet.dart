import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../data/workout_store.dart';
import '../../engine/exercises.dart' as camera;
import '../../gym/gym_catalog.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../screens/exercise_detail_screen.dart';
import '../screens/setup_screen.dart';

/// Bottom sheet for logging one exercise. Weights and reps are optional:
/// tapping Next with nothing filled in logs just the exercise.
///
/// Returns the new entry's id, or null when nothing was logged.
Future<int?> showLogSheet(BuildContext context, WorkoutStore store, GymExercise exercise) async {
  final last = await store.lastLogEntry(exercise.id);
  if (!context.mounted) return null;
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Palette.chalk,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
    ),
    builder: (_) => _LogSheet(store: store, exercise: exercise, last: last),
  );
}

class _SetFields {
  _SetFields({String weight = '', String reps = ''})
    : weight = TextEditingController(text: weight),
      reps = TextEditingController(text: reps);

  final TextEditingController weight;
  final TextEditingController reps;

  LogSet toSet() => LogSet(
    weightKg: double.tryParse(weight.text.trim().replaceAll(',', '.')),
    reps: int.tryParse(reps.text.trim()),
  );

  void dispose() {
    weight.dispose();
    reps.dispose();
  }
}

class _LogSheet extends StatefulWidget {
  const _LogSheet({required this.store, required this.exercise, required this.last});
  final WorkoutStore store;
  final GymExercise exercise;
  final LogEntry? last;

  @override
  State<_LogSheet> createState() => _LogSheetState();
}

class _LogSheetState extends State<_LogSheet> {
  final _sets = [_SetFields()];
  bool _saving = false;

  @override
  void dispose() {
    for (final s in _sets) {
      s.dispose();
    }
    super.dispose();
  }

  /// A new set starts with the previous set's numbers, the usual case in the gym.
  void _addSet() {
    final prev = _sets.last;
    setState(() => _sets.add(_SetFields(weight: prev.weight.text, reps: prev.reps.text)));
  }

  void _removeSet(int i) {
    setState(() => _sets.removeAt(i).dispose());
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final sets = [for (final s in _sets) s.toSet()]..removeWhere((s) => s.isEmpty);
    final id = await widget.store.addLogEntry(widget.exercise.id, DateTime.now(), sets);
    if (mounted) Navigator.of(context).pop(id);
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(ex.name, style: AppType.title)),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Text('${ex.equipment.label}. ${ex.musclesText}', style: AppType.small),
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
                        const Icon(Icons.history_rounded, size: 18, color: Palette.graphite),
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
                        const Icon(Icons.chevron_right_rounded, color: Palette.accent, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: Space.xl),
            Row(
              children: [
                const SizedBox(width: 36),
                Expanded(child: Text('Weight (kg)', style: AppType.small)),
                const SizedBox(width: Space.m),
                Expanded(child: Text('Reps', style: AppType.small)),
                const SizedBox(width: 40),
              ],
            ),
            const SizedBox(height: Space.s),
            for (var i = 0; i < _sets.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.s),
                child: Row(
                  children: [
                    SizedBox(width: 36, child: Text('${i + 1}', style: AppType.figure)),
                    Expanded(
                      child: _NumberField(
                        controller: _sets[i].weight,
                        hint: last != null && i < last.sets.length && last.sets[i].weightKg != null
                            ? last.sets[i].text.split(' ').first
                            : 'kg',
                        decimal: true,
                      ),
                    ),
                    const SizedBox(width: Space.m),
                    Expanded(
                      child: _NumberField(
                        controller: _sets[i].reps,
                        hint: last != null && i < last.sets.length && last.sets[i].reps != null
                            ? '${last.sets[i].reps}'
                            : 'reps',
                        decimal: false,
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      child: _sets.length > 1
                          ? IconButton(
                              onPressed: () => _removeSet(i),
                              tooltip: 'Remove set ${i + 1}',
                              icon: const Icon(Icons.remove_circle_outline_rounded),
                              color: Palette.graphite,
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            TextButton.icon(
              onPressed: _addSet,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add set'),
            ),
            const SizedBox(height: Space.s),
            Text(
              'Weight and reps are optional. Tap Next to log just the exercise.',
              style: AppType.small,
            ),
            const SizedBox(height: Space.l),
            FilledButton(onPressed: _saving ? null : _save, child: const Text('Next')),
            if (ex.cameraTracked) ...[
              const SizedBox(height: Space.s),
              Center(
                child: TextButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop(false);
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

class _NumberField extends StatelessWidget {
  const _NumberField({required this.controller, required this.hint, required this.decimal});
  final TextEditingController controller;
  final String hint;
  final bool decimal;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: [
        FilteringTextInputFormatter.allow(decimal ? RegExp(r'[0-9.,]') : RegExp(r'[0-9]')),
        LengthLimitingTextInputFormatter(6),
      ],
      textAlign: TextAlign.center,
      style: AppType.figure,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppType.figure.copyWith(color: Palette.rule),
        filled: true,
        fillColor: Palette.surface,
        contentPadding: const EdgeInsets.symmetric(vertical: Space.m),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.inner),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.inner),
          borderSide: const BorderSide(color: Palette.accent, width: 2),
        ),
      ),
    );
  }
}
