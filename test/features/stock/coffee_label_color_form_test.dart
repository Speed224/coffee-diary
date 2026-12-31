import 'package:coffee_diary/app/app.dart';
import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/app/routes.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart' show endEditing;
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

Future<void> _pick(WidgetTester tester, Finder option) async {
  await tester.tap(find.text('Label colour'));
  await tester.pumpAndSettle();
  await tester.tap(option);
  await tester.pumpAndSettle();
}

Future<Coffee> _save(WidgetTester tester, AppDatabase db) async {
  await tester.tap(find.byTooltip('Save'));
  await tester.pumpAndSettle();
  return db.select(db.coffees).getSingle();
}

void main() {
  testWidgets('a new coffee gets the colour picked in the form', (
    tester,
  ) async {
    useTallView(tester);
    final db = await pumpCoffeeDiary(tester);
    await tapNavDestination(tester, 'Stock');
    await tester.tap(find.byTooltip('Add coffee'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'Huila');
    await endEditing(tester);
    expect(find.textContaining('Automatic ('), findsOneWidget);

    await _pick(tester, find.text('Terracotta'));
    expect((await _save(tester, db)).labelColor, 'terracotta');
  });

  testWidgets('Automatic clears a chosen colour', (tester) async {
    useTallView(tester);
    final db = createTestDb();
    final id = await Fixtures(db).coffee(name: 'Huila');
    await (db.update(db.coffees)..where((t) => t.id.equals(id))).write(
      const CoffeesCompanion(labelColor: Value('sage')),
    );
    await pumpCoffeeDiary(tester, db: db);
    ProviderScope.containerOf(tester.element(find.byType(CoffeeDiaryApp)))
        .read(routerProvider)
        .push(AppRoutes.coffeeEdit(id))
        .ignore();
    await tester.pumpAndSettle();
    expect(find.text('Sage'), findsOneWidget);

    await _pick(tester, find.textContaining('Automatic ('));
    expect((await _save(tester, db)).labelColor, isNull);
  });
  testWidgets('an unknown stored colour shows Automatic and survives an edit', (
    tester,
  ) async {
    useTallView(tester);
    final db = createTestDb();
    final id = await Fixtures(db).coffee(name: 'Huila');
    await (db.update(db.coffees)..where((t) => t.id.equals(id))).write(
      const CoffeesCompanion(labelColor: Value('neon')),
    );
    await pumpCoffeeDiary(tester, db: db);
    ProviderScope.containerOf(tester.element(find.byType(CoffeeDiaryApp)))
        .read(routerProvider)
        .push(AppRoutes.coffeeEdit(id))
        .ignore();
    await tester.pumpAndSettle();
    expect(find.textContaining('Automatic ('), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Name'),
      'Huila 2',
    );
    await endEditing(tester);
    final saved = await _save(tester, db);
    expect(saved.name, 'Huila 2');
    expect(saved.labelColor, 'neon');
  });
}
