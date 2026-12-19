import 'package:coffee_diary/core/db/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v19 -> v20 adds
// the nullable `lots.opened_date` (ADR-0055).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  const stamp = "'2026-01-01T00:00:00.000Z'";

  test('rows are kept and opened_date exists and is null', () async {
    final schema = await verifier.schemaAt(19);
    schema.rawDatabase
      ..execute(
        'INSERT INTO coffees (id, created_at, updated_at, name) VALUES '
        "('c1', $stamp, $stamp, 'Guji')",
      )
      ..execute(
        'INSERT INTO lots (id, created_at, updated_at, coffee_id, '
        "weight_grams, purchase_date) VALUES ('l1', $stamp, $stamp, 'c1', "
        "250, '2026-01-05T00:00:00.000Z')",
      );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);

    final lot = await db.select(db.lots).getSingle();
    expect(lot.weightGrams, 250);
    expect(lot.purchaseDate, DateTime.utc(2026, 1, 5));
    expect(lot.openedDate, isNull);
    await db.customStatement(
      "UPDATE lots SET opened_date = '2026-11-28T00:00:00.000Z'",
    );
    expect(
      (await db.select(db.lots).getSingle()).openedDate,
      DateTime.utc(2026, 11, 28),
    );
    await db.close();
  });
}
