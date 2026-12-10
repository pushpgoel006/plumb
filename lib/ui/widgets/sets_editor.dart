import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/units.dart';
import '../../gym/gym_catalog.dart';
import '../../gym/set_fields.dart';
import '../../data/workout_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// A row's two typed values. [weight] holds the first field and [reps] the
/// second, whatever the exercise logs (weight and reps, time and distance…).
class _Row {
  _Row({String weight = '', String reps = '', this.drop = false})
    : weight = TextEditingController(text: weight),
      reps = TextEditingController(text: reps);

  final TextEditingController weight;
  final TextEditingController reps;

  /// A drop set straight after the row above.
  final bool drop;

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
  ///
  /// [fields]: what each set is typed as (see [setFieldsFor]); one or two.
  SetsEditorController({
    List<LogSet> initial = const [],
    this.fields = const [SetField.weight, SetField.reps],
  }) {
    if (initial.isEmpty) {
      _rows.add(_Row());
    } else {
      for (final s in initial) {
        _rows.add(_rowFrom(s));
      }
    }
  }

  final List<SetField> fields;
  final _rows = <_Row>[];

  _Row _rowFrom(LogSet s) => _Row(
    weight: fieldText(fields[0], s),
    reps: fields.length > 1 ? fieldText(fields[1], s) : '',
    drop: s.drop,
  );

  int get length => _rows.length;

  /// A new set starts with the last full set's numbers, the usual case in
  /// the gym.
  void addSet() {
    final prev = _rows.lastWhere((r) => !r.drop, orElse: () => _rows.last);
    _rows.add(_Row(weight: prev.weight.text, reps: prev.reps.text));
    notifyListeners();
  }

  /// A drop set after the last row: about 20% lighter, reps left to fill in.
  void addDropSet({double step = 2.5}) {
    final prev = double.tryParse(_rows.last.weight.text.trim().replaceAll(',', '.'));
    final lighter = prev == null || prev <= 0
        ? ''
        : weightNumber(fromDisplayWeight(((prev * 0.8) / step).round() * step));
    _rows.add(_Row(weight: lighter, drop: true));
    notifyListeners();
  }

  /// Replaces the rows with [sets] (kg), e.g. from voice. Rows already
  /// filled in stay and the new sets follow them.
  void fillFrom(List<LogSet> sets) {
    if (sets.isEmpty) return;
    final kept = [
      for (final r in _rows)
        if (r.weight.text.trim().isNotEmpty || r.reps.text.trim().isNotEmpty) r else null,
    ];
    for (final r in _rows) {
      if (!kept.contains(r)) r.dispose();
    }
    _rows
      ..clear()
      ..addAll(kept.whereType<_Row>());
    for (final s in sets) {
      _rows.add(_rowFrom(s));
    }
    notifyListeners();
  }

  /// Whether row [i] is a drop set.
  bool isDrop(int i) => _rows[i].drop;

  /// The set number shown for row [i]; drop sets don't count.
  int setNumber(int i) => _rows.take(i + 1).where((r) => !r.drop).length;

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
    // Reps go in whichever column holds them (the only one for sit-ups).
    (fields.first == SetField.reps ? _rows[i].weight : _rows[i].reps).text = '$reps';
    _done.add(i);
    notifyListeners();
    return i;
  }

  /// The filled-in sets in kilograms; rows left blank are dropped.
  List<LogSet> get sets => [
    for (final r in _rows)
      _set(r.drop, [(fields[0], r.weight.text), if (fields.length > 1) (fields[1], r.reps.text)]),
  ]..removeWhere((s) => s.isEmpty);

  static LogSet _set(bool drop, List<(SetField, String)> typed) {
    double? weightKg, meters;
    int? reps, seconds;
    for (final (f, text) in typed) {
      final v = double.tryParse(text.trim().replaceAll(',', '.'));
      if (v == null || v < 0) continue;
      switch (f) {
        case SetField.weight:
          weightKg = fromDisplayWeight(v);
        case SetField.reps:
          reps = v.round();
        case SetField.minutes:
          seconds = (v * 60).round();
        case SetField.seconds:
          seconds = v.round();
        case SetField.km:
          meters = v * 1000;
        case SetField.meters:
          meters = v;
      }
    }
    return LogSet(weightKg: weightKg, reps: reps, seconds: seconds, meters: meters, drop: drop);
  }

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
    final fields = controller.fields;
    final bothHands = ex != null && ex.perHand && !ex.oneSided && fields.first == SetField.weight;
    final weightLabel = ex == null || !ex.perHand
        ? 'Weight ($unit)'
        : bothHands
        ? 'Per hand ($unit)'
        : '${ex.equipment == Equipment.kettlebell ? 'Kettlebell' : 'Dumbbell'} ($unit)';
    String label(SetField f) => switch (f) {
      SetField.weight => weightLabel,
      SetField.reps => 'Reps',
      SetField.minutes => 'Time (min)',
      SetField.seconds => 'Time (sec)',
      SetField.km => 'Distance (km)',
      SetField.meters => 'Distance (m)',
    };
    String hint(SetField f, int i) {
      final h = i < hints.length ? fieldText(f, hints[i]) : '';
      if (h.isNotEmpty) return h;
      return switch (f) {
        SetField.weight => unit,
        SetField.reps => 'reps',
        SetField.minutes => 'min',
        SetField.seconds => 'sec',
        SetField.km => 'km',
        SetField.meters => 'm',
      };
    }

    bool decimal(SetField f) => f == SetField.weight || f == SetField.minutes || f == SetField.km;
    final two = fields.length > 1;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(width: 36),
              Expanded(child: Text(label(fields[0]), style: AppType.small)),
              if (two) ...[
                const SizedBox(width: Space.m),
                Expanded(child: Text(label(fields[1]), style: AppType.small)),
              ],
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
                  SizedBox(
                    width: 36,
                    child: controller.isDrop(i)
                        ? Tooltip(
                            message: 'Drop set',
                            child: Icon(
                              Icons.subdirectory_arrow_right_rounded,
                              size: 20,
                              color: Palette.graphite,
                            ),
                          )
                        : Text('${controller.setNumber(i)}', style: AppType.figure),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        _NumberField(
                          controller: controller._rows[i].weight,
                          hint: hint(fields[0], i),
                          decimal: decimal(fields[0]),
                        ),
                        if (bothHands) _TotalLine(controller: controller._rows[i].weight),
                      ],
                    ),
                  ),
                  if (two) ...[
                    const SizedBox(width: Space.m),
                    Expanded(
                      child: _NumberField(
                        controller: controller._rows[i].reps,
                        hint: hint(fields[1], i),
                        decimal: decimal(fields[1]),
                      ),
                    ),
                  ],
                  if (onSetDone != null)
                    SizedBox(
                      width: 44,
                      child: IconButton(
                        onPressed: () {
                          // No rest timer between a set and its drop set.
                          if (controller.toggleDone(i) &&
                              !(i + 1 < controller.length && controller.isDrop(i + 1))) {
                            onSetDone!(i);
                          }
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
          Row(
            children: [
              TextButton.icon(
                onPressed: controller.addSet,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add set'),
              ),
              const Spacer(),
              // Quieter than "Add set": most sets aren't drop sets.
              if (fields.first == SetField.weight)
                TextButton.icon(
                  onPressed: () => controller.addDropSet(step: _dropStep(ex)),
                  style: TextButton.styleFrom(foregroundColor: Palette.graphite),
                  icon: const Icon(Icons.subdirectory_arrow_right_rounded, size: 18),
                  label: const Text('Drop set'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// [s]'s value for [f] as typed in the editor, or '' when it has none.
String fieldText(SetField f, LogSet s) {
  String num(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : '${double.parse(v.toStringAsFixed(2))}';
  return switch (f) {
    SetField.weight => s.weightKg == null ? '' : weightNumber(s.weightKg!),
    SetField.reps => s.reps == null ? '' : '${s.reps}',
    SetField.minutes => s.seconds == null ? '' : num(s.seconds! / 60),
    SetField.seconds => s.seconds == null ? '' : '${s.seconds}',
    SetField.km => s.meters == null ? '' : num(s.meters! / 1000),
    SetField.meters => s.meters == null ? '' : num(s.meters!),
  };
}

/// Weight steps for a drop: dumbbells go down 1 kg (2 lb), plates 2.5 kg (5 lb),
/// in the unit being typed.
double _dropStep(GymExercise? ex) {
  final kg = weightUnit.value == WeightUnit.kg;
  return ex != null && ex.perHand ? (kg ? 1 : 2) : (kg ? 2.5 : 5);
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
          borderSide: BorderSide(color: Palette.accent, width: 2),
        ),
      ),
    );
  }
}
