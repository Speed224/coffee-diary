import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/equipment/equipment_order.dart';
import 'package:coffee_diary/core/equipment/grinders_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

void main() {
  testWidgets('grinders reorder by drag handle and by Move up', (tester) async {
    usePhoneView(tester);
    final db = createTestDb();
    final repo = GrindersRepository(db);
    for (final name in ['Alpha', 'Beta', 'Gamma']) {
      await repo.create(GrinderDraft(name: name));
    }
    await pumpCoffeeDiary(tester, db: db);
    await goTo(tester, AppRoutes.grinders);

    Future<List<String>> stored() async => [
      for (final g in sortByUserOrder(await db.select(db.grinders).get()))
        g.name,
    ];
    double top(String name) => tester.getTopLeft(find.text(name)).dy;

    // Drag Alpha's handle below Gamma.
    final handle = find.byIcon(Icons.drag_handle).first;
    final gesture = await tester.startGesture(tester.getCenter(handle));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, 30));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(await tester.runAsync(stored), ['Beta', 'Gamma', 'Alpha']);
    expect(top('Beta') < top('Gamma') && top('Gamma') < top('Alpha'), isTrue);

    // The long-press menu offers Move up (and no Move down on the last row).
    await tester.longPress(find.text('Alpha'));
    await tester.pumpAndSettle();
    expect(find.text('Move down'), findsNothing);
    await tester.tap(find.text('Move up'));
    await tester.pumpAndSettle();
    expect(await tester.runAsync(stored), ['Beta', 'Alpha', 'Gamma']);
    expect(top('Alpha') < top('Gamma'), isTrue);
  });
}
