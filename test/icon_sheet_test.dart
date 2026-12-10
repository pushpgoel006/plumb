import 'package:deep_vision/gym/gym_catalog.dart';
import 'package:deep_vision/ui/widgets/exercise_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Draws every exercise icon on one sheet and checks each exercise gets a
/// picture that paints without errors.
void main() {
  testWidgets('every exercise has an icon', (tester) async {
    for (final ex in gymExercises) {
      expect(iconFor(ex), isNotNull, reason: ex.id);
    }
    tester.view.physicalSize = const Size(1440, 1700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Container(
          color: const Color(0xFF1C1C1C),
          padding: const EdgeInsets.all(8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final ex in gymExercises) ExerciseIcon(ex, size: 96)],
          ),
        ),
      ),
    );
    expect(find.byType(ExerciseIcon), findsNWidgets(gymExercises.length));
    expect(tester.takeException(), isNull);
  });
}
