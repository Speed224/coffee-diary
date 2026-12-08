import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/stock/altitude.dart';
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

  test('create with links and first lot', () async {
    final coffeeId = await repo.create(
      CoffeeDraft(
        name: ' Guji ',
        roaster: ' Tim ',
        origins: [
          CoffeeOriginDraft(
            region: 'Guji',
            itemIds: {
              CatalogKind.origin: [id(CatalogKind.origin, 'ET')],
              CatalogKind.process: [id(CatalogKind.process, 'natural')],
            },
          ),
        ],
        itemIds: {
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

  test(
    'label colour: stored on create and update, bad names refused',
    () async {
      final coffeeId = await repo.create(
        const CoffeeDraft(name: 'Guji', labelColor: 'sage'),
      );
      Future<String?> stored() async =>
          (await repo.watch(coffeeId).first)!.coffee.labelColor;
      expect(await stored(), 'sage');
      await repo.update(coffeeId, const CoffeeDraft(name: 'Guji'));
      expect(await stored(), isNull);
      await expectLater(
        repo.update(coffeeId, CoffeeDraft(name: 'Guji', labelColor: 'x' * 33)),
        throwsArgumentError,
      );
    },
  );

  test('altitude: stored, cleared, and checked by the one rule', () async {
    final coffeeId = await repo.create(
      const CoffeeDraft(
        name: 'Huila',
        origins: [CoffeeOriginDraft(altitude: Altitude(1800, 2100))],
      ),
    );
    Future<(int?, int?)> stored() async {
      final o = (await repo.watch(coffeeId).first)!.origins.firstOrNull?.origin;
      return (o?.altitudeMinM, o?.altitudeMaxM);
    }

    expect(await stored(), (1800, 2100));
    await repo.update(coffeeId, const CoffeeDraft(name: 'Huila'));
    expect(await stored(), (null, null));
    for (final bad in const [Altitude(2100, 1800), Altitude(0, 6001)]) {
      await expectLater(
        repo.update(
          coffeeId,
          CoffeeDraft(
            name: 'Huila',
            origins: [CoffeeOriginDraft(altitude: bad)],
          ),
        ),
        throwsRangeError,
      );
    }
    expect(await stored(), (null, null));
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

  group('origins (R20)', () {
    CoffeeOriginDraft origin(String country, {String? species, int? percent}) =>
        CoffeeOriginDraft(
          percent: percent,
          itemIds: {
            CatalogKind.origin: [id(CatalogKind.origin, country)],
            if (species != null)
              CatalogKind.species: [id(CatalogKind.species, species)],
          },
        );

    test('a blend keeps its origins in order with shares; blank ones are '
        'dropped', () async {
      final coffeeId = await repo.create(
        CoffeeDraft(
          name: 'House',
          origins: [
            origin('BR', species: 'arabica', percent: 70),
            const CoffeeOriginDraft(),
            origin('ET', species: 'robusta'),
          ],
        ),
      );
      final view = (await repo.watch(coffeeId).first)!;
      expect(view.isBlend, isTrue);
      expect(view.origins.map((o) => o.origin.position), [0, 1]);
      expect(view.origins.map((o) => o.origin.percent), [70, null]);
      expect(view.shares, [0.7, closeTo(0.3, 1e-9)]);
      expect(
        view.origins.map(
          (o) => o.items[CatalogKind.species]!.single.builtInKey,
        ),
        ['arabica', 'robusta'],
      );
      // The union keeps both countries for filters and the stock card.
      expect(view.items[CatalogKind.origin]!.map((i) => i.builtInKey), [
        'BR',
        'ET',
      ]);
    });

    test('percents over 100, and not adding up are refused, '
        'all empty is fine', () async {
      for (final bad in [
        [origin('BR', percent: 70), origin('ET', percent: 40)],
        [origin('BR', percent: 70), origin('ET', percent: 20)],
      ]) {
        await expectLater(
          repo.create(CoffeeDraft(name: 'X', origins: bad)),
          throwsA(anything),
        );
      }
      expect(await fx.db.select(fx.db.coffees).get(), isEmpty);
      final ok = await repo.create(
        CoffeeDraft(name: 'Y', origins: [origin('BR'), origin('ET')]),
      );
      expect((await repo.watch(ok).first)!.shares, [0.5, 0.5]);
    });

    test(
      'a lone filled origin next to a blank one saves with no percent',
      () async {
        final coffeeId = await repo.create(
          CoffeeDraft(
            name: 'Solo',
            origins: [origin('BR', percent: 70), const CoffeeOriginDraft()],
          ),
        );
        final view = (await repo.watch(coffeeId).first)!;
        expect(view.origins.map((o) => (o.origin.position, o.origin.percent)), [
          (0, null),
        ]);
      },
    );

    test('update replaces the origins', () async {
      final coffeeId = await repo.create(
        CoffeeDraft(name: 'Z', origins: [origin('BR'), origin('ET')]),
      );
      await repo.update(
        coffeeId,
        CoffeeDraft(
          name: 'Z',
          origins: [origin('KE', species: 'arabica')],
        ),
      );
      final view = (await repo.watch(coffeeId).first)!;
      expect(view.isBlend, isFalse);
      expect(view.items[CatalogKind.origin]!.single.builtInKey, 'KE');
      expect(await fx.db.select(fx.db.coffeeOrigins).get(), hasLength(1));
      expect(await fx.db.select(fx.db.coffeeOriginItems).get(), hasLength(2));
    });
  });
}
