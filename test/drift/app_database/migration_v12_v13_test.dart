import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v12 -> v13 turns
// pour marks into pours with an unknown end and adds `bloom_pour_end_ms`
// (ADR-0044).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('v12 pour marks become pours with unknown ends', () async {
    final schema = await verifier.schemaAt(12);
    const t = '2026-03-01T12:00:00.000Z';
    for (final (id, marks, total, bloom) in [
      ('b1', '70000,110000', 180000, 40000),
      ('b2', '', null, null),
    ]) {
      schema.rawDatabase.execute(
        'INSERT INTO brews (id, created_at, updated_at, method_id, '
        'dose_grams, total_time_ms, bloom_end_ms, pour_marks_ms, brewed_at) '
        "VALUES (?, ?, ?, 'method:v60', 15.0, ?, ?, ?, ?)",
        [id, t, t, total, bloom, marks, t],
      );
    }
    // A rated brew with a flavour tag: the brews rebuild keeps its children.
    schema.rawDatabase
      ..execute(
        'INSERT INTO catalog_items (id, created_at, updated_at, kind, label) '
        "VALUES ('f1', ?, ?, 'flavor', 'Jasmine')",
        [t, t],
      )
      ..execute(
        'INSERT INTO ratings (brew_id, overall, acidity, notes, created_at, '
        "updated_at) VALUES ('b1', 4, 3, 'Floral', ?, ?)",
        [t, t],
      )
      ..execute(
        'INSERT INTO rating_flavor_tags (brew_id, item_id) '
        "VALUES ('b1', 'f1')",
      );

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);

    final brews = {for (final b in await db.select(db.brews).get()) b.id: b};
    final b1 = brews['b1']!;
    expect(
      b1.timing,
      const BrewTiming(
        totalMs: 180000,
        bloomEndMs: 40000,
        pours: [PourInterval(70000), PourInterval(110000)],
      ),
    );
    expect(b1.bloomPourEndMs, isNull);
    expect(checkBrewTiming(b1.timing), b1.timing);
    expect(brews['b2']!.timing.isEmpty, isTrue);

    final rating = await db.select(db.ratings).getSingle();
    expect(
      (rating.brewId, rating.overall, rating.acidity, rating.notes),
      ('b1', 4, 3, 'Floral'),
    );
    final tag = await db.select(db.ratingFlavorTags).getSingle();
    expect((tag.brewId, tag.itemId), ('b1', 'f1'));
  });
}
