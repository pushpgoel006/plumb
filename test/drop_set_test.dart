import 'package:deep_vision/data/workout_store.dart';
import 'package:deep_vision/gym/gym_catalog.dart';
import 'package:deep_vision/gym/overload.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sets = [
    const LogSet(weightKg: 80, reps: 6),
    const LogSet(weightKg: 60, reps: 8, drop: true),
    const LogSet(weightKg: 80, reps: 6),
  ];

  test('the summary counts drops apart and arrows them', () {
    final e = LogEntry(id: 1, exerciseId: 'bench_press', loggedAt: DateTime(2026), sets: sets);
    expect(e.summary, '2 sets + 1 drop: 80 kg × 6 → 60 kg × 8, 80 kg × 6');
  });

  test('progressive overload ignores drop sets', () {
    final t = nextTarget(gymExerciseById('bench_press')!, sets)!;
    expect(t.sets, 2);
    expect(t.weightKg, greaterThanOrEqualTo(80));
  });
}
