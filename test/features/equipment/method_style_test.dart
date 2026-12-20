import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

// R22: the "Suggestions: how it brews" chips of the method form (ADR-0061).
void main() {
  Future<String?> styleOf(AppDatabase db, {String? key, String? name}) async {
    final rows = await db.select(db.brewMethods).get();
    return rows
        .singleWhere((m) => key != null ? m.builtInKey == key : m.name == name)
        .brewStyle;
  }

  testWidgets('a new method has no style until a chip is chosen', (
    tester,
  ) async {
    useTallView(tester);
    final db = createTestDb();
    await pumpCoffeeDiary(tester, db: db);
    await goTo(tester, AppRoutes.methodNew);
    expect(find.text('Suggestions: how it brews'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'None'), findsOneWidget);

    await typeInto(tester, 'Name', 'Plain');
    await tapSave(tester);
    expect(await styleOf(db, name: 'Plain'), isNull);

    await goTo(tester, AppRoutes.methodNew);
    await typeInto(tester, 'Name', 'Kalita');
    await tapAndSettle(tester, find.widgetWithText(ChoiceChip, 'Flow-through'));
    await tapSave(tester);
    expect(await styleOf(db, name: 'Kalita'), 'percolation');
  });

  testWidgets('a built-in can change its style and "Reset to defaults" '
      'restores it', (tester) async {
    useTallView(tester);
    final db = createTestDb();
    await pumpCoffeeDiary(tester, db: db);
    expect(await styleOf(db, key: 'v60'), 'percolation');

    await goTo(tester, AppRoutes.methodEdit('method:v60'));
    await tapAndSettle(tester, find.widgetWithText(ChoiceChip, 'Immersion'));
    await tapSave(tester);
    expect(await styleOf(db, key: 'v60'), 'immersion');

    await goTo(tester, AppRoutes.methods);
    await rowAction(tester, 'V60', 'Reset to defaults');
    await tapAndSettle(
      tester,
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Reset to defaults'),
      ),
    );
    expect(await styleOf(db, key: 'v60'), 'percolation');
  });

  testWidgets('an unknown stored style survives a rename until a chip is '
      'tapped', (tester) async {
    useTallView(tester);
    final db = createTestDb();
    final id = await Fixtures(db).method(name: 'Kalita');
    await db.customStatement(
      "UPDATE brew_methods SET brew_style = 'x' WHERE id = '$id'",
    );
    await pumpCoffeeDiary(tester, db: db);

    await goTo(tester, AppRoutes.methodEdit(id));
    await typeInto(tester, 'Name', 'Kalita wave');
    await tapSave(tester);
    expect(await styleOf(db, name: 'Kalita wave'), 'x');

    await goTo(tester, AppRoutes.methodEdit(id));
    await tapAndSettle(tester, find.widgetWithText(ChoiceChip, 'Immersion'));
    await tapSave(tester);
    expect(await styleOf(db, name: 'Kalita wave'), 'immersion');
  });
}
