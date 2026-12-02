import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/sync/sync_ids.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_db.dart';
import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v13 -> v14 adds
// the sync tables, seeds the default source and removes the preset waters
// that are untouched and unused (ADR-0043).
//
// PLACEHOLDER: starts from v12 until the brew timer (v13) is merged.
const int _from = 12;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('untouched unused presets go; edited, archived, used stay', () async {
    final schema = await verifier.schemaAt(_from);
    final raw = schema.rawDatabase;
    const t = '2026-01-01T00:00:00.000Z';
    // id, name, values (SQL column -> value), archived.
    void water(
      String id,
      String name,
      Map<String, num> values, {
      bool archived = false,
    }) => raw.execute(
      'INSERT INTO waters (id, created_at, updated_at, name, kind, '
      '${values.keys.join(', ')}, sort_order, archived) '
      "VALUES (?, ?, ?, ?, 'bottled', "
      '${[for (final _ in values.keys) '?'].join(', ')}, 0, ?)',
      [id, t, t, name, ...values.values, if (archived) 1 else 0],
    );
    const lev = {
      'tds_mg_l': 88,
      'bicarbonate_mg_l': 58,
      'calcium_mg_l': 23.1,
      'magnesium_mg_l': 1.8,
      'sodium_mg_l': 2.1,
      'conductivity_us_cm': 135,
    };
    const fiuggi = {
      'tds_mg_l': 150,
      'calcium_mg_l': 25,
      'magnesium_mg_l': 7.8,
      'sodium_mg_l': 8.1,
      'conductivity_us_cm': 210,
    };
    const lauretana = {
      'tds_mg_l': 14,
      'bicarbonate_mg_l': 4.9,
      'calcium_mg_l': 1,
      'magnesium_mg_l': 0.4,
      'sodium_mg_l': 0.9,
      'conductivity_us_cm': 15,
    };
    water('water:levissima', 'Levissima', lev); // untouched, unused: goes
    water('water:panna', 'Panna', {...lev}); // other values: edited
    water('water:fiuggi', 'Fiuggi', fiuggi, archived: true);
    water('water:lauretana', 'Lauretana', lauretana); // used below
    water('w-mine', 'Levissima', lev); // a user row, not a preset id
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
      "'method:v60', 15, 'water:lauretana', ?)",
      [t, t, t],
    );

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);

    final ids = (await db.select(db.waters).get()).map((w) => w.id).toSet();
    expect(ids, {'water:panna', 'w-mine', 'water:fiuggi', 'water:lauretana'});
    final sources = await db.select(db.syncSources).get();
    expect(sources.map((s) => (s.id, s.name, s.baseUrl, s.enabled)), [
      (defaultSourceId, defaultSourceName, defaultSourceUrl, true),
    ]);
    expect(await db.select(db.syncRecords).get(), isEmpty);
  });

  test('a new database: no waters, one default source', () async {
    final db = createTestDb();
    expect(await db.select(db.waters).get(), isEmpty);
    expect((await db.select(db.syncSources).get()).map((s) => s.id), [
      defaultSourceId,
    ]);
  });
}
