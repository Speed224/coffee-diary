import 'dart:convert';

import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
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
        photoPath: 'photos/a.jpg',
        createdAt: t1,
        updatedAt: t2,
      ),
      Coffee(id: 'c2', name: 'N', createdAt: t1, updatedAt: t2),
    ];
    for (final row in rows) {
      final json = row.toJson(serializer: exportSerializer);
      expect(json.keys.toSet(), {
        'id', 'roaster', 'name', 'region', 'farm', 'notes', 'photoPath', //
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
    final full = Brew(
      id: 'b1',
      lotId: 'l1',
      methodId: 'method:v60',
      recipeId: 'r1',
      doseGrams: 18.2,
      waterGrams: 300,
      beverageGrams: 40.5,
      waterTempC: 93,
      grinderId: 'g1',
      grindSetting: '14',
      grindClicks: 24.5,
      grindRpm: 1200,
      totalTimeMs: 180000,
      bloomEndMs: 40000,
      pourMarksMs: const [70000, 110000],
      notes: 'Sweet',
      brewedAt: t1,
      createdAt: t1,
      updatedAt: t2,
    );
    final json = full.toJson(serializer: exportSerializer);
    expect(json.keys.toSet(), {
      'id', 'lotId', 'methodId', 'recipeId', 'doseGrams', 'waterGrams', //
      'beverageGrams',
      'waterTempC',
      'grinderId',
      'grindSetting',
      'grindClicks',
      'grindRpm', //
      'totalTimeMs', 'bloomEndMs', 'pourMarksMs', 'notes', 'brewedAt', //
      'createdAt', 'updatedAt', //
    });
    expectIso(json['brewedAt']);
    expect(json['pourMarksMs'], [70000, 110000]);
    final back = Brew.fromJson(wire(json), serializer: exportSerializer);
    expect(back.toJson(serializer: exportSerializer), json);
    expect(back.pourMarksMs, [70000, 110000]);
    expect(back.methodId, 'method:v60');

    final bare = Brew(
      id: 'b2',
      methodId: 'method:v60',
      doseGrams: 15,
      pourMarksMs: const [],
      brewedAt: t1,
      createdAt: t1,
      updatedAt: t2,
    );
    final bareJson = bare.toJson(serializer: exportSerializer);
    expect(bareJson['lotId'], isNull);
    expect(bareJson['pourMarksMs'], isEmpty);
    final bareBack = Brew.fromJson(
      wire(bareJson),
      serializer: exportSerializer,
    );
    expect(bareBack.pourMarksMs, isEmpty);
    expect(bareBack.lotId, isNull);
  });

  test(
    'Brew pourMarksMs: JSON list of ints, round-trips through a text file',
    () {
      for (final marks in [
        const <int>[],
        const [1],
        [for (var i = 1; i <= 30; i++) i * 1000],
      ]) {
        final row = Brew(
          id: 'b',
          methodId: 'method:v60',
          doseGrams: 15,
          pourMarksMs: marks,
          brewedAt: t1,
          createdAt: t1,
          updatedAt: t2,
        );
        final json = row.toJson(serializer: exportSerializer);
        expect(json['pourMarksMs'], isA<List<Object?>>());
        expect(json['pourMarksMs'], marks);
        final text = jsonEncode(json);
        final back = Brew.fromJson(
          jsonDecode(text) as Map<String, Object?>,
          serializer: exportSerializer,
        );
        expect(back.pourMarksMs, marks);
        expect(jsonEncode(back.toJson(serializer: exportSerializer)), text);
      }
    },
  );

  test('Brew import drops junk pour marks and sorts the rest', () {
    final row = Brew(
      id: 'b',
      methodId: 'method:v60',
      doseGrams: 15,
      pourMarksMs: const [1],
      brewedAt: t1,
      createdAt: t1,
      updatedAt: t2,
    );
    final json = {
      ...row.toJson(serializer: exportSerializer),
      'pourMarksMs': [90, 'x', null, 30],
    };
    final back = Brew.fromJson(wire(json), serializer: exportSerializer);
    expect(back.pourMarksMs, [30, 90]);
  });

  test('Grinder', () {
    final row = Grinder(
      id: 'g1',
      name: 'Niche',
      archived: false,
      clickMin: 0,
      clickMax: 40,
      clickStep: 0.5,
      rpmMin: 400,
      rpmMax: 1200,
      createdAt: t1,
      updatedAt: t2,
    );
    final json = row.toJson(serializer: exportSerializer);
    expect(json.keys.toSet(), {
      'id', 'name', 'notes', 'archived', 'clickMin', 'clickMax', 'clickStep', //
      'rpmMin', 'rpmMax', 'createdAt', 'updatedAt', //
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
      'waterTempC', 'grinderId', 'grindSetting', 'grindClicks', 'grindRpm',
      'notes', 'createdAt',
      'updatedAt',
    });
    expect(Recipe.fromJson(wire(json), serializer: exportSerializer), row);
  });

  test('Grinder with notes and archived flag', () {
    final row = Grinder(
      id: 'g2',
      name: 'Comandante',
      notes: 'C40',
      archived: true,
      createdAt: t1,
      updatedAt: t2,
    );
    final json = row.toJson(serializer: exportSerializer);
    expect(json['notes'], 'C40');
    expect(json['archived'], isTrue);
    expectIso(json['updatedAt']);
    expect(Grinder.fromJson(wire(json), serializer: exportSerializer), row);
  });

  test('BrewMethod custom with every field and unknown names on import', () {
    final row = BrewMethod(
      id: 'm1',
      name: 'Kalita',
      icon: 'cup',
      fields: BrewField.values.toSet(),
      ratioBasis: RatioBasis.beverage,
      archived: true,
      createdAt: t1,
      updatedAt: t2,
    );
    final json = row.toJson(serializer: exportSerializer);
    expect(json['fields'], [for (final f in BrewField.values) f.name]);
    expect(json['ratioBasis'], 'beverage');
    expectIso(json['createdAt']);
    final back = BrewMethod.fromJson(wire(json), serializer: exportSerializer);
    expect(back.fields, row.fields);
    expect(back.ratioBasis, RatioBasis.beverage);
    expect(back.name, 'Kalita');
    expect(back.archived, isTrue);
    expect(back.createdAt, t1);
    // A future/unknown field name in an imported file is dropped, not fatal.
    final future = wire(json)..['fields'] = ['dose', 'steepTime'];
    expect(BrewMethod.fromJson(future, serializer: exportSerializer).fields, {
      BrewField.dose,
    });
  });

  test('every seeded method re-exports identically after a round-trip', () {
    for (final m in BuiltInMethod.values) {
      final row = BrewMethod(
        id: 'method:${m.name}',
        builtInKey: m.name,
        icon: m.icon.name,
        fields: m.fields,
        ratioBasis: m.ratioBasis,
        archived: false,
        createdAt: t1,
        updatedAt: t2,
      );
      final first = jsonEncode(row.toJson(serializer: exportSerializer));
      final back = BrewMethod.fromJson(
        jsonDecode(first) as Map<String, dynamic>,
        serializer: exportSerializer,
      );
      expect(jsonEncode(back.toJson(serializer: exportSerializer)), first);
      expect(back.fields, m.fields);
    }
  });

  test('Recipe with only the dose', () {
    final row = Recipe(
      id: 'r2',
      methodId: 'method:v60',
      name: 'Plain',
      doseGrams: 15,
      createdAt: t1,
      updatedAt: t2,
    );
    final json = row.toJson(serializer: exportSerializer);
    expect(json['waterGrams'], isNull);
    expect(json['grinderId'], isNull);
    expect(Recipe.fromJson(wire(json), serializer: exportSerializer), row);
  });

  test('Rating, full and with nulls', () {
    final rows = [
      Rating(
        brewId: 'b1',
        overall: 8,
        aroma: 7,
        acidity: 9,
        body: 6,
        sweetness: 8,
        aftertaste: 10,
        notes: 'Jammy',
        createdAt: t1,
        updatedAt: t2,
      ),
      Rating(brewId: 'b2', overall: 1, createdAt: t1, updatedAt: t2),
    ];
    for (final row in rows) {
      final json = row.toJson(serializer: exportSerializer);
      expect(json.keys.toSet(), {
        'brewId', 'overall', 'aroma', 'acidity', 'body', 'sweetness', //
        'aftertaste', 'notes', 'createdAt', 'updatedAt',
      });
      expectIso(json['createdAt']);
      expectIso(json['updatedAt']);
      expect(Rating.fromJson(wire(json), serializer: exportSerializer), row);
    }
  });

  test('RatingFlavorTag link', () {
    const row = RatingFlavorTag(brewId: 'b1', itemId: 'flavor:berry');
    final json = row.toJson(serializer: exportSerializer);
    expect(json.keys.toSet(), {'brewId', 'itemId'});
    expect(
      RatingFlavorTag.fromJson(wire(json), serializer: exportSerializer),
      row,
    );
  });
}
