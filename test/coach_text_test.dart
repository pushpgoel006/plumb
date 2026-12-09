import 'package:deep_vision/ui/widgets/coach_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('coach text draws tables and labelled bullets', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CoachText(
            'This week:\n| Day | Workout |\n|---|---|\n| Mon | Chest |\n| Tue | Back |\n'
            '• Win: two records\n• Next week: legs',
          ),
        ),
      ),
    );
    expect(find.byType(Table), findsOneWidget);
    expect(find.text('Mon'), findsOneWidget);
    expect(find.text('|---|---|'), findsNothing);
    expect(find.textContaining('two records', findRichText: true), findsOneWidget);
  });
}
