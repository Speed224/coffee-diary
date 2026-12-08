import 'dart:convert';

import 'package:coffee_diary/core/brew/pour_interval.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:coffee_diary/core/equipment/water_params.dart';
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

  test('Lot with date-only fields stays on the same calendar day', () {
    final rows = [
      Lot(
        id: 'l1',
        coffeeId: 'c1',
        weightGrams: 250,
        roastDate: DateTime.utc(2026, 2, 28),
        purchaseDate: DateTime.utc(2026, 3),
        openedDate: DateTime.utc(2026, 3, 5),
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
        'openedDate', 'price', 'lowStockThresholdGrams', 'archived', 'notes',
        'createdAt', 'updatedAt',
      });
      expectIso(json['createdAt']);
      if (row.roastDate != null) {
        expectIso(json['roastDate']);
        expectIso(json['purchaseDate']);
        expectIso(json['openedDate']);
      } else {
        expect(json['roastDate'], isNull);
      }
      final back = Lot.fromJson(wire(json), serializer: exportSerializer);
      expect(back, row);
      expect(back.roastDate?.isUtc ?? true, isTrue);
    }
  });

  test('Coffee: every column, altitude as whole metres (ADR-0042)', () {
    final row = Coffee(
      id: 'c1',
      favorite: true,
      roaster: 'R',
      name: 'N',
      region: 'Huila',
      farm: 'F',
      notes: 'n',
      photoPath: 'photos/a.jpg',
      altitudeMinM: 1800,
      altitudeMaxM: 2100,
      labelColor: 'sage',
      createdAt: t1,
      updatedAt: t2,
    );
    final json = row.toJson(serializer: exportSerializer);
    expect(json.keys.toSet(), {
      'id', 'roaster', 'name', 'region', 'farm', 'notes', 'photoPath', //
      'altitudeMinM', 'altitudeMaxM', 'labelColor', 'favorite', 'createdAt', //
      'updatedAt',
    });
    expect((json['altitudeMinM'], json['altitudeMaxM']), (1800, 2100));
    expect(Coffee.fromJson(wire(json), serializer: exportSerializer), row);
  });

  test('Brew', () {
    final full = Brew(
      id: 'b1',
      methodId: 'method:v60',
      recipeId: 'r1',
      doseGrams: 18.2,
      waterGrams: 300,
      beverageGrams: 40.5,
      tdsPercent: 1.38,
      waterTempC: 93,
      grinderId: 'g1',
      grindSetting: '14',
      grindClicks: 24.5,
      grindRpm: 1200,
      waterId: 'w1',
      totalTimeMs: 180000,
      bloomPourEndMs: 10000,
      bloomEndMs: 40000,
      pours: const [PourInterval(110000), PourInterval(40000, 70000)],
      notes: 'Sweet',
      brewedAt: t1,
      createdAt: t1,
      updatedAt: t2,
    );
    final json = full.toJson(serializer: exportSerializer);
    expect(json.keys.toSet(), {
      'id', 'methodId', 'recipeId', 'doseGrams', 'waterGrams', //
      'beverageGrams',
      'tdsPercent',
      'waterTempC',
      'grinderId',
      'grindSetting',
      'grindClicks',
      'grindRpm', 'waterId', //
      'totalTimeMs',
      'bloomPourEndMs',
      'bloomEndMs',
      'bloomPourGrams',
      'pours', //
      'notes',
      'brewedAt',
      'createdAt', 'updatedAt', //
    });
    expectIso(json['brewedAt']);
    // Sorted by start; an unknown end is an explicit null.
    expect(json['pours'], [
      {'startMs': 40000, 'endMs': 70000},
      {'startMs': 110000, 'endMs': null},
    ]);
    expect(json['bloomPourEndMs'], 10000);
    final back = Brew.fromJson(wire(json), serializer: exportSerializer);
    expect(back.toJson(serializer: exportSerializer), json);
    expect(back.pours, const [
      PourInterval(40000, 70000),
      PourInterval(110000),
    ]);
    expect(back.methodId, 'method:v60');

    final bare = Brew(
      id: 'b2',
      methodId: 'method:v60',
      doseGrams: 15,
      pours: const [],
      brewedAt: t1,
      createdAt: t1,
      updatedAt: t2,
    );
    final bareJson = bare.toJson(serializer: exportSerializer);
    expect(bareJson['pours'], isEmpty);
    final bareBack = Brew.fromJson(
      wire(bareJson),
      serializer: exportSerializer,
    );
    expect(bareBack.pours, isEmpty);
  });

  test('BrewLot: the four columns', () {
    const row = BrewLot(brewId: 'b1', lotId: 'l1', grams: 10.5, position: 1);
    final json = row.toJson(serializer: exportSerializer);
    expect(json, {'brewId': 'b1', 'lotId': 'l1', 'grams': 10.5, 'position': 1});
    expect(BrewLot.fromJson(wire(json), serializer: exportSerializer), row);
  });

  test('Water: every column, kind by name, unknown kind fails', () {
    final row = Water(
      id: 'w1',
      name: 'Aurora',
      brand: 'Fonte',
      kind: WaterKind.recipe,
      tdsMgL: 158,
      ph: 7.62,
      conductivityUsCm: 231.5,
      nitrateMgL: 0.1,
      notes: 'n',
      sortOrder: 2,
      archived: true,
      createdAt: t1,
      updatedAt: t2,
    );
    final json = row.toJson(serializer: exportSerializer);
    expect(json['kind'], 'recipe');
    expect(
      json.keys,
      containsAll([
        'tdsMgL',
        'calciumMgL',
        'ph',
        'conductivityUsCm',
        'sortOrder',
      ]),
    );
    expect(Water.fromJson(wire(json), serializer: exportSerializer), row);
    expect(
      () => Water.fromJson(
        wire({...json, 'kind': 'sparkling'}),
        serializer: exportSerializer,
      ),
      throwsArgumentError,
    );
  });

  test('BrewMethod custom with every field and unknown names on import', () {
    final row = BrewMethod(
      id: 'm1',
      name: 'Kalita',
      icon: 'cup',
      fields: BrewField.values.toSet(),
      ratioBasis: RatioBasis.beverage,
      archived: true,
      sortOrder: 4,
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
    expect(back.sortOrder, 4);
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
        sortOrder: m.index,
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
}
