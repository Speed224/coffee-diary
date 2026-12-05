import 'package:coffee_diary/core/db/repository_exceptions.dart';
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

  group('removals (ADR-0054)', () {
    Future<String> bag({int weight = 250}) async =>
        fx.lot(await fx.coffee(), weight: weight);

    test('removeGrams stores the row with trimmed reason and now', () async {
      init();
      final lot = await bag();
      clock = DateTime.utc(2026, 4, 2, 8);
      final row = await repo.removeGrams(lot, 18.5, reason: '  Gave away ');
      expect(row.lotId, lot);
      expect(row.grams, 18.5);
      expect(row.reason, 'Gave away');
      expect(row.removedAt, clock);
      expect((row.createdAt, row.updatedAt), (clock, clock));
      expect(await fx.db.select(fx.db.lotWithdrawals).get(), [row]);
      expect((await repo.removeGrams(lot, 1, reason: '  ')).reason, isNull);
      expect((await repo.removeGrams(lot, 1)).reason, isNull);
      expect(
        (await repo.removeGrams(lot, 1, reason: 'x' * 100)).reason,
        hasLength(100),
      );
    });

    test('removeGrams refuses bad values and a missing bag', () async {
      init();
      final lot = await bag();
      for (final grams in [0.0, 0.05, 1.25, double.nan, double.infinity]) {
        await expectLater(
          repo.removeGrams(lot, grams),
          throwsArgumentError,
          reason: '$grams',
        );
      }
      await expectLater(
        repo.removeGrams(lot, 100000.1),
        throwsA(isA<RangeError>()),
      );
      await expectLater(
        repo.removeGrams(lot, 1, reason: 'x' * 101),
        throwsA(isA<RangeError>()),
      );
      await repo.removeGrams(lot, 0.1);
      await repo.removeGrams(lot, 100000);
      await expectLater(
        repo.removeGrams('missing', 5),
        throwsA(isA<NotFoundException>()),
      );
      expect(await fx.db.select(fx.db.lotWithdrawals).get(), hasLength(2));
    });

    test('the reason counts characters: 100 emoji pass, 101 fail', () async {
      init();
      final lot = await bag();
      final ok = await repo.removeGrams(lot, 1, reason: '\u{2615}' * 100);
      expect(ok.reason!.runes, hasLength(100));
      await expectLater(
        repo.removeGrams(lot, 1, reason: '\u{2615}' * 101),
        throwsA(isA<RangeError>()),
      );
    });

    test('2 brews x 2 removals: the sums are not multiplied', () async {
      init();
      final lot = await bag();
      await fx.brew(lot, 18);
      await fx.brew(lot, 20);
      await repo.removeGrams(lot, 10);
      await repo.removeGrams(lot, 5.5);
      expect(await repo.remainingGrams(lot), 196.5);
      final stock = (await repo.watchAll().first).single;
      expect((stock.usedGrams, stock.withdrawnGrams), (38, 15.5));
      expect(stock.remainingGrams, 196.5);
      final choice = (await repo.watchChoices().first).single.stock;
      expect(choice.remainingGrams, 196.5);
    });

    test('removals alone, and a bag with none, read correctly', () async {
      init();
      final lot = await bag(weight: 100);
      final other = await bag(weight: 100);
      await repo.removeGrams(lot, 130);
      expect(await repo.remainingGrams(lot), -30);
      expect(await repo.remainingGrams(other), 100);
      final stocks = {for (final s in await repo.watchAll().first) s.lot.id: s};
      expect(stocks[lot]!.remainingGrams, -30);
      expect(stocks[other]!.withdrawnGrams, 0);
    });

    test('firstBrewedAt: earliest of 3 brews, no sum multiplication, moves on '
        'delete (ADR-0055)', () async {
      init();
      final lot = await bag();
      final never = await bag();
      final b1 = await fx.brew(lot, 18, brewedAt: DateTime.utc(2026, 3, 10, 8));
      await fx.brew(lot, 20, brewedAt: DateTime.utc(2026, 3, 12, 8));
      await fx.brew(lot, 22, brewedAt: DateTime.utc(2026, 3, 15, 8));
      await repo.removeGrams(lot, 10);
      await repo.removeGrams(lot, 5);
      var stocks = {for (final s in await repo.watchAll().first) s.lot.id: s};
      expect(stocks[lot]!.firstBrewedAt, DateTime.utc(2026, 3, 10, 8));
      expect(stocks[lot]!.usedGrams, 60);
      expect(stocks[lot]!.withdrawnGrams, 15);
      expect(stocks[never]!.firstBrewedAt, isNull);
      expect(
        (await repo.watchChoices().first)
            .firstWhere((c) => c.stock.lot.id == lot)
            .stock
            .firstBrewedAt,
        DateTime.utc(2026, 3, 10, 8),
      );
      await (fx.db.delete(fx.db.brews)..where((t) => t.id.equals(b1))).go();
      stocks = {for (final s in await repo.watchAll().first) s.lot.id: s};
      expect(stocks[lot]!.firstBrewedAt, DateTime.utc(2026, 3, 12, 8));
    });

    test('a removal alone opens nothing; openedDate round-trips', () async {
      init();
      final c = await fx.coffee();
      final id = await repo.insert(
        c,
        LotDraft(weightGrams: 100, openedDate: DateTime.utc(2026, 3, 2)),
      );
      expect((await fx.readLot(id)).openedDate, DateTime.utc(2026, 3, 2));
      await repo.removeGrams(id, 5);
      var stock = (await repo.watchAll().first).single;
      expect(stock.firstBrewedAt, isNull);
      expect(stock.effectiveOpenedDate, DateTime.utc(2026, 3, 2));
      await repo.update(id, const LotDraft(weightGrams: 100));
      expect((await fx.readLot(id)).openedDate, isNull);
      stock = (await repo.watchAll().first).single;
      expect(stock.effectiveOpenedDate, isNull);
      await repo.update(
        id,
        LotDraft(weightGrams: 100, openedDate: DateTime.utc(2026, 3, 9)),
      );
      expect((await fx.readLot(id)).openedDate, DateTime.utc(2026, 3, 9));
    });

    test('watchAll re-emits when a removal is added and deleted', () async {
      init();
      final lot = await bag();
      final seen = <double>[];
      final sub = repo.watchAll().listen(
        (all) => seen.add(all.single.remainingGrams),
      );
      await pumpEventQueue();
      final row = await repo.removeGrams(lot, 50);
      await pumpEventQueue();
      await repo.deleteWithdrawal(row.id);
      await pumpEventQueue();
      await sub.cancel();
      expect(seen, [250, 200, 250]);
    });

    test('watchWithdrawals: this bag only, newest first', () async {
      init();
      final lot = await bag();
      final other = await bag();
      clock = DateTime.utc(2026, 4, 1);
      final first = await repo.removeGrams(lot, 1);
      clock = DateTime.utc(2026, 4, 3);
      final third = await repo.removeGrams(lot, 3);
      clock = DateTime.utc(2026, 4, 2);
      final second = await repo.removeGrams(lot, 2);
      await repo.removeGrams(other, 9);
      expect(await repo.watchWithdrawals(lot).first, [third, second, first]);
    });

    test('deleteWithdrawal returns the row; restore puts it back', () async {
      init();
      final lot = await bag();
      final row = await repo.removeGrams(lot, 18, reason: 'Spilled');
      expect(await repo.deleteWithdrawal(row.id), row);
      expect(await repo.deleteWithdrawal(row.id), isNull);
      expect(await repo.remainingGrams(lot), 250);
      clock = DateTime.utc(2027);
      await repo.restoreWithdrawal(row);
      expect(await fx.db.select(fx.db.lotWithdrawals).get(), [row]);
      expect(await repo.remainingGrams(lot), 232);
    });

    test('a bag delete cascades its removals; brews still block', () async {
      init();
      final lot = await bag();
      final blocked = await bag();
      await repo.removeGrams(lot, 5);
      await repo.removeGrams(blocked, 5);
      await fx.brew(blocked, 18);
      await repo.delete(lot);
      expect(
        (await fx.db.select(fx.db.lotWithdrawals).get()).map((w) => w.lotId),
        [blocked],
      );
      await expectLater(
        repo.delete(blocked),
        throwsA(isA<StockInUseException>()),
      );
      expect(await fx.db.select(fx.db.lotWithdrawals).get(), hasLength(1));
    });

    test('a coffee delete cascades its bags removals', () async {
      init();
      final coffee = await fx.coffee();
      final lot = await fx.lot(coffee);
      await repo.removeGrams(lot, 5);
      await (fx.db.delete(
        fx.db.coffees,
      )..where((c) => c.id.equals(coffee))).go();
      expect(await fx.db.select(fx.db.lotWithdrawals).get(), isEmpty);
    });
  });
}
