import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  late Fixtures fx;
  late LotsRepository repo;
  var clock = DateTime.utc(2026, 4);

  setUp(() {
    clock = DateTime.utc(2026, 4);
  });

  void init() {
    final db = createTestDb();
    fx = Fixtures(db);
    repo = LotsRepository(db, now: () => clock);
  }

  test('remaining with no brews, with brews and negative', () async {
    init();
    final c = await fx.coffee();
    final lot = await fx.lot(c, weight: 250);
    expect(await repo.remainingGrams(lot), 250);
    await fx.brew(lot, 18);
    await fx.brew(lot, 18.2);
    expect(await repo.remainingGrams(lot), 213.8);
    await fx.brew(lot, 300);
    expect(await repo.remainingGrams(lot), -86.2);
  });

  test('insert stores fields, trims notes and blanks to null', () async {
    init();
    final c = await fx.coffee();
    final id = await repo.insert(
      c,
      LotDraft(
        weightGrams: 250,
        roastDate: DateTime.utc(2026, 3, 20),
        price: 12.5,
        lowStockThresholdGrams: 0,
        notes: '   ',
      ),
    );
    final lot = await fx.readLot(id);
    expect(lot.coffeeId, c);
    expect(lot.weightGrams, 250);
    expect(lot.roastDate, DateTime.utc(2026, 3, 20));
    expect(lot.purchaseDate, isNull);
    expect(lot.price, 12.5);
    expect(lot.lowStockThresholdGrams, 0);
    expect(lot.notes, isNull);
    expect(lot.archived, isFalse);
    expect(lot.createdAt, clock);
    expect(lot.updatedAt, clock);
  });

  test(
    'delete with brews throws StockInUseException and keeps the lot',
    () async {
      init();
      final id = await fx.lot(await fx.coffee());
      await fx.brew(id, 18);
      await expectLater(repo.delete(id), throwsA(isA<StockInUseException>()));
      expect(await repo.watchAll().first, hasLength(1));
    },
  );
}
