import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/catalog/catalog_rules.dart';
import 'package:coffee_diary/core/export/export_serializer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/stock/lot_rules.dart';
import 'package:coffee_diary/core/utils/text.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  group('requireName', () {
    test('trims and returns the text', () {
      expect(requireName('  Kenya  '), 'Kenya');
    });

    test('rejects null and blank', () {
      expect(() => requireName(null), throwsArgumentError);
      expect(() => requireName('   '), throwsArgumentError);
      expect(() => requireName(''), throwsArgumentError);
    });
  });

  group('checkLotNumbers', () {
    test('accepts the ranges', () {
      expect(
        checkLotNumbers(
          weightGrams: 1,
          lowStockThresholdGrams: 0,
          price: 1000000,
        ),
        (weightGrams: 1, lowStockThresholdGrams: 0, price: 1000000.0),
      );
      expect(
        checkLotNumbers(weightGrams: 100000, lowStockThresholdGrams: 5000),
        (weightGrams: 100000, lowStockThresholdGrams: 5000, price: null),
      );
    });

    test('rejects values out of range or not finite', () {
      expect(() => checkLotNumbers(weightGrams: 0), throwsRangeError);
      expect(() => checkLotNumbers(weightGrams: 100001), throwsRangeError);
      expect(
        () => checkLotNumbers(weightGrams: 1, lowStockThresholdGrams: -1),
        throwsRangeError,
      );
      expect(
        () => checkLotNumbers(weightGrams: 1, lowStockThresholdGrams: 5001),
        throwsRangeError,
      );
      expect(
        () => checkLotNumbers(weightGrams: 1, price: -0.01),
        throwsRangeError,
      );
      expect(
        () => checkLotNumbers(weightGrams: 1, price: 1000001),
        throwsRangeError,
      );
      expect(
        () => checkLotNumbers(weightGrams: 1, price: double.infinity),
        throwsArgumentError,
      );
      expect(
        () => checkLotNumbers(weightGrams: 1, price: double.nan),
        throwsArgumentError,
      );
    });
  });

  group('checkSingleValued', () {
    test('one distinct origin is fine, two are not', () {
      checkSingleValued({
        CatalogKind.origin: ['a', 'a'],
      });
      expect(
        () => checkSingleValued({
          CatalogKind.origin: ['a', 'b'],
        }),
        throwsArgumentError,
      );
    });

    test('multi-valued kinds allow several', () {
      checkSingleValued({
        CatalogKind.variety: ['a', 'b'],
        CatalogKind.flavor: ['c', 'd', 'e'],
      });
    });
  });

  group('normalizeSettings', () {
    test('resets a locale the app does not ship', () {
      expect(
        normalizeSettings(const AppSettings(locale: Locale('fr'))).locale,
        isNull,
      );
      expect(
        normalizeSettings(const AppSettings(locale: Locale('it'))).locale,
        const Locale('it'),
      );
      expect(normalizeSettings(const AppSettings()), const AppSettings());
    });
  });

  group('exportSerializer', () {
    test('writes local date-times as UTC', () {
      final local = DateTime.utc(2026, 3, 1, 12).toLocal();
      expect(
        exportSerializer.toJson<DateTime>(local),
        '2026-03-01T12:00:00.000Z',
      );
      expect(
        exportSerializer.toJson<DateTime>(DateTime.utc(2026, 3, 1, 12)),
        '2026-03-01T12:00:00.000Z',
      );
      expect(exportSerializer.toJson<int>(3), 3);
    });
  });

  test('itemsByOwner groups the linked values per owner', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = createTestDb();
    final f = Fixtures(db);
    final a = await f.coffee(name: 'A');
    final b = await f.coffee(name: 'B');
    await f.coffee(name: 'No links');
    await f.linkBuiltIn(a, CatalogKind.origin, 'ET');
    await f.linkBuiltIn(a, CatalogKind.variety, 'gesha');
    await f.linkBuiltIn(b, CatalogKind.origin, 'KE');
    final brew = await f.brew(null, 15);
    await f.rating(brew, 8, flavors: ['berry', 'cherry']);

    final repo = CatalogRepository(db);
    final coffees = await repo.itemsByOwner(CatalogLink.coffees);
    expect(coffees.keys.toSet(), {a, b});
    expect(coffees[a]!.map((i) => i.id).toSet(), {
      'origin:ET',
      'variety:gesha',
    });
    expect(coffees[b]!.single.id, 'origin:KE');
    final ratings = await repo.itemsByOwner(CatalogLink.ratings);
    expect(ratings.keys, [brew]);
    expect(ratings[brew]!.map((i) => i.id).toSet(), {
      'flavor:berry',
      'flavor:cherry',
    });
  });
}
