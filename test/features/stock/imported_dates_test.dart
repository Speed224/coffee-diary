import 'dart:convert';

import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:coffee_diary/features/stock/ui/widgets/lot_tile.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/data_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';
import '../../helpers/transfer.dart';

void main() {
  // M2 L6: an imported backup may hold dates before the picker's 2000 floor.
  testWidgets('a bag with an imported 1998 roast date opens, shows and keeps '
      'its date', (t) async {
    useTallView(t);
    final db = createTestDb();
    final json = v5Json();
    rowsOf(json, 'lots').first['roastDate'] = '1998-05-20T00:00:00.000Z';
    rowsOf(json, 'lots').first['purchaseDate'] = '1999-12-31T00:00:00.000Z';
    await t.runAsync(() => replaceWith(db, jsonEncode(json)));
    await pumpCoffeeDiary(t, db: db);
    await tapNavDestination(t, 'Stock');
    await t.tap(find.text('Yirgacheffe'));
    await t.pumpAndSettle();
    await t.tap(find.byType(LotTile));
    await t.pumpAndSettle();
    expect(find.text('Edit bag'), findsOneWidget);
    expect(find.text('May 20, 1998'), findsOneWidget);
    // Opening the picker must not assert; cancelling must not clamp.
    await t.tap(find.widgetWithText(PickerField, 'Roast date'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Cancel'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.text('May 20, 1998'), findsOneWidget);
    expect(find.text('Dec 31, 1999'), findsOneWidget);
    await t.tap(find.widgetWithText(PickerField, 'Purchase date'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    final lot = (await t.runAsync(() => Fixtures(db).readLot('lot-1')))!;
    expect(lot.roastDate, DateTime.utc(1998, 5, 20));
    expect(lot.purchaseDate, DateTime.utc(1999, 12, 31));
  });
}
