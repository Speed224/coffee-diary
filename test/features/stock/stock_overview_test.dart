import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/features/stock/data/coffees_repository.dart';
import 'package:coffee_diary/features/stock/data/stock_overview.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  late Fixtures fx;
  late CoffeesRepository coffees;
  late LotsRepository lots;

  setUp(() {
    final db = createTestDb();
    fx = Fixtures(db);
    coffees = CoffeesRepository(db);
    lots = LotsRepository(db);
  });

  // Fake localized labels: built-ins in "Italian", customs as typed.
  String labelOf(CatalogItem i) =>
      i.label ?? (i.builtInKey == 'ET' ? 'Etiopia' : i.builtInKey!);

  Future<List<CoffeeStock>> build({
    StockFilter filter = StockFilter.all,
    String query = '',
  }) async => buildStockOverview(
    coffees: await coffees.watchAll().first,
    lots: await lots.watchAll().first,
    filter: filter,
    query: query,
    labelOf: labelOf,
  );

  Future<String> coffee(String name, {String? roaster, String? origin}) =>
      coffees.create(
        CoffeeDraft(
          name: name,
          roaster: roaster,
          itemIds: {
            if (origin != null)
              CatalogKind.origin: [
                CatalogRepository.builtInId(CatalogKind.origin, origin),
              ],
          },
        ),
      );

  List<String> names(List<CoffeeStock> l) => [
    for (final s in l) s.view.coffee.name,
  ];

  test(
    'inStock keeps only coffees with an active lot; all keeps every one',
    () async {
      final a = await coffee('A');
      final b = await coffee('B');
      await coffee('C');
      await fx.lot(a);
      await fx.lot(b, archived: true);
      expect(names(await build(filter: StockFilter.inStock)), ['A']);
      expect(names(await build()), ['A', 'B', 'C']);
    },
  );

  test(
    'finished (0 left) but unarchived lot still counts as in stock',
    () async {
      final a = await coffee('A');
      final lot = await fx.lot(a, weight: 10);
      await fx.brew(lot, 10);
      expect(names(await build(filter: StockFilter.inStock)), ['A']);
    },
  );

  test(
    'search matches roaster, name and localized origin, case-insensitively',
    () async {
      await coffee('Guji', roaster: 'Tim Wendelboe', origin: 'ET');
      await coffee('Huila', roaster: 'Other', origin: 'CO');
      expect(names(await build(query: 'WENDEL')), ['Guji']);
      expect(names(await build(query: 'huil')), ['Huila']);
      expect(names(await build(query: 'etiop')), ['Guji']);
      expect(names(await build(query: 'zzz')), isEmpty);
      expect(names(await build(query: '  ')), hasLength(2));
    },
  );

  test('active lots: oldest roast first, null last, then createdAt', () async {
    final a = await coffee('A');
    final late = await fx.lot(a, roastDate: DateTime.utc(2026, 3, 10));
    final early = await fx.lot(a, roastDate: DateTime.utc(2026, 1, 5));
    final noDateOld = await fx.lot(a, createdAt: DateTime.utc(2026, 1));
    final noDateNew = await fx.lot(a, createdAt: DateTime.utc(2026, 2));
    final s = (await build()).single;
    expect(
      [for (final l in s.active) l.lot.id],
      [early, late, noDateOld, noDateNew],
    );
  });
}
