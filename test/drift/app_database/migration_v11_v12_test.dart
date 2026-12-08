import 'package:coffee_diary/core/db/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v11 -> v12 adds
// `coffees.altitude_min_m` and `altitude_max_m` (ADR-0042).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('v11 coffees survive without altitude and can store one', () async {
    final schema = await verifier.schemaAt(11);
    const t = '2026-03-01T12:00:00.000Z';
    schema.rawDatabase.execute(
      'INSERT INTO coffees (id, created_at, updated_at, name, region) '
      "VALUES ('c1', ?, ?, 'Kenya', 'Nyeri')",
      [t, t],
    );

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);

    final coffee = await db.select(db.coffees).getSingle();
    final origin = await db.select(db.coffeeOrigins).getSingle();
    expect(
      (coffee.name, origin.region, origin.altitudeMinM, origin.altitudeMaxM),
      ('Kenya', 'Nyeri', null, null),
    );
    expect(coffee.updatedAt, DateTime.parse(t));
    await (db.update(
      db.coffeeOrigins,
    )..where((c) => c.coffeeId.equals('c1'))).write(
      const CoffeeOriginsCompanion(
        altitudeMinM: Value(1800),
        altitudeMaxM: Value(2100),
      ),
    );
    final after = await db.select(db.coffeeOrigins).getSingle();
    expect((after.altitudeMinM, after.altitudeMaxM), (1800, 2100));
  });
}
