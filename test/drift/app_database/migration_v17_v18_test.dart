import 'package:coffee_diary/core/db/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v17 -> v18 adds
// `coffees.label_color` (ADR-0052).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('the column is added, null on old rows, rows kept', () async {
    final schema = await verifier.schemaAt(17);
    schema.rawDatabase.execute(
      'INSERT INTO coffees (id, created_at, updated_at, name) VALUES '
      "('c1', '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z', 'Guji')",
    );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);
    final coffee = await db.select(db.coffees).getSingle();
    expect((coffee.name, coffee.labelColor), ('Guji', null));
    await db.close();
  });
}
