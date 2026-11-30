import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/core/stock/stock_math.dart';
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

  test('remaining rounds float noise to 0.1 g', () async {
    init();
    final lot = await fx.lot(await fx.coffee(), weight: 10);
    await fx.brew(lot, 0.1);
    await fx.brew(lot, 0.2);
    expect(await repo.remainingGrams(lot), 9.7);
  });

  test('watchAll aggregates per lot and emits on a new brew', () async {
    init();
    final c = await fx.coffee();
    final a = await fx.lot(c, weight: 100);
    final b = await fx.lot(c, weight: 200);
    await fx.brew(a, 10);
    await fx.brew(a, 15);
    final emissions = <Map<String, double>>[];
    final sub = repo.watchAll().listen(
      (l) => emissions.add({for (final s in l) s.lot.id: s.remainingGrams}),
    );
    await pumpEventQueue();
    expect(emissions.last, {a: 75, b: 200});
    await fx.brew(b, 50);
    await pumpEventQueue();
    expect(emissions.last, {a: 75, b: 150});
    await sub.cancel();
  });

  test('watchAll agrees with remainingGrams', () async {
    init();
    final lot = await fx.lot(await fx.coffee(), weight: 30);
    await fx.brew(lot, 12.34);
    final all = await repo.watchAll().first;
    expect(all.single.remainingGrams, await repo.remainingGrams(lot));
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

  test('validation bounds', () async {
    init();
    final c = await fx.coffee();
    expect(
      () => repo.insert(c, const LotDraft(weightGrams: 0)),
      throwsRangeError,
    );
    expect(
      () => repo.insert(c, const LotDraft(weightGrams: 100001)),
      throwsRangeError,
    );
    expect(
      () => repo.insert(
        c,
        const LotDraft(weightGrams: 1, lowStockThresholdGrams: 5001),
      ),
      throwsRangeError,
    );
    expect(
      () => repo.insert(
        c,
        const LotDraft(weightGrams: 1, lowStockThresholdGrams: -1),
      ),
      throwsRangeError,
    );
    expect(
      () => repo.insert(c, const LotDraft(weightGrams: 1, price: -0.01)),
      throwsArgumentError,
    );
    // boundaries are accepted
    await repo.insert(c, const LotDraft(weightGrams: 1, price: 0));
    await repo.insert(
      c,
      const LotDraft(weightGrams: 100000, lowStockThresholdGrams: 5000),
    );
  });

  test('update replaces fields and bumps updatedAt, not createdAt', () async {
    init();
    final c = await fx.coffee();
    final id = await repo.insert(
      c,
      const LotDraft(weightGrams: 250, price: 10, notes: 'x'),
    );
    clock = DateTime.utc(2026, 5);
    await repo.update(id, const LotDraft(weightGrams: 300));
    final lot = await fx.readLot(id);
    expect(lot.weightGrams, 300);
    expect(lot.price, isNull);
    expect(lot.notes, isNull);
    expect(lot.createdAt, DateTime.utc(2026, 4));
    expect(lot.updatedAt, DateTime.utc(2026, 5));
  });

  test('archive and unarchive bump updatedAt', () async {
    init();
    final id = await fx.lot(await fx.coffee());
    clock = DateTime.utc(2026, 6);
    await repo.setArchived(id, true);
    var lot = await fx.readLot(id);
    expect(lot.archived, isTrue);
    expect(lot.updatedAt, DateTime.utc(2026, 6));
    clock = DateTime.utc(2026, 7);
    await repo.setArchived(id, false);
    lot = await fx.readLot(id);
    expect(lot.archived, isFalse);
    expect(lot.updatedAt, DateTime.utc(2026, 7));
  });

  test('delete removes a lot without brews', () async {
    init();
    final id = await fx.lot(await fx.coffee());
    await repo.delete(id);
    expect(await repo.watchAll().first, isEmpty);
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

  test('status via LotStock from watchAll (empty lot is finished)', () async {
    init();
    final lot = await fx.lot(await fx.coffee(), weight: 20);
    await fx.brew(lot, 20);
    final s = (await repo.watchAll().first).single;
    expect(s.statusWith(50), StockStatus.finished);
  });

  test('price must be finite and at most 1,000,000', () async {
    init();
    final c = await fx.coffee();
    for (final bad in [double.nan, double.infinity, double.negativeInfinity]) {
      expect(
        () => repo.insert(c, LotDraft(weightGrams: 1, price: bad)),
        throwsArgumentError,
      );
    }
    expect(
      () => repo.insert(c, const LotDraft(weightGrams: 1, price: 1000000.01)),
      throwsArgumentError,
    );
    final lot = await repo.insert(
      c,
      const LotDraft(weightGrams: 1, price: 1000000),
    );
    expect(
      () => repo.update(lot, const LotDraft(weightGrams: 1, price: 1e300)),
      throwsArgumentError,
    );
    expect(
      () => repo.update(lot, const LotDraft(weightGrams: 1, price: double.nan)),
      throwsArgumentError,
    );
  });
}
