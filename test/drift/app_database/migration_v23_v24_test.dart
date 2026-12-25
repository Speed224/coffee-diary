import 'package:coffee_diary/core/db/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v23 -> v24 adds
// grinders.click_microns, clicks_per_number, clicks_per_turn and dial_reversed
// (R24, ADR-0063).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('a grinder is kept: no calibration, normal dial, not edited', () async {
    final schema = await verifier.schemaAt(23);
    schema.rawDatabase.execute(
      'INSERT INTO grinders (id, created_at, updated_at, name, click_min, '
      'click_max, click_step, archived, sort_order) VALUES '
      "('g1', '2026-01-01T00:00:00.000Z', '2026-02-03T04:05:06.000Z', "
      "'Comandante', 0, 40, 1, 0, 0)",
    );

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 24);

    final g = await db.select(db.grinders).getSingle();
    expect(
      (g.name, g.clickMin, g.clickMax, g.clickStep),
      ('Comandante', 0, 40, 1),
    );
    expect(
      (g.clickMicrons, g.clicksPerNumber, g.clicksPerTurn, g.dialReversed),
      (null, null, null, false),
    );
    expect(g.updatedAt, DateTime.utc(2026, 2, 3, 4, 5, 6));
    await db.close();
  });
}
