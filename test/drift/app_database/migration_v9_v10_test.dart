import 'package:coffee_diary/core/db/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v9 -> v10 adds the
// `waters` table, `brews.waterId` (REFERENCES waters ON DELETE RESTRICT) and
// the `brews_water` index (ADR-0039).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  const t = '2026-03-01T12:00:00.000Z';

  test('v9 rows survive, brews get no water, the FK restricts', () async {
    final schema = await verifier.schemaAt(9);
    final raw = schema.rawDatabase;
    raw.execute(
      'INSERT INTO grinders (id, created_at, updated_at, name, click_min, '
      "click_max, click_step, sort_order) VALUES ('g1', ?, ?, 'Niche', 0, 50, "
      '1, 3)',
      [t, t],
    );
    raw.execute(
      'INSERT INTO brew_methods (id, created_at, updated_at, name, icon, '
      "fields, ratio_basis, sort_order) VALUES ('m1', ?, ?, 'Mine', 'cup', "
      "'dose,water', 'water', 0)",
      [t, t],
    );
    raw.execute(
      'INSERT INTO coffees (id, created_at, updated_at, name, roaster) '
      "VALUES ('c1', ?, ?, 'Kenya', 'R')",
      [t, t],
    );
    raw.execute(
      'INSERT INTO lots (id, created_at, updated_at, coffee_id, weight_grams) '
      "VALUES ('l1', ?, ?, 'c1', 250)",
      [t, t],
    );
    raw.execute(
      'INSERT INTO brews (id, created_at, updated_at, lot_id, method_id, '
      'dose_grams, water_grams, grinder_id, grind_clicks, brewed_at) '
      "VALUES ('b1', ?, ?, 'l1', 'm1', 15, 250, 'g1', 12.5, ?)",
      [t, t, t],
    );

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);

    final grinder = await db.select(db.grinders).getSingle();
    expect(
      (grinder.name, grinder.clickMax, grinder.sortOrder),
      ('Niche', 50.0, 3),
    );
    final lot = await db.select(db.lots).getSingle();
    expect((lot.coffeeId, lot.weightGrams), ('c1', 250.0));
    final b = await db.select(db.brews).getSingle();
    expect(
      (b.methodId, b.doseGrams, b.waterGrams, b.grindClicks),
      ('m1', 15.0, 250.0, 12.5),
    );
    expect((await db.select(db.brewLots).getSingle()).lotId, 'l1');
    expect(b.waterId, isNull);
    // The only waters are the presets of the later v10 -> v11 step.
    final waters = await db.select(db.waters).get();
    expect(waters.map((w) => w.id), everyElement(startsWith('water:')));

    final indexes = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
        .get();
    expect(indexes.map((r) => r.read<String>('name')), contains('brews_water'));
    final fks = await db.customSelect('PRAGMA foreign_key_list(brews)').get();
    final water = fks.singleWhere((r) => r.read<String>('from') == 'water_id');
    expect(
      (water.read<String>('table'), water.read<String>('to')),
      ('waters', 'id'),
    );
    expect(water.read<String>('on_delete'), 'RESTRICT');

    final now = DateTime.utc(2026);
    await db
        .into(db.waters)
        .insert(
          WatersCompanion.insert(
            id: 'w1',
            name: 'Aurora',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await (db.update(db.brews)..where((r) => r.id.equals('b1'))).write(
      const BrewsCompanion(waterId: Value('w1')),
    );
    await expectLater(
      db.customStatement("DELETE FROM waters WHERE id = 'w1'"),
      throwsA(anything),
    );
  });
}
