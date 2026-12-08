import 'package:coffee_diary/core/db/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v21 -> v22 moves
// brews.lot_id into the brew_lots table and drops the column and its index
// (R20, ADR-0059).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  const stamp = "'2026-01-01T00:00:00.000Z'";
  const edited = "'2026-02-03T04:05:06.000Z'";

  test(
    'a bagged brew gets one part (grams = dose); an unbagged none',
    () async {
      final schema = await verifier.schemaAt(21);
      schema.rawDatabase
        ..execute(
          'INSERT INTO coffees (id, created_at, updated_at, name) VALUES '
          "('c1', $stamp, $stamp, 'Guji')",
        )
        ..execute(
          'INSERT INTO lots (id, created_at, updated_at, coffee_id, '
          "weight_grams) VALUES ('l1', $stamp, $stamp, 'c1', 250)",
        )
        ..execute(
          'INSERT INTO brews (id, created_at, updated_at, method_id, '
          'dose_grams, brewed_at, lot_id) VALUES '
          "('b1', $stamp, $edited, 'method:v60', 15.5, $stamp, 'l1'), "
          "('b2', $stamp, $stamp, 'method:v60', 18.0, $stamp, NULL)",
        );
      final db = AppDatabase(schema.newConnection());
      await verifier.migrateAndValidate(db, 22);

      final parts = await db.select(db.brewLots).get();
      expect(parts.map((p) => (p.brewId, p.lotId, p.grams, p.position)), [
        ('b1', 'l1', 15.5, 0),
      ]);
      // Same data, new shape: the brew is not touched.
      final b1 = await (db.select(
        db.brews,
      )..where((b) => b.id.equals('b1'))).getSingle();
      expect(b1.updatedAt, DateTime.utc(2026, 2, 3, 4, 5, 6));
      expect(await db.select(db.brews).get(), hasLength(2));

      final columns = await db.customSelect('PRAGMA table_info(brews)').get();
      expect(
        columns.map((r) => r.read<String>('name')),
        isNot(contains('lot_id')),
      );
      final indexes =
          (await db
                  .customSelect(
                    "SELECT name FROM sqlite_master WHERE type = 'index'",
                  )
                  .get())
              .map((r) => r.read<String>('name'))
              .toSet();
      expect(indexes, isNot(contains('brews_lot')));
      expect(
        indexes,
        containsAll(<String>{
          'brew_lots_lot',
          'brews_method',
          'brews_recipe',
          'brews_grinder',
          'brews_brewed_at',
          'brews_water',
        }),
      );
      expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
      await db.close();
    },
  );
}
