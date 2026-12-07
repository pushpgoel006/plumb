import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app.dart';
import '../../data/routines.dart';
import '../../data/units.dart';
import '../../gym/day_classifier.dart';
import '../../gym/gym_catalog.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/exercise_picker.dart';
import '../widgets/soft_card.dart';

class _ItemFields {
  _ItemFields(this.exercise, RoutineItem? item)
    : sets = TextEditingController(text: item?.targetSets?.toString() ?? ''),
      reps = TextEditingController(text: item?.targetReps?.toString() ?? ''),
      weight = TextEditingController(
        text: item?.targetWeightKg == null ? '' : weightNumber(item!.targetWeightKg!),
      );

  final GymExercise exercise;
  final TextEditingController sets, reps, weight;
  final key = UniqueKey();

  RoutineItem toItem() => RoutineItem(
    exerciseId: exercise.id,
    targetSets: int.tryParse(sets.text.trim()),
    targetReps: int.tryParse(reps.text.trim()),
    targetWeightKg: switch (double.tryParse(weight.text.trim().replaceAll(',', '.'))) {
      final double v => fromDisplayWeight(v),
      null => null,
    },
  );

  void dispose() {
    sets.dispose();
    reps.dispose();
    weight.dispose();
  }
}

/// Create or edit a routine. Pops true when it was saved or deleted.
class RoutineEditorScreen extends StatefulWidget {
  const RoutineEditorScreen({super.key, this.routine});

  /// Null for a new routine. May carry items with no id (e.g. "Save today").
  final Routine? routine;

  @override
  State<RoutineEditorScreen> createState() => _RoutineEditorScreenState();
}

class _RoutineEditorScreenState extends State<RoutineEditorScreen> {
  late final _name = TextEditingController(text: widget.routine?.name ?? '');
  late final _items = <_ItemFields>[
    for (final it in widget.routine?.items ?? const <RoutineItem>[])
      if (gymExerciseById(it.exerciseId) case final GymExercise ex) _ItemFields(ex, it),
  ];
  bool _saving = false;

  bool get _isExisting => widget.routine?.id != null;

  @override
  void dispose() {
    _name.dispose();
    for (final i in _items) {
      i.dispose();
    }
    super.dispose();
  }

  Future<void> _add() async {
    final ex = await pickExercise(context);
    if (ex != null) setState(() => _items.add(_ItemFields(ex, null)));
  }

  String get _suggestedName {
    final focus = classifyDay([for (final i in _items) i.exercise]);
    return focus.label.replaceAll(' day', '');
  }

  Future<void> _save() async {
    if (_items.isEmpty || _saving) return;
    setState(() => _saving = true);
    final name = _name.text.trim().isEmpty ? _suggestedName : _name.text.trim();
    await AppScope.storeOf(context).saveRoutine(
      Routine(
        id: widget.routine?.id,
        name: name,
        source: widget.routine?.source ?? 'user',
        items: [for (final i in _items) i.toItem()],
      ),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this routine?'),
        content: Text(
          '"${widget.routine!.name}" will be removed. Workouts you already logged stay.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Palette.fault),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await AppScope.storeOf(context).deleteRoutine(widget.routine!.id!);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final unit = weightUnit.value.label;
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (_isExisting)
            IconButton(
              onPressed: _delete,
              tooltip: 'Delete routine',
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.huge),
        children: [
          Text(_isExisting ? 'Edit routine' : 'New routine', style: AppType.small),
          TextField(
            controller: _name,
            style: AppType.display.copyWith(fontSize: 32),
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: _items.isEmpty ? 'Push day A' : _suggestedName,
              hintStyle: AppType.display.copyWith(fontSize: 32, color: Palette.rule),
              border: InputBorder.none,
            ),
          ),
          const SizedBox(height: Space.s),
          Text(
            _items.isEmpty
                ? 'Add the exercises you do in this workout. Targets are optional.'
                : '${_items.length} ${_items.length == 1 ? 'exercise' : 'exercises'}. '
                      'Drag to reorder. Targets are optional.',
            style: AppType.small,
          ),
          const SizedBox(height: Space.l),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorderItem: (from, to) => setState(() => _items.insert(to, _items.removeAt(from))),
            children: [
              for (var i = 0; i < _items.length; i++)
                Padding(
                  key: _items[i].key,
                  padding: const EdgeInsets.only(bottom: Space.s),
                  child: SoftCard(
                    radius: Radii.inner,
                    padding: const EdgeInsets.fromLTRB(Space.s, Space.s, Space.s, Space.m),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            ReorderableDragStartListener(
                              index: i,
                              child: const Padding(
                                padding: EdgeInsets.all(Space.s),
                                child: Icon(Icons.drag_indicator_rounded, color: Palette.graphite),
                              ),
                            ),
                            Expanded(
                              child: Text(_items[i].exercise.name, style: AppType.bodyStrong),
                            ),
                            IconButton(
                              onPressed: () => setState(() => _items.removeAt(i).dispose()),
                              tooltip: 'Remove ${_items[i].exercise.name}',
                              icon: const Icon(Icons.close_rounded, size: 20),
                              color: Palette.graphite,
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Space.s),
                          child: Row(
                            children: [
                              Expanded(
                                child: _TargetField(controller: _items[i].sets, label: 'Sets'),
                              ),
                              const SizedBox(width: Space.s),
                              Expanded(
                                child: _TargetField(controller: _items[i].reps, label: 'Reps'),
                              ),
                              const SizedBox(width: Space.s),
                              Expanded(
                                child: _TargetField(
                                  controller: _items[i].weight,
                                  label: 'Weight ($unit)',
                                  decimal: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.s),
          OutlinedButton.icon(
            onPressed: _add,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add exercise'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: const StadiumBorder(),
              foregroundColor: Palette.slate,
              side: const BorderSide(color: Palette.rule),
            ),
          ),
          const SizedBox(height: Space.xl),
          FilledButton(
            onPressed: _items.isEmpty || _saving ? null : _save,
            child: const Text('Save routine'),
          ),
        ],
      ),
    );
  }
}

class _TargetField extends StatelessWidget {
  const _TargetField({required this.controller, required this.label, this.decimal = false});
  final TextEditingController controller;
  final String label;
  final bool decimal;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: [
        FilteringTextInputFormatter.allow(decimal ? RegExp(r'[0-9.,]') : RegExp(r'[0-9]')),
        LengthLimitingTextInputFormatter(5),
      ],
      textAlign: TextAlign.center,
      style: AppType.bodyStrong,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: AppType.small.copyWith(fontSize: 12),
        floatingLabelAlignment: FloatingLabelAlignment.center,
        filled: true,
        fillColor: Palette.chalk,
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.inner),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}
