import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/settings/stock_view.dart';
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
    StockView view = const StockView(status: StockFilter.all),
    String query = '',
  }) async => buildStockOverview(
    coffees: await coffees.watchAll().first,
    lots: await lots.watchAll().first,
    view: view,
    query: query,
    labelOf: labelOf,
    defaultThreshold: 50,
  );

  Future<String> coffee(String name, {String? roaster, String? origin}) =>
      coffees.create(
        CoffeeDraft(
          name: name,
          roaster: roaster,
          origins: [
            if (origin != null)
              CoffeeOriginDraft(
                itemIds: {
                  CatalogKind.origin: [
                    CatalogRepository.builtInId(CatalogKind.origin, origin),
                  ],
                },
              ),
          ],
        ),
      );

  List<String> names(List<CoffeeStock> l) => [
    for (final s in l) s.view.coffee.name,
  ];

  test('inStock keeps coffees with an active lot, archived those with only '
      'archived ones, all keeps every one', () async {
    final a = await coffee('A');
    final b = await coffee('B');
    await coffee('C');
    await fx.lot(a);
    await fx.lot(b, archived: true);
    expect(names(await build(view: const StockView())), ['A']);
    expect(names(await build()), ['A', 'B', 'C']);
    const archived = StockView(status: StockFilter.archived);
    expect(names(await build(view: archived)), ['B']);
  });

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

  test('search ignores accents in the query and in the coffee', () async {
    await coffee('Caffè Nòto', roaster: 'Torrefazione Café');
    await coffee('Plain', roaster: 'Other');
    expect(names(await build(query: 'caffe no')), ['Caffè Nòto']);
    expect(names(await build(query: 'CAFÉ')), ['Caffè Nòto']);
    expect(names(await build(query: 'NÓTO')), ['Caffè Nòto']);
  });

  test('filters by origin and low stock', () async {
    final guji = await coffee('Guji', origin: 'ET');
    final sidamo = await coffee('Sidamo', origin: 'ET');
    await coffee('Huila', origin: 'CO');
    await fx.lot(guji, weight: 40);
    await fx.lot(sidamo, weight: 40, threshold: 10);
    final et = CatalogRepository.builtInId(CatalogKind.origin, 'ET');
    StockView view({bool low = false}) =>
        StockView(status: StockFilter.all, originId: et, lowStockOnly: low);
    expect(names(await build(view: view())), ['Guji', 'Sidamo']);
    expect(names(await build(view: view(low: true))), ['Guji']);
  });

  test('favorites only keeps the favourite coffees', () async {
    final a = await coffee('A');
    await coffee('B');
    await coffees.setFavorite(a, true);
    const only = StockView(status: StockFilter.all, favoritesOnly: true);
    expect(names(await build(view: only)), ['A']);
    expect(names(await build()), ['A', 'B']);
    expect(only.filterCount, 2);
  });
}
