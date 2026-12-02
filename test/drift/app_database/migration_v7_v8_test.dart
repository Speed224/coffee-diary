import 'package:coffee_diary/core/db/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v7 -> v8 adds nine
// nullable columns (grinder scales, grindClicks/grindRpm on brews and
// recipes); every v7 row must survive with null in them and accept values.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  const t = '2026-03-01T12:00:00.000Z';

  test('v7 rows survive with null scales and accept the new values', () async {
    final schema = await verifier.schemaAt(7);
    final raw = schema.rawDatabase;
    raw.execute(
      'INSERT INTO grinders (id, created_at, updated_at, name) '
      "VALUES ('g1', ?, ?, 'Comandante')",
      [t, t],
    );
    raw.execute(
      'INSERT INTO recipes (id, created_at, updated_at, method_id, name, '
      'dose_grams, grinder_id, grind_setting) '
      "VALUES ('r1', ?, ?, 'method:v60', 'Basic', 15.0, 'g1', '15')",
      [t, t],
    );
    raw.execute(
      'INSERT INTO brews (id, created_at, updated_at, method_id, dose_grams, '
      'grinder_id, grind_setting, pour_marks_ms, brewed_at) '
      "VALUES ('b1', ?, ?, 'method:v60', 15.0, 'g1', '14', '', ?)",
      [t, t, t],
    );

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);

    final g = await db.select(db.grinders).getSingle();
    expect(
      (g.name, g.clickMin, g.clickMax, g.clickStep),
      ('Comandante', null, null, null),
    );
    expect((g.rpmMin, g.rpmMax), (null, null));
    final r = await db.select(db.recipes).getSingle();
    expect((r.grindSetting, r.grindClicks, r.grindRpm), ('15', null, null));
    final b = await db.select(db.brews).getSingle();
    expect((b.grindSetting, b.grindClicks, b.grindRpm), ('14', null, null));

    await (db.update(db.brews)).write(
      const BrewsCompanion(grindClicks: Value(24.5), grindRpm: Value(1200)),
    );
    await (db.update(db.grinders)).write(
      const GrindersCompanion(
        clickMin: Value(0),
        clickMax: Value(40),
        clickStep: Value(0.5),
        rpmMin: Value(400),
        rpmMax: Value(1200),
      ),
    );
    final after = await db.select(db.brews).getSingle();
    expect((after.grindClicks, after.grindRpm), (24.5, 1200));
    expect((await db.select(db.grinders).getSingle()).clickStep, 0.5);
  });
}
