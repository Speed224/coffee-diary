import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/maintenance/maintenance_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart';
import '../../helpers/fake_reminder_scheduler.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

// Maintenance list and form at phone size (spec r19 §3.5.4).

LinearProgressIndicator _bar(WidgetTester tester) => tester
    .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));

void main() {
  testWidgets('the list shows state, Done today resets it, Undo restores', (
    tester,
  ) async {
    usePhoneView(tester);
    final db = createTestDb();
    final repo = MaintenanceRepository(db);
    final old = DateTime.now().subtract(const Duration(days: 40)).toUtc();
    final item = await repo.insert(
      MaintenanceDraft(name: 'Descale', intervalDays: 30, lastDoneAt: old),
    );
    await pumpCoffeeDiary(tester, db: db);
    await goTo(tester, AppRoutes.maintenance);

    expect(find.text('Descale'), findsOneWidget);
    expect(find.text('every 30 days · 10 days overdue'), findsOneWidget);
    expect(_bar(tester).value, 1); // overdue: a full bar
    await tapText(tester, 'Done today');
    expect(find.text('Descale: done today'), findsOneWidget);
    expect(find.text('every 30 days · due in 30 days'), findsOneWidget);
    expect(_bar(tester).value, 0);
    expect(find.text('Done today'), findsNothing); // no longer due

    await tapText(tester, 'Undo');
    expect(find.text('every 30 days · 10 days overdue'), findsOneWidget);
    final stored = (await repo.watchAll(DateTime.now).first).single.item;
    expect(stored.id, item.id);
    expect(stored.lastDoneAt.difference(old).inSeconds, 0);
  });

  testWidgets('a kg row shows the ground weight; delete asks first', (
    tester,
  ) async {
    usePhoneView(tester);
    final db = createTestDb();
    final fx = Fixtures(db);
    final grinder = await fx.grinder(name: 'Comandante');
    final lot = await fx.lot(await fx.coffee());
    final repo = MaintenanceRepository(db);
    final done = DateTime.now().subtract(const Duration(days: 2)).toUtc();
    await repo.insert(
      MaintenanceDraft(
        name: 'Clean burrs',
        grinderId: grinder,
        intervalGrams: 5000,
        lastDoneAt: done,
      ),
    );
    await fx.brew(lot, 18, grinderId: grinder, brewedAt: DateTime.now());
    await fx.brew(lot, 20, grinderId: grinder, brewedAt: DateTime.now());
    await pumpCoffeeDiary(tester, db: db);
    await goTo(tester, AppRoutes.maintenance);

    expect(
      find.text('Comandante · every 5 kg · 38 g of 5.0 kg'),
      findsOneWidget,
    );
    expect(_bar(tester).value, closeTo(38 / 5000, 1e-9));
    await tapAndSettle(tester, find.byIcon(Icons.more_vert));
    await tapText(tester, 'Delete');
    expect(find.text('Delete this maintenance?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('No maintenance yet'), findsOneWidget);
  });

  testWidgets('the form: kg needs a grinder, then saves and asks permission', (
    tester,
  ) async {
    usePhoneView(tester);
    final db = createTestDb();
    final grinder = await Fixtures(db).grinder(name: 'Niche');
    final scheduler = FakeReminderScheduler();
    await pumpCoffeeDiary(tester, db: db, scheduler: scheduler);
    await goTo(tester, AppRoutes.maintenanceNew);

    await typeInto(tester, 'Name', 'Clean burrs');
    await tapText(tester, 'kg ground');
    await typeInto(tester, 'Every', '2.5');
    await tapSave(tester);
    expect(find.text('Pick the grinder that grinds them'), findsOneWidget);
    expect(scheduler.requests, 0);

    await tapPicker(tester, 'Grinder');
    await tapText(tester, 'Niche');
    expect(find.text('Pick the grinder that grinds them'), findsNothing);
    await tapSave(tester);

    final saved = (await MaintenanceRepository(
      db,
    ).watchAll(DateTime.now).first).single.item;
    expect(saved.name, 'Clean burrs');
    expect(saved.intervalGrams, 2500);
    expect(saved.grinderId, grinder);
    expect(scheduler.requests, 1);
    expect(find.text('New maintenance'), findsNothing); // the form closed
  });

  testWidgets('Settings > Equipment opens the maintenance list', (
    tester,
  ) async {
    usePhoneView(tester);
    await pumpCoffeeDiary(tester);
    await tapNavDestination(tester, 'Settings');
    await tester.scrollUntilVisible(
      find.text('Maintenance'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tapText(tester, 'Maintenance');
    expect(find.text('No maintenance yet'), findsOneWidget);
  });
}
