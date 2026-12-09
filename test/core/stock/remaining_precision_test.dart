import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/core/stock/stock_math.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  group('status at one-decimal precision', () {
    test('0.4 g left is low, not finished', () {
      expect(stockStatusOf(0.4, 50), StockStatus.low);
      expect(stockStatusOf(0.4, 0), StockStatus.ok);
    });

    test('a floating-point leftover counts as finished', () {
      var used = 0.0;
      for (var i = 0; i < 2500; i++) {
        used += 0.1; // 250 with accumulated fp error
      }
      final stock = LotStock(
        lot: _lot(250),
        usedGrams: used,
        withdrawnGrams: 1e-9,
      );
      expect(stock.remainingGrams, 0);
      expect(stock.statusWith(50), StockStatus.finished);
    });

    test('crossedDepletion only when the bag reaches zero', () {
      expect(crossedDepletion(12.4, 0.4), isFalse);
      expect(crossedDepletion(0.4, 0.0), isTrue);
    });
  });

  group('repository and depletion', () {
    late Fixtures fx;
    late LotsRepository lots;
    late String lot;

    DepletionService service({required bool auto}) =>
        DepletionService(lots, fx.db, autoArchive: () => auto);

    setUp(() async {
      final db = createTestDb();
      fx = Fixtures(db);
      lots = LotsRepository(db);
      lot = await fx.lot(await fx.coffee(), weight: 250);
      await fx.brew(lot, 100.3);
      await fx.brew(lot, 137.3); // 12.4 left
    });

    test('remainingGrams is rounded to 0.1 g', () async {
      expect(await lots.remainingGrams(lot), 12.4);
      await lots.removeGrams(lot, 12.4);
      expect(await lots.remainingGrams(lot), 0);
    });

    test('auto-archive only when the last grams go', () async {
      final auto = service(auto: true);
      final first = await auto.track({lot}, () => lots.removeGrams(lot, 12));
      expect(first.isEmpty, isTrue);
      expect(await lots.remainingGrams(lot), 0.4);
      expect((await fx.readLot(lot)).archived, isFalse);

      final last = await auto.track({lot}, () => lots.removeGrams(lot, 0.4));
      expect(last.archived, [lot]);
      expect((await fx.readLot(lot)).archived, isTrue);
    });

    test('with auto-archive off the last grams propose instead', () async {
      final manual = service(auto: false);
      final first = await manual.track({lot}, () => lots.removeGrams(lot, 12));
      expect(first.isEmpty, isTrue);
      final last = await manual.track({lot}, () => lots.removeGrams(lot, 0.4));
      expect(last.proposed, [lot]);
      expect(last.archived, isEmpty);
      expect((await fx.readLot(lot)).archived, isFalse);
    });
  });
}

Lot _lot(int weight) => Lot(
  id: 'l',
  coffeeId: 'c',
  weightGrams: weight,
  archived: false,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);
