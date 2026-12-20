import 'package:coffee_diary/core/db/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v20 -> v21 adds
// brews.tds_percent, coffees.favorite, grinders.burr_type / burr_size_mm and
// the maintenance_items table (ADR-0057, ADR-0058).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  const stamp = "'2026-01-01T00:00:00.000Z'";

  test('rows are kept; new columns start unset; the new table works', () async {
    final schema = await verifier.schemaAt(20);
    schema.rawDatabase
      ..execute(
        'INSERT INTO coffees (id, created_at, updated_at, name) VALUES '
        "('c1', $stamp, $stamp, 'Guji')",
      )
      ..execute(
        'INSERT INTO grinders (id, created_at, updated_at, name) VALUES '
        "('g1', $stamp, $stamp, 'Comandante')",
      )
      ..execute(
        'INSERT INTO brews (id, created_at, updated_at, method_id, '
        'dose_grams, brewed_at, grinder_id) VALUES '
        "('b1', $stamp, $stamp, 'method:v60', 15.0, $stamp, 'g1')",
      );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);

    final coffee = await db.select(db.coffees).getSingle();
    expect(coffee.name, 'Guji');
    expect(coffee.favorite, isFalse);
    final grinder = await db.select(db.grinders).getSingle();
    expect(grinder.name, 'Comandante');
    expect((grinder.burrType, grinder.burrSizeMm), (null, null));
    final brew = await db.select(db.brews).getSingle();
    expect(brew.doseGrams, 15);
    expect(brew.tdsPercent, isNull);

    // The new table and its index accept rows and cascade with the grinder.
    await db.customStatement('PRAGMA foreign_keys = ON');
    await db.customStatement(
      'INSERT INTO maintenance_items (id, created_at, updated_at, name, '
      'grinder_id, interval_grams, last_done_at) VALUES '
      "('m1', $stamp, $stamp, 'Clean', 'g1', 5000, $stamp)",
    );
    final item = await db.select(db.maintenanceItems).getSingle();
    expect((item.grinderId, item.intervalGrams), ('g1', 5000));
    expect(item.lastDoneAt, DateTime.utc(2026));
    await db.customStatement("DELETE FROM brews WHERE id = 'b1'");
    await db.customStatement("DELETE FROM grinders WHERE id = 'g1'");
    expect(await db.select(db.maintenanceItems).get(), isEmpty);
    await db.close();
  });
}
