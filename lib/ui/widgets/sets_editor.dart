import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/units.dart';
import '../../gym/gym_catalog.dart';
import '../../data/workout_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

class _Row {
  _Row({String weight = '', String reps = ''})
    : weight = TextEditingController(text: weight),
      reps = TextEditingController(text: reps);

  final TextEditingController weight;
  final TextEditingController reps;

  void dispose() {
    weight.dispose();
    reps.dispose();
  }
}

/// Holds the rows of a [SetsEditor]. Values are typed in the current weight
/// unit and returned in kilograms.
class SetsEditorController extends ChangeNotifier {
  /// [initial]: sets to fill in (kg), e.g. a routine's targets. Empty gives
  /// one blank row.
  SetsEditorController({List<LogSet> initial = const []}) {
    if (initial.isEmpty) {
      _rows.add(_Row());
    } else {
      for (final s in initial) {
        _rows.add(
          _Row(
            weight: s.weightKg == null ? '' : weightNumber(s.weightKg!),
            reps: s.reps == null ? '' : '${s.reps}',
          ),
        );
      }
    }
  }

  final _rows = <_Row>[];

  int get length => _rows.length;

  /// A new set starts with the previous set's numbers, the usual case in the gym.
  void addSet() {
    final prev = _rows.last;
    _rows.add(_Row(weight: prev.weight.text, reps: prev.reps.text));
    notifyListeners();
  }

  void removeSet(int i) {
    _rows.removeAt(i).dispose();
    // Ticks after the removed set move up one with their sets.
    final kept = {
      for (final d in _done)
        if (d < i) d else if (d > i) d - 1,
    };
    _done
      ..clear()
      ..addAll(kept);
    notifyListeners();
  }

  /// Sets ticked off as done (row indexes), during a workout.
  final Set<int> _done = {};
  bool isDone(int i) => _done.contains(i);

  /// Ticks a set off (or un-ticks it). Returns true when it is now done.
  bool toggleDone(int i) {
    final now = !_done.contains(i);
    now ? _done.add(i) : _done.remove(i);
    notifyListeners();
    return now;
  }

  /// Puts reps counted by the camera into the first set not yet done (adding
  /// a set if all are), and ticks it off. Returns that set's index.
  int recordReps(int reps) {
    var i = 0;
    while (i < _rows.length && _done.contains(i)) {
      i++;
    }
    if (i == _rows.length) {
      final prev = _rows.last;
      _rows.add(_Row(weight: prev.weight.text));
    }
    _rows[i].reps.text = '$reps';
    _done.add(i);
    notifyListeners();
    return i;
  }

  /// The filled-in sets in kilograms; rows left blank are dropped.
  List<LogSet> get sets => [
    for (final r in _rows)
      LogSet(
        weightKg: switch (double.tryParse(r.weight.text.trim().replaceAll(',', '.'))) {
          final double v => fromDisplayWeight(v),
          null => null,
        },
        reps: int.tryParse(r.reps.text.trim()),
      ),
  ]..removeWhere((s) => s.isEmpty);

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }
}

/// Rows of weight and reps with "Add set". [hints] (kg), e.g. last time's
/// sets, show greyed out in empty fields.
///
/// For dumbbell and kettlebell work ([exercise] is per hand) the weight is
/// typed for one hand, the way people remember it, and the total for both
/// hands shows under it.
class SetsEditor extends StatelessWidget {
  const SetsEditor({
    super.key,
    required this.controller,
    this.hints = const [],
    this.exercise,
    this.onSetDone,
  });

  final SetsEditorController controller;
  final List<LogSet> hints;
  final GymExercise? exercise;

  /// During a workout: each set gets a tick; ticking one calls this (to start
  /// the rest timer).
  final ValueChanged<int>? onSetDone;

  @override
  Widget build(BuildContext context) {
    final unit = weightUnit.value.label;
    final ex = exercise;
    final bothHands = ex != null && ex.perHand && !ex.oneSided;
    final weightLabel = ex == null || !ex.perHand
        ? 'Weight ($unit)'
        : bothHands
        ? 'Per hand ($unit)'
        : '${ex.equipment == Equipment.kettlebell ? 'Kettlebell' : 'Dumbbell'} ($unit)';
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(width: 36),
              Expanded(child: Text(weightLabel, style: AppType.small)),
              const SizedBox(width: Space.m),
              Expanded(child: Text('Reps', style: AppType.small)),
              if (onSetDone != null) const SizedBox(width: 44),
              const SizedBox(width: 40),
            ],
          ),
          const SizedBox(height: Space.s),
          for (var i = 0; i < controller.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.s),
              child: Row(
                children: [
                  SizedBox(width: 36, child: Text('${i + 1}', style: AppType.figure)),
                  Expanded(
                    child: Column(
                      children: [
                        _NumberField(
                          controller: controller._rows[i].weight,
                          hint: i < hints.length && hints[i].weightKg != null
                              ? weightNumber(hints[i].weightKg!)
                              : unit,
                          decimal: true,
                        ),
                        if (bothHands) _TotalLine(controller: controller._rows[i].weight),
                      ],
                    ),
                  ),
                  const SizedBox(width: Space.m),
                  Expanded(
                    child: _NumberField(
                      controller: controller._rows[i].reps,
                      hint: i < hints.length && hints[i].reps != null ? '${hints[i].reps}' : 'reps',
                      decimal: false,
                    ),
                  ),
                  if (onSetDone != null)
                    SizedBox(
                      width: 44,
                      child: IconButton(
                        onPressed: () {
                          if (controller.toggleDone(i)) onSetDone!(i);
                        },
                        tooltip: controller.isDone(i)
                            ? 'Set ${i + 1} done'
                            : 'Mark set ${i + 1} done',
                        icon: Icon(
                          controller.isDone(i)
                              ? Icons.check_circle_rounded
                              : Icons.check_circle_outline_rounded,
                          color: controller.isDone(i) ? Palette.accent : Palette.graphite,
                        ),
                      ),
                    ),
                  SizedBox(
                    width: 40,
                    child: controller.length > 1
                        ? IconButton(
                            onPressed: () => controller.removeSet(i),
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
            onPressed: controller.addSet,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add set'),
          ),
        ],
      ),
    );
  }
}

/// "35 kg total" under a per-hand weight.
class _TotalLine extends StatelessWidget {
  const _TotalLine({required this.controller});
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) {
        final v = double.tryParse(value.text.trim().replaceAll(',', '.'));
        final unit = weightUnit.value;
        return Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            v == null || v <= 0
                ? 'both hands'
                : '${formatWeight(fromDisplayWeight(v) * 2, unit)} total',
            style: AppType.small.copyWith(
              fontSize: 11,
              color: v == null ? Palette.rule : Palette.accent,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      },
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
