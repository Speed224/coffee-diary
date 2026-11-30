import 'package:coffee_diary/app/router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/pump_app.dart';

// /scan and /photo need an `extra` that a restored state or a deep link does
// not have: they must land on the diary, not throw.
void main() {
  for (final route in [AppRoutes.scan, AppRoutes.photo]) {
    testWidgets('$route without extra goes to the diary', (tester) async {
      await pumpCoffeeDiary(tester);
      final context = tester.element(find.byType(Scaffold).first);
      GoRouter.of(context).go(route);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('No brews yet'), findsOneWidget);
    });
  }

  testWidgets('/photo with a wrong extra type goes to the diary', (
    tester,
  ) async {
    await pumpCoffeeDiary(tester);
    final context = tester.element(find.byType(Scaffold).first);
    GoRouter.of(context).go(AppRoutes.photo, extra: 42);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('No brews yet'), findsOneWidget);
  });
}
