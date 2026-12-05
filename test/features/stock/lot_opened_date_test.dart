import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/stock/stock_math.dart';
import 'package:coffee_diary/core/utils/dates.dart';
import 'package:coffee_diary/features/stock/ui/lot_form_screen.dart';
import 'package:coffee_diary/features/stock/ui/widgets/lot_fields.dart';
import 'package:coffee_diary/features/stock/ui/widgets/lot_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

// R18: the bag form's opened date and "opened N days ago" on the tile.
void main() {
  Lot lot({DateTime? opened, DateTime? roast, bool archived = false}) => Lot(
    id: 'l',
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
    coffeeId: 'c',
    weightGrams: 250,
    archived: archived,
    openedDate: opened,
    roastDate: roast,
  );

  group('controller', () {
    test('a new bag has no opened date (no today default)', () {
      final c = LotFieldsController()..weight.text = '250';
      addTearDown(c.dispose);
      expect(c.openedDate, isNull);
      expect(c.toDraft()!.openedDate, isNull);
    });

    test('editing loads it, the setter notifies, clearing saves null', () {
      final c = LotFieldsController(
        lot: lot(opened: DateTime.utc(2026, 11, 25)),
      );
      addTearDown(c.dispose);
      var notified = 0;
      c.addListener(() => notified++);
      expect(c.toDraft()!.openedDate, DateTime.utc(2026, 11, 25));
      c.openedDate = null;
      expect(notified, 1);
      expect(c.toDraft()!.openedDate, isNull);
    });
  });

  group('fields', () {
    Future<void> pumpFields(
      WidgetTester tester,
      DateTime? firstBrewedAt,
    ) async {
      useTallView(tester);
      final c = LotFieldsController();
      addTearDown(c.dispose);
      await pumpApp(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: LotFields(
              controller: c,
              weightRequired: false,
              firstBrewedAt: firstBrewedAt,
            ),
          ),
        ),
      );
    }

    testWidgets('empty field with brews: first-brew hint and helper', (
      tester,
    ) async {
      await pumpFields(tester, DateTime(2026, 11, 28, 9).toUtc());
      expect(find.text('Date opened'), findsOneWidget);
      expect(find.text('First brew: Nov 28, 2026'), findsOneWidget);
      expect(
        find.text('If empty, the day of the first brew counts.'),
        findsOneWidget,
      );
    });

    testWidgets('a bag with no brew has the helper but no hint', (
      tester,
    ) async {
      await pumpFields(tester, null);
      expect(find.textContaining('First brew:'), findsNothing);
      expect(
        find.text('If empty, the day of the first brew counts.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('the form passes the bag\'s first brew to its field', (
    tester,
  ) async {
    final db = createTestDb();
    final fx = Fixtures(db);
    final lotId = await fx.lot(await fx.coffee());
    await fx.brew(lotId, 20); // brewed at fixtureTime (2026-03-01)
    useTallView(tester);
    await pumpApp(tester, LotFormScreen(lotId: lotId), db: db);
    expect(find.text('First brew: Mar 1, 2026'), findsOneWidget);
  });

  group('tile', () {
    final today = calendarDateUtc(DateTime.now());
    final opened = today.subtract(const Duration(days: 7));

    Future<void> pumpTile(
      WidgetTester tester,
      LotStock stock, {
      int threshold = 50,
    }) => pumpApp(
      tester,
      Scaffold(
        body: LotTile(stock: stock, threshold: threshold),
      ),
      settings: const AppSettings(),
    );

    testWidgets('active bag with coffee left shows "opened N days ago"', (
      tester,
    ) async {
      await pumpTile(tester, LotStock(lot: lot(opened: opened), usedGrams: 10));
      expect(find.text('opened 7 days ago'), findsOneWidget);
    });

    testWidgets('joins the roast age line', (tester) async {
      await pumpTile(
        tester,
        LotStock(
          lot: lot(
            opened: today,
            roast: today.subtract(const Duration(days: 3)),
          ),
          usedGrams: 10,
        ),
      );
      expect(find.textContaining(' · opened today'), findsOneWidget);
    });

    testWidgets('derived from the first brew when nothing is stored', (
      tester,
    ) async {
      await pumpTile(
        tester,
        LotStock(
          lot: lot(),
          usedGrams: 10,
          firstBrewedAt: DateTime.now()
              .subtract(const Duration(days: 2))
              .toUtc(),
        ),
      );
      expect(find.text('opened 2 days ago'), findsOneWidget);
    });

    testWidgets('hidden for finished, overdrawn, archived and no date', (
      tester,
    ) async {
      for (final stock in [
        LotStock(lot: lot(opened: opened), usedGrams: 250),
        LotStock(lot: lot(opened: opened), usedGrams: 300),
        LotStock(lot: lot(opened: opened, archived: true), usedGrams: 10),
        LotStock(lot: lot(), usedGrams: 10),
      ]) {
        await pumpTile(tester, stock);
        expect(find.textContaining('opened'), findsNothing);
      }
    });

    testWidgets('a low bag still shows it', (tester) async {
      await pumpTile(
        tester,
        LotStock(lot: lot(opened: opened), usedGrams: 230),
      );
      expect(find.text('opened 7 days ago'), findsOneWidget);
    });
  });
}
