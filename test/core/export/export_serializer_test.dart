import 'dart:convert';

import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/export/export_serializer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Dates with milliseconds to prove sub-second precision survives.
  final t1 = DateTime.utc(2026, 3, 1, 12, 30, 15, 123);
  final t2 = DateTime.utc(2026, 3, 2, 8);

  /// toJson -> real JSON text -> fromJson, as a file export/import would.
  Map<String, dynamic> wire(Map<String, dynamic> json) =>
      jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

  void expectIso(Object? v) {
    expect(v, isA<String>());
    expect(v as String, endsWith('Z'));
    expect(DateTime.parse(v).isUtc, isTrue);
  }

  test('CatalogItem built-in and custom', () {
    final rows = [
      CatalogItem(
        id: 'origin:ET',
        kind: CatalogKind.origin,
        builtInKey: 'ET',
        createdAt: t1,
        updatedAt: t2,
      ),
      CatalogItem(
        id: 'x',
        kind: CatalogKind.process,
        label: 'Frozen',
        createdAt: t1,
        updatedAt: t2,
      ),
    ];
    for (final row in rows) {
      final json = row.toJson(serializer: exportSerializer);
      expect(json.keys.toSet(), {
        'id', 'kind', 'builtInKey', 'label', 'createdAt', 'updatedAt', //
      });
      expectIso(json['createdAt']);
      expectIso(json['updatedAt']);
      expect(json['kind'], row.kind.name);
      expect(
        CatalogItem.fromJson(wire(json), serializer: exportSerializer),
        row,
      );
    }
  });

  test('Coffee, full and with nulls', () {
    final rows = [
      Coffee(
        id: 'c1',
        roaster: 'R',
        name: 'N',
        region: 'Re',
        farm: 'F',
        notes: 'n',
        createdAt: t1,
        updatedAt: t2,
      ),
      Coffee(id: 'c2', name: 'N', createdAt: t1, updatedAt: t2),
    ];
    for (final row in rows) {
      final json = row.toJson(serializer: exportSerializer);
      expect(json.keys.toSet(), {
        'id', 'roaster', 'name', 'region', 'farm', 'notes', //
        'createdAt', 'updatedAt',
      });
      expectIso(json['createdAt']);
      expect(Coffee.fromJson(wire(json), serializer: exportSerializer), row);
    }
  });

  test('CoffeeCatalogItem link', () {
    const row = CoffeeCatalogItem(coffeeId: 'c1', itemId: 'origin:ET');
    final json = row.toJson(serializer: exportSerializer);
    expect(json.keys.toSet(), {'coffeeId', 'itemId'});
    expect(
      CoffeeCatalogItem.fromJson(wire(json), serializer: exportSerializer),
      row,
    );
  });

  test('Lot with date-only fields stays on the same calendar day', () {
    final rows = [
      Lot(
        id: 'l1',
        coffeeId: 'c1',
        weightGrams: 250,
        roastDate: DateTime.utc(2026, 2, 28),
        purchaseDate: DateTime.utc(2026, 3),
        price: 12.5,
        lowStockThresholdGrams: 0,
        archived: true,
        notes: 'n',
        createdAt: t1,
        updatedAt: t2,
      ),
      Lot(
        id: 'l2',
        coffeeId: 'c1',
        weightGrams: 1,
        archived: false,
        createdAt: t1,
        updatedAt: t2,
      ),
    ];
    for (final row in rows) {
      final json = row.toJson(serializer: exportSerializer);
      expect(json.keys.toSet(), {
        'id', 'coffeeId', 'weightGrams', 'roastDate', 'purchaseDate', //
        'price', 'lowStockThresholdGrams', 'archived', 'notes',
        'createdAt', 'updatedAt',
      });
      expectIso(json['createdAt']);
      if (row.roastDate != null) {
        expectIso(json['roastDate']);
        expectIso(json['purchaseDate']);
      } else {
        expect(json['roastDate'], isNull);
      }
      final back = Lot.fromJson(wire(json), serializer: exportSerializer);
      expect(back, row);
      expect(back.roastDate?.isUtc ?? true, isTrue);
    }
  });

  test('Brew', () {
    final row = Brew(
      id: 'b1',
      lotId: 'l1',
      doseGrams: 18.2,
      brewedAt: t1,
      createdAt: t1,
      updatedAt: t2,
    );
    final json = row.toJson(serializer: exportSerializer);
    expect(json.keys.toSet(), {
      'id', 'lotId', 'doseGrams', 'brewedAt', 'createdAt', 'updatedAt', //
    });
    expectIso(json['brewedAt']);
    expect(Brew.fromJson(wire(json), serializer: exportSerializer), row);
    final orphan = Brew(
      id: 'b2',
      doseGrams: 15,
      brewedAt: t1,
      createdAt: t1,
      updatedAt: t2,
    );
    final orphanJson = orphan.toJson(serializer: exportSerializer);
    expect(orphanJson['lotId'], isNull);
    expect(
      Brew.fromJson(wire(orphanJson), serializer: exportSerializer),
      orphan,
    );
  });

  test('Grinder', () {
    final row = Grinder(
      id: 'g1',
      name: 'Niche',
      archived: false,
      createdAt: t1,
      updatedAt: t2,
    );
    final json = row.toJson(serializer: exportSerializer);
    expect(json.keys.toSet(), {
      'id', 'name', 'notes', 'archived', 'createdAt', 'updatedAt', //
    });
    expect(Grinder.fromJson(wire(json), serializer: exportSerializer), row);
  });

  test('BrewMethod exports fields as a JSON list', () {
    final row = BrewMethod(
      id: 'method:v60',
      builtInKey: 'v60',
      icon: 'pourOver',
      fields: {BrewField.pours, BrewField.dose, BrewField.water},
      ratioBasis: RatioBasis.water,
      archived: false,
      createdAt: t1,
      updatedAt: t2,
    );
    final json = row.toJson(serializer: exportSerializer);
    expect(json.keys.toSet(), {
      'id', 'builtInKey', 'name', 'icon', 'fields', 'ratioBasis', //
      'archived', 'createdAt', 'updatedAt',
    });
    expect(json['fields'], ['dose', 'water', 'pours']);
    final back = BrewMethod.fromJson(wire(json), serializer: exportSerializer);
    expect(back.fields, {BrewField.dose, BrewField.water, BrewField.pours});
    expect(back.id, row.id);
  });

  test('Recipe', () {
    final row = Recipe(
      id: 'r1',
      methodId: 'method:espresso',
      name: 'Morning',
      doseGrams: 18,
      beverageGrams: 36,
      waterTempC: 93,
      grinderId: 'g1',
      grindSetting: '15',
      createdAt: t1,
      updatedAt: t2,
    );
    final json = row.toJson(serializer: exportSerializer);
    expect(json.keys.toSet(), {
      'id', 'methodId', 'name', 'doseGrams', 'waterGrams', 'beverageGrams', //
      'waterTempC', 'grinderId', 'grindSetting', 'notes', 'createdAt',
      'updatedAt',
    });
    expect(Recipe.fromJson(wire(json), serializer: exportSerializer), row);
  });
}
