import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_label_index.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/coffee_link/coffee_link.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/stock/altitude.dart';
import 'package:coffee_diary/core/stock/label_color.dart';
import 'package:coffee_diary/features/stock/data/coffee_link_import.dart';
import 'package:coffee_diary/features/stock/data/coffees_repository.dart';
import 'package:drift/drift.dart' show Table, TableInfo;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late CoffeesRepository coffees;
  late CatalogRepository catalog;
  late CoffeeLinkImporter importer;

  setUp(() {
    db = createTestDb();
    coffees = CoffeesRepository(db);
    catalog = CatalogRepository(db);
    importer = CoffeeLinkImporter(
      db,
      coffees,
      catalog,
      builtInLabelIndex([
        for (final l in AppLocalizations.supportedLocales)
          lookupAppLocalizations(l),
      ]),
    );
  });

  Future<int> count(TableInfo<Table, dynamic> t) async =>
      (await db.select(t).get()).length;

  String id(CatalogKind k, String key) => CatalogRepository.builtInId(k, key);

  const full = CoffeeLink(
    name: 'Guji',
    roaster: 'Tim',
    origin: CoffeeLinkValue.builtIn('ET'),
    region: 'Guji',
    farm: 'Hambela',
    altitude: Altitude(1900, 2200),
    process: CoffeeLinkValue.builtIn('washed'),
    roastLevel: CoffeeLinkValue.builtIn('light'),
    varieties: [CoffeeLinkValue.builtIn('ethiopianLandrace')],
    flavors: [
      CoffeeLinkValue.builtIn('peach'),
      CoffeeLinkValue.builtIn('jasmine'),
    ],
    labelColor: LabelColor.sage,
  );

  test('built-in keys map to built-in ids, apply creates one coffee', () async {
    final newId = await importer.apply(full);
    final view = (await coffees.watch(newId).first)!;
    expect(view.coffee.name, 'Guji');
    expect(view.coffee.altitudeMinM, 1900);
    expect(view.coffee.labelColor, 'sage');
    expect(
      view.items[CatalogKind.origin]!.single.id,
      id(CatalogKind.origin, 'ET'),
    );
    expect(view.items[CatalogKind.process]!.single.builtInKey, 'washed');
    expect(view.items[CatalogKind.flavor], hasLength(2));
    expect(await count(db.coffees), 1);
    expect(await count(db.lots), 0);
  });

  test('no colour in the link stores null', () async {
    final newId = await importer.apply(const CoffeeLink(name: 'Plain'));
    expect((await coffees.watch(newId).first)!.coffee.labelColor, isNull);
  });

  test('plan writes nothing and lists the new values', () async {
    const link = CoffeeLink(
      name: 'X',
      process: CoffeeLinkValue.custom('Lavato'),
      varieties: [
        CoffeeLinkValue.custom('Geisha 1931'),
        CoffeeLinkValue.builtIn('pinkBourbon'),
      ],
      flavors: [CoffeeLinkValue.builtIn('zzzUnknown')],
    );
    final customs = await count(db.catalogItems);
    final plan = await importer.plan(link, partial: true);
    expect(await count(db.catalogItems), customs);
    expect(await count(db.coffees), 0);
    expect(plan.partial, isTrue);
    expect(plan.newValues, ['Geisha 1931', 'Zzz unknown']);
    expect(plan.preview.coffee.id, '');
    expect(
      plan.preview.items[CatalogKind.process]!.single.builtInKey,
      'washed',
    );
    expect(plan.existingCoffeeId, isNull);
  });

  test(
    'labels resolve: other-locale built-in, existing custom, new custom',
    () async {
      final mine = await catalog.createCustom(
        CatalogKind.variety,
        'Geisha 1931',
      );
      final before = await count(db.catalogItems);
      final newId = await importer.apply(
        const CoffeeLink(
          name: 'X',
          process: CoffeeLinkValue.custom('lavato'),
          varieties: [
            CoffeeLinkValue.custom('GEISHA 1931'),
            CoffeeLinkValue.custom('Sidra'),
          ],
          flavors: [
            CoffeeLinkValue.custom('Toasty'),
            CoffeeLinkValue.custom('toasty'),
          ],
        ),
      );
      final view = (await coffees.watch(newId).first)!;
      expect(
        view.items[CatalogKind.process]!.single.id,
        id(CatalogKind.process, 'washed'),
      );
      expect(view.items[CatalogKind.variety]!.map((i) => i.id).toSet(), {
        mine.id,
        id(CatalogKind.variety, 'sidra'),
      });
      expect(view.items[CatalogKind.flavor], hasLength(1));
      expect(view.items[CatalogKind.flavor]!.single.label, 'Toasty');
      expect(await count(db.catalogItems), before + 1);
    },
  );

  test(
    'duplicate by folded name and roaster, a copy is still allowed',
    () async {
      final first = await importer.apply(
        const CoffeeLink(name: 'Café Uno', roaster: 'Tim'),
      );
      const same = CoffeeLink(name: 'cafe UNO', roaster: 'tim');
      expect((await importer.plan(same)).existingCoffeeId, first);
      expect(
        (await importer.plan(const CoffeeLink(name: 'Café Uno')))
            .existingCoffeeId,
        isNull,
      );
      await importer.apply(same);
      expect(await count(db.coffees), 2);
    },
  );
}
