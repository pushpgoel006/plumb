import 'package:deep_vision/data/workout_store.dart';
import 'package:deep_vision/gym/gym_catalog.dart';
import 'package:deep_vision/gym/set_fields.dart';
import 'package:deep_vision/ui/widgets/sets_editor.dart';
import 'package:flutter_test/flutter_test.dart';

GymExercise ex(String id) => gymExerciseById(id)!;

void main() {
  test('each kind of exercise logs its own numbers', () {
    expect(setFieldsFor(ex('bench_press')), [SetField.weight, SetField.reps]);
    expect(setFieldsFor(ex('outdoor_run')), [SetField.minutes, SetField.km]);
    expect(setFieldsFor(ex('swimming')), [SetField.minutes, SetField.meters]);
    expect(setFieldsFor(ex('plank')), [SetField.seconds]);
    expect(setFieldsFor(ex('crunch')), [SetField.reps]);
    expect(setFieldsFor(ex('burpee')), [SetField.reps]);
    expect(setFieldsFor(ex('cable_crunch')), [SetField.weight, SetField.reps]);
    expect(setFieldsFor(ex('thruster')), [SetField.weight, SetField.reps]);
    for (final e in gymExercises.where((e) => e.category == GymCategory.cardio)) {
      expect(setFieldsFor(e), isNot(contains(SetField.weight)), reason: e.id);
    }
  });

  test('cardio sets save as time and distance', () {
    final c = SetsEditorController(fields: setFieldsFor(ex('outdoor_run')));
    c.fillFrom(const [LogSet(seconds: 1800, meters: 5200)]);
    final set = c.sets.single;
    expect(set.seconds, 1800);
    expect(set.meters, closeTo(5200, 0.01));
    expect(set.weightKg, isNull);
    expect(set.text, '30 min · 5.2 km');
    c.dispose();
  });

  test('holds and reps-only sets read naturally', () {
    expect(const LogSet(seconds: 45).text, '45 s');
    expect(const LogSet(reps: 20).text, '20 reps');
    expect(const LogSet(reps: 6, meters: 100).text, '6 reps · 100 m');
    final c = SetsEditorController(fields: setFieldsFor(ex('crunch')));
    expect(c.recordReps(15), 0);
    expect(c.sets.single.reps, 15);
    c.dispose();
  });
}
