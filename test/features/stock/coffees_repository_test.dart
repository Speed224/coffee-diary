import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/features/stock/data/coffees_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  late Fixtures fx;
  late CoffeesRepository repo;
  var clock = DateTime.utc(2026, 4);

  String id(CatalogKind k, String key) => CatalogRepository.builtInId(k, key);

  setUp(() {
    clock = DateTime.utc(2026, 4);
    final db = createTestDb();
    fx = Fixtures(db);
    repo = CoffeesRepository(db, now: () => clock);
  });

  Future<List<String>> linkIds(String coffeeId) async {
    final rows = await fx.db.select(fx.db.coffeeCatalogItems).get();
    return [
      for (final r in rows)
        if (r.coffeeId == coffeeId) r.itemId,
    ]..sort();
  }

  test('create with links and first lot', () async {
    final coffeeId = await repo.create(
      CoffeeDraft(
        name: ' Guji ',
        roaster: ' Tim ',
        region: 'Guji',
        itemIds: {
          CatalogKind.origin: [id(CatalogKind.origin, 'ET')],
          CatalogKind.process: [id(CatalogKind.process, 'natural')],
          CatalogKind.flavor: [
            id(CatalogKind.flavor, 'blueberry'),
            id(CatalogKind.flavor, 'jasmine'),
          ],
        },
      ),
      firstLot: const LotDraft(weightGrams: 250),
    );
    final view = (await repo.watch(coffeeId).first)!;
    expect(view.coffee.name, 'Guji');
    expect(view.coffee.roaster, 'Tim');
    expect(view.coffee.createdAt, clock);
    expect(view.items[CatalogKind.origin]!.single.builtInKey, 'ET');
    expect(view.items[CatalogKind.flavor], hasLength(2));
    expect(view.items.containsKey(CatalogKind.variety), isFalse);
    final lots = await fx.db.select(fx.db.lots).get();
    expect(lots.single.coffeeId, coffeeId);
    expect(lots.single.weightGrams, 250);
  });

  test('blank name is rejected and nothing is written', () async {
    expect(
      () => repo.create(
        const CoffeeDraft(name: '  '),
        firstLot: const LotDraft(weightGrams: 10),
      ),
      throwsArgumentError,
    );
    expect(await fx.db.select(fx.db.coffees).get(), isEmpty);
    expect(await fx.db.select(fx.db.lots).get(), isEmpty);
  });

  test('invalid first lot rolls the whole create back', () async {
    await expectLater(
      repo.create(
        const CoffeeDraft(name: 'X'),
        firstLot: const LotDraft(weightGrams: 0),
      ),
      throwsRangeError,
    );
    expect(await fx.db.select(fx.db.coffees).get(), isEmpty);
  });

  test('update replaces fields and links, bumps updatedAt', () async {
    final coffeeId = await repo.create(
      CoffeeDraft(
        name: 'A',
        roaster: 'R',
        itemIds: {
          CatalogKind.origin: [id(CatalogKind.origin, 'ET')],
          CatalogKind.flavor: [id(CatalogKind.flavor, 'jasmine')],
        },
      ),
    );
    clock = DateTime.utc(2026, 5);
    await repo.update(
      coffeeId,
      CoffeeDraft(
        name: 'B',
        itemIds: {
          CatalogKind.origin: [id(CatalogKind.origin, 'KE')],
        },
      ),
    );
    final c = (await repo.watch(coffeeId).first)!;
    expect(c.coffee.name, 'B');
    expect(c.coffee.roaster, isNull);
    expect(c.coffee.createdAt, DateTime.utc(2026, 4));
    expect(c.coffee.updatedAt, DateTime.utc(2026, 5));
    expect(await linkIds(coffeeId), [id(CatalogKind.origin, 'KE')]);
    expect(c.items.containsKey(CatalogKind.flavor), isFalse);
  });

  test('delete cascades lots and links but keeps catalog items', () async {
    final coffeeId = await repo.create(
      CoffeeDraft(
        name: 'A',
        itemIds: {
          CatalogKind.origin: [id(CatalogKind.origin, 'ET')],
        },
      ),
      firstLot: const LotDraft(weightGrams: 100),
    );
    final other = await repo.create(
      CoffeeDraft(
        name: 'Keep',
        itemIds: {
          CatalogKind.origin: [id(CatalogKind.origin, 'ET')],
        },
      ),
      firstLot: const LotDraft(weightGrams: 100),
    );
    final catalogBefore = (await fx.db.select(fx.db.catalogItems).get()).length;
    await repo.delete(coffeeId);
    expect(await linkIds(coffeeId), isEmpty);
    expect(await linkIds(other), hasLength(1));
    final lots = await fx.db.select(fx.db.lots).get();
    expect(lots.map((l) => l.coffeeId), [other]);
    expect(
      (await fx.db.select(fx.db.catalogItems).get()).length,
      catalogBefore,
    );
  });

  test('delete is blocked when any lot has brews', () async {
    final coffeeId = await repo.create(
      const CoffeeDraft(name: 'A'),
      firstLot: const LotDraft(weightGrams: 100),
    );
    await repo.create(const CoffeeDraft(name: 'B'));
    final lot = (await fx.db.select(fx.db.lots).get()).single.id;
    await fx.brew(lot, 18);
    await expectLater(
      repo.delete(coffeeId),
      throwsA(isA<StockInUseException>()),
    );
    expect(await fx.db.select(fx.db.coffees).get(), hasLength(2));
    expect(await fx.db.select(fx.db.lots).get(), hasLength(1));
  });
}
