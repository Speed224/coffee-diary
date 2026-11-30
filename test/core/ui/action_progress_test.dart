import 'dart:async';

import 'package:coffee_diary/core/ui/progress_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  group('runWithProgress', () {
    Future<void> pumpHost(
      WidgetTester tester,
      Future<int> Function() task,
      List<Object> out,
    ) => pumpApp(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              try {
                out.add(
                  await runWithProgress<int>(
                    context,
                    message: 'Working…',
                    task: task,
                  ),
                );
              } on Exception catch (e) {
                out.add(e);
              }
            },
            child: const Text('go'),
          ),
        ),
      ),
    );

    testWidgets('blocks dismissal while running, then closes and returns', (
      tester,
    ) async {
      final done = Completer<int>();
      final out = <Object>[];
      await pumpHost(tester, () => done.future, out);
      await tester.tap(find.text('go'));
      await tester.pump();
      expect(find.text('Working…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tapAt(const Offset(2, 2));
      await tester.pump();
      expect(find.text('Working…'), findsOneWidget);
      done.complete(7);
      await tester.pumpAndSettle();
      expect(find.text('Working…'), findsNothing);
      expect(out, [7]);
    });

    testWidgets('rethrows and still closes', (tester) async {
      final out = <Object>[];
      await pumpHost(tester, () async => throw const FormatException('x'), out);
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.text('Working…'), findsNothing);
      expect(out.single, isA<FormatException>());
    });
  });
}
