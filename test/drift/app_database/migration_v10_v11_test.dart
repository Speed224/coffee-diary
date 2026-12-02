import 'dart:io';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/built_ins.dart';
import 'package:coffee_diary/core/equipment/equipment_order.dart';
import 'package:coffee_diary/core/equipment/preset_waters.dart';
import 'package:coffee_diary/core/equipment/water_params.dart';
import 'package:coffee_diary/core/equipment/water_values.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/temp_dir.dart';
import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v10 -> v11 adds
// `waters.conductivity_us_cm` and seeds the preset waters once (ADR-0040).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  const t = '2026-03-01T12:00:00.000Z';

  /// Checks that the [presets] rows match the owner table, in order.
  void expectPresets(List<Water> rows, List<PresetWater> presets, int first) {
    expect(rows.map((w) => w.id), [for (final p in presets) presetWaterId(p)]);
    for (final (i, w) in rows.indexed) {
      final p = presets[i];
      expect(
        (w.name, w.brand, w.kind, w.notes, w.archived),
        (p.label, null, WaterKind.bottled, null, false),
      );
      expect(w.sortOrder, first + i, reason: p.name);
      expect((w.createdAt, w.updatedAt), (builtInTimestamp, builtInTimestamp));
      expect(w.values, p.analysis, reason: p.name);
    }
  }

  test('v10 waters survive, presets follow them minus same names', () async {
    final schema = await verifier.schemaAt(10);
    final raw = schema.rawDatabase;
    void water(String id, String name, int order, {bool archived = false}) =>
        raw.execute(
          'INSERT INTO waters (id, created_at, updated_at, name, kind, '
          'tds_mg_l, calcium_mg_l, ph, sort_order, archived) '
          "VALUES (?, ?, ?, ?, 'tap', 120.5, 30, 7.4, ?, ?)",
          [id, t, t, name, order, if (archived) 1 else 0],
        );
    water('w-lev', 'LEVISSIMA ', 0);
    water('w-casa', 'Casa', 1);
    water('w-sant', 'Sant’Anna', 2, archived: true);
    raw.execute(
      'INSERT INTO coffees (id, created_at, updated_at, name) '
      "VALUES ('c1', ?, ?, 'Kenya')",
      [t, t],
    );
    raw.execute(
      'INSERT INTO lots (id, created_at, updated_at, coffee_id, weight_grams) '
      "VALUES ('l1', ?, ?, 'c1', 250)",
      [t, t],
    );
    raw.execute(
      'INSERT INTO brews (id, created_at, updated_at, lot_id, method_id, '
      "dose_grams, water_id, brewed_at) VALUES ('b1', ?, ?, 'l1', "
      "'method:v60', 15, 'w-casa', ?)",
      [t, t, t],
    );

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);

    final all = sortByUserOrder(await db.select(db.waters).get());
    final user = all.take(3).toList();
    expect(user.map((w) => (w.id, w.name, w.sortOrder, w.archived)), [
      ('w-lev', 'LEVISSIMA ', 0, false),
      ('w-casa', 'Casa', 1, false),
      ('w-sant', 'Sant’Anna', 2, true),
    ]);
    for (final w in user) {
      expect(
        (w.kind, w.tdsMgL, w.calciumMgL, w.ph, w.conductivityUsCm),
        (WaterKind.tap, 120.5, 30.0, 7.4, null),
      );
      expect(w.createdAt, DateTime.parse(t));
    }
    expectPresets(all.skip(3).toList(), [
      for (final p in PresetWater.values)
        if (p != PresetWater.levissima && p != PresetWater.santAnna) p,
    ], 3);
    final brew = await db.select(db.brews).getSingle();
    expect(brew.waterId, 'w-casa');
  });

  test('a new database seeds the presets once; a delete stays', () async {
    final file = File('${createTestDir().path}/app.sqlite');
    Future<List<Water>> open(Future<void> Function(AppDatabase)? act) async {
      final db = AppDatabase(NativeDatabase(file));
      try {
        await act?.call(db);
        return sortByUserOrder(await db.select(db.waters).get());
      } finally {
        await db.close();
      }
    }

    expectPresets(await open(null), PresetWater.values, 0);
    expect(await open(null), hasLength(12));
    final left = await open(
      (db) => (db.delete(
        db.waters,
      )..where((w) => w.id.equals(presetWaterId(PresetWater.panna)))).go(),
    );
    expect(left, hasLength(11));
    expect(await open(null), hasLength(11));
  });
}
