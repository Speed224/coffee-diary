import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

Future<AppDatabase> _open(WidgetTester tester, String route) async {
  usePhoneView(tester);
  final db = createTestDb();
  await pumpCoffeeDiary(tester, db: db);
  await goTo(tester, route);
  return db;
}

void main() {
  testWidgets('saves click and RPM scales; the list shows the summary', (
    tester,
  ) async {
    final db = await _open(tester, AppRoutes.grinders);
    await tapAndSettle(tester, find.byTooltip('Add grinder'));
    await typeInto(tester, 'Name', 'Ode');
    await typeInto(tester, 'Min clicks', '0');
    await typeInto(tester, 'Max clicks', '40');
    await tester.tap(find.text('0.5'));
    await tester.pump();
    await typeInto(tester, 'Min RPM', '600');
    await typeInto(tester, 'Max RPM', '1200');
    await tapSave(tester);

    final g = (await db.select(db.grinders).get()).single;
    expect(
      [g.clickMin, g.clickMax, g.clickStep, g.rpmMin, g.rpmMax],
      [0, 40, 0.5, 600, 1200],
    );
    expect(find.text('0–40 clicks · 600–1200 rpm'), findsOneWidget);
  });

  testWidgets('partial or inconsistent input never saves', (tester) async {
    final db = await _open(tester, AppRoutes.grinderNew);
    await typeInto(tester, 'Name', 'Ode');
    await typeInto(tester, 'Min clicks', '0');
    await tapSave(tester);
    expect(find.text('Fill in both min and max'), findsOneWidget);

    await typeInto(tester, 'Max clicks', '10.25');
    await tapSave(tester);
    expect(find.text('The range must fit whole steps of 1'), findsOneWidget);

    await typeInto(tester, 'Max clicks', '');
    await typeInto(tester, 'Min RPM', '605');
    await typeInto(tester, 'Max RPM', '1200');
    await tapSave(tester);
    expect(find.text('Use a multiple of 10'), findsOneWidget);
    expect(await db.select(db.grinders).get(), isEmpty);
  });

  testWidgets('edit shows stored values; notes-only grinder still saves', (
    tester,
  ) async {
    usePhoneView(tester);
    final db = createTestDb();
    final id = await Fixtures(db)
        .grinder(name: 'Comandante', clickMin: 0, clickMax: 40, clickStep: 1);
    await pumpCoffeeDiary(tester, db: db);
    await goTo(tester, AppRoutes.grinderEdit(id));
    expect(
      tester.widget<TextFormField>(fieldOf('Max clicks')).controller?.text,
      '40',
    );
    await tapSave(tester);
    expect((await db.select(db.grinders).get()).single.clickMax, 40);
  });

  testWidgets('the reversed dial switch is saved and survives an edit', (
    tester,
  ) async {
    final db = await _open(tester, AppRoutes.grinders);
    await tapAndSettle(tester, find.byTooltip('Add grinder'));
    await typeInto(tester, 'Name', 'Odd');
    await typeInto(tester, 'Min clicks', '0');
    await typeInto(tester, 'Max clicks', '40');
    final toggle = find.widgetWithText(SwitchListTile, 'Higher number = finer');
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tapAndSettle(tester, toggle);
    await tapSave(tester);
    final g = await db.select(db.grinders).getSingle();
    expect(g.dialReversed, isTrue);

    await goTo(tester, AppRoutes.grinderEdit(g.id));
    await typeInto(tester, 'Name', 'Odd one');
    await tapSave(tester);
    final edited = await db.select(db.grinders).getSingle();
    expect((edited.name, edited.dialReversed), ('Odd one', true));
  });
}
