import 'dart:convert';

import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/export/importer.dart';
import 'package:coffee_diary/core/stock/altitude.dart';
import 'package:coffee_diary/features/stock/data/coffees_repository.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_db.dart';
import '../../helpers/transfer.dart';

// R20 (ADR-0060): coffee origins in the export format.
void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  String id(CatalogKind k, String key) => CatalogRepository.builtInId(k, key);

  CoffeeOriginDraft origin(
    String country,
    String species, {
    int? percent,
    String? region,
    Altitude? altitude,
  }) => CoffeeOriginDraft(
    percent: percent,
    region: region,
    altitude: altitude,
    itemIds: {
      CatalogKind.origin: [id(CatalogKind.origin, country)],
      CatalogKind.species: [id(CatalogKind.species, species)],
      CatalogKind.process: [id(CatalogKind.process, 'washed')],
    },
  );

  Future<String> blend(CoffeesRepository repo, {int? brazil = 70}) =>
      repo.create(
        CoffeeDraft(
          name: 'House',
          itemIds: {
            CatalogKind.roastLevel: [id(CatalogKind.roastLevel, 'medium')],
          },
          origins: [
            origin(
              'BR',
              'arabica',
              percent: brazil,
              region: 'Cerrado',
              altitude: const Altitude(900, 1200),
            ),
            origin('ET', 'robusta'),
          ],
        ),
      );

  test('a 2-origin blend round-trips byte-identical', () async {
    final source = createTestDb();
    await blend(CoffeesRepository(source));
    final first = await exportText(source);
    final json = jsonDecode(first) as Map<String, dynamic>;
    // Rows are ordered by id, so read them back by position.
    final exported =
        (json['coffeeOrigins'] as List).cast<Map<String, dynamic>>()..sort(
          (a, b) => (a['position'] as int).compareTo(b['position'] as int),
        );
    expect(exported.map((o) => o['percent']), [70, null]);
    expect(
      (json['coffeeOriginItems'] as List).map((l) => (l as Map)['itemId']),
      containsAll(['species:arabica', 'species:robusta', 'origin:BR']),
    );
    // Roast level stays on the coffee, not on an origin.
    expect(
      (json['coffeeCatalogItems'] as List).map((l) => (l as Map)['itemId']),
      ['roastLevel:medium'],
    );
    expect((json['coffees'] as List).single, isNot(contains('region')));

    final target = createTestDb();
    await replaceWith(target, first);
    expect(await exportText(target), first);
    final view = (await CoffeesRepository(target).watchAll().first).single;
    expect(view.shares, [0.7, closeTo(0.3, 1e-9)]);
    expect(view.origins.first.origin.region, 'Cerrado');
    expect(view.origins.first.origin.altitudeMaxM, 1200);
  });

  test('merge: origins follow their coffee, newer file replaces, older '
      'leaves', () async {
    final source = createTestDb();
    final coffeeId = await blend(CoffeesRepository(source));
    final json = jsonDecode(await exportText(source)) as Map<String, dynamic>;

    final device = createTestDb();
    final importer = Importer(device, cancelReminders: () async {});
    Future<void> merge(Map<String, dynamic> file) async => importer.apply(
      await planOf(device, jsonEncode(file)),
      ImportMode.merge,
    );
    Future<List<(int?, String?)>> origins() async {
      final view = (await CoffeesRepository(device).watchAll().first).single;
      return [
        for (final o in view.origins) (o.origin.percent, o.origin.region),
      ];
    }

    await merge(json);
    expect(await origins(), [(70, 'Cerrado'), (null, null)]);

    // Edited file: one origin left, newer than the device coffee.
    Map<String, dynamic> edited(String stamp) {
      final copy = jsonDecode(jsonEncode(json)) as Map<String, dynamic>;
      (copy['coffees'] as List)
              .cast<Map<String, dynamic>>()
              .single['updatedAt'] =
          stamp;
      copy['coffeeOrigins'] = [
        {
          'id': '$coffeeId:solo',
          'coffeeId': coffeeId,
          'position': 0,
          'percent': null,
          'region': 'Guji',
          'altitudeMinM': null,
          'altitudeMaxM': null,
        },
      ];
      copy['coffeeOriginItems'] = [
        {'originId': '$coffeeId:solo', 'itemId': 'origin:ET'},
      ];
      return copy;
    }

    await merge(edited('2020-01-01T00:00:00.000Z'));
    expect(await origins(), [(70, 'Cerrado'), (null, null)]);

    await merge(edited('2099-01-01T00:00:00.000Z'));
    expect(await origins(), [(null, 'Guji')]);
    expect(await device.select(device.coffeeOriginItems).get(), hasLength(1));
  });
}
