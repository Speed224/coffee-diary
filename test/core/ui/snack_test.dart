import 'package:coffee_diary/core/ui/snack.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a SnackBar with an action hides by itself', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => snack(
                context,
                'Archived',
                action: SnackBarAction(label: 'Undo', onPressed: () {}),
              ),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);

    await tester.pump(snackActionDuration);
    await tester.pumpAndSettle();
    expect(find.text('Archived'), findsNothing);
  });
}
