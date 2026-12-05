import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

Future<AppDatabase> _open(
  WidgetTester tester,
  String Function(Fixtures) route,
  Future<String?> Function(Fixtures)? seed,
) async {
  usePhoneView(tester);
  final db = createTestDb();
  final id = await seed?.call(Fixtures(db));
  await pumpCoffeeDiary(tester, db: db);
  await goTo(tester, id == null ? AppRoutes.grinderNew : route(Fixtures(db)));
  return db;
}

// R19: grinder burr type and burr size.
void main() {
  testWidgets('burrs: type chip, listed size, summary in the list', (
    tester,
  ) async {
    final db = await _open(tester, (_) => '', null);
    await typeInto(tester, 'Name', 'Ode');
    await tapText(tester, 'Flat');
    await tapPicker(tester, 'Burr size');
    await tapText(tester, '64 mm');
    await tapSave(tester);
    final g = (await db.select(db.grinders).get()).single;
    expect((g.burrType, g.burrSizeMm), ('flat', 64));
    await goTo(tester, AppRoutes.grinders);
    expect(find.text('Flat · 64 mm'), findsOneWidget);
  });

  testWidgets('a typed size is accepted, 9 and 151 are rejected inline', (
    tester,
  ) async {
    final db = await _open(tester, (_) => '', null);
    await typeInto(tester, 'Name', 'Ode');
    await tapPicker(tester, 'Burr size');
    for (final bad in ['9', '151']) {
      await tester.enterText(find.byType(TextField).last, bad);
      await tester.pump();
      await tapAndSettle(tester, find.textContaining('Add'));
      expect(find.text('Enter a size from 10 to 150 mm'), findsOneWidget);
    }
    await tester.enterText(find.byType(TextField).last, '70');
    await tester.pump();
    await tapAndSettle(tester, find.textContaining('Add'));
    expect(find.text('70 mm'), findsOneWidget);
    await tapSave(tester);
    expect((await db.select(db.grinders).get()).single.burrSizeMm, 70);
  });

  testWidgets('a blade hides the size and saves none', (tester) async {
    late String id;
    final db = await _open(
      tester,
      (_) => AppRoutes.grinderEdit(id),
      (fx) async => id = await fx.grinder(burrType: 'flat', burrSizeMm: 64),
    );
    expect(find.widgetWithText(PickerField, 'Burr size'), findsOneWidget);
    await tapText(tester, 'Blade');
    expect(find.widgetWithText(PickerField, 'Burr size'), findsNothing);
    await tapSave(tester);
    final g = (await db.select(db.grinders).get()).single;
    expect((g.burrType, g.burrSizeMm), ('blade', null));
  });

  testWidgets('an unknown burr type from a newer app survives an untouched '
      'save', (tester) async {
    late String id;
    final db = await _open(
      tester,
      (_) => AppRoutes.grinderEdit(id),
      (fx) async => id = await fx.grinder(burrType: 'ceramic'),
    );
    await tapSave(tester);
    expect((await db.select(db.grinders).get()).single.burrType, 'ceramic');
  });
}
