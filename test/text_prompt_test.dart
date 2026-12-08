import 'package:deep_vision/ui/widgets/text_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<String?> run(WidgetTester tester, {required bool save}) async {
    String? result = 'not set';
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showTextPrompt(
                  context,
                  title: 'Today\'s weight',
                  label: 'Weight (kg)',
                  number: true,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '72.5');
    await tester.tap(find.text(save ? 'Save' : 'Cancel'));
    // Let the dialog animate closed: this is where the old dialog broke,
    // because its text controller was already disposed.
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('saving returns the text and closes cleanly', (tester) async {
    expect(await run(tester, save: true), '72.5');
    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('cancelling returns null', (tester) async {
    expect(await run(tester, save: false), isNull);
    expect(tester.takeException(), isNull);
  });
}
