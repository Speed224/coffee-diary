import 'package:coffee_diary/core/db/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v18 -> v19 adds
// the `lot_withdrawals` table and its index (ADR-0054).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  const stamp = "'2026-01-01T00:00:00.000Z'";

  test(
    'rows are kept, the table and index are added, the FK cascades',
    () async {
      final schema = await verifier.schemaAt(18);
      schema.rawDatabase
        ..execute(
          'INSERT INTO coffees (id, created_at, updated_at, name) VALUES '
          "('c1', $stamp, $stamp, 'Guji')",
        )
        ..execute(
          'INSERT INTO lots (id, created_at, updated_at, coffee_id, '
          "weight_grams) VALUES ('l1', $stamp, $stamp, 'c1', 250)",
        );
      final db = AppDatabase(schema.newConnection());
      await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);

      expect((await db.select(db.coffees).getSingle()).name, 'Guji');
      expect((await db.select(db.lots).getSingle()).weightGrams, 250);
      expect(await db.select(db.lotWithdrawals).get(), isEmpty);
      final index = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'index' "
            "AND name = 'lot_withdrawals_lot'",
          )
          .get();
      expect(index, hasLength(1));

      await db.customStatement('PRAGMA foreign_keys = ON');
      await db.customStatement(
        'INSERT INTO lot_withdrawals (id, created_at, updated_at, lot_id, '
        "grams, removed_at) VALUES ('w1', $stamp, $stamp, 'l1', 18.0, $stamp)",
      );
      expect(await db.select(db.lotWithdrawals).get(), hasLength(1));
      await db.customStatement("DELETE FROM lots WHERE id = 'l1'");
      expect(await db.select(db.lotWithdrawals).get(), isEmpty);
      await db.close();
    },
  );
}
