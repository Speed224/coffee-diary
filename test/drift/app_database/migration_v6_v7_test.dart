import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/features/stats/data/stats_period.dart';
import 'package:coffee_diary/features/stats/data/stats_repository.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v6 -> v7 only adds
// the `brews_brewed_at` index, so every row must survive untouched and the
// Stats queries must work on the upgraded database.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  const t = '2026-03-01T12:00:00.000Z';

  test('v6 data survives, the index appears, stats read it', () async {
    final schema = await verifier.schemaAt(6);
    final raw = schema.rawDatabase;
    raw.execute(
      'INSERT INTO coffees (id, created_at, updated_at, name, roaster) '
      "VALUES ('c1', ?, ?, 'Kenya AA', 'Rossi')",
      [t, t],
    );
    raw.execute(
      'INSERT INTO lots (id, created_at, updated_at, coffee_id, '
      'weight_grams, price) VALUES (\'l1\', ?, ?, \'c1\', 250, 20.0)',
      [t, t],
    );
    for (final (id, at, dose, ms) in [
      ('b1', '2026-03-05T08:00:00.000Z', 15.0, 120000),
      ('b2', '2026-03-12T08:00:00.000Z', 20.0, null),
    ]) {
      raw.execute(
        'INSERT INTO brews (id, created_at, updated_at, lot_id, method_id, '
        'dose_grams, total_time_ms, pour_marks_ms, brewed_at) '
        "VALUES (?, ?, ?, 'l1', 'method:v60', ?, ?, '', ?)",
        [id, t, t, dose, ms, at],
      );
    }
    raw.execute(
      'INSERT INTO ratings (brew_id, overall, aroma, created_at, updated_at) '
      "VALUES ('b1', 8, 7, ?, ?)",
      [t, t],
    );
    final before = raw.select('SELECT * FROM brews ORDER BY id').toList();
    expect(
      raw.select(
        "SELECT name FROM sqlite_master WHERE name = 'brews_brewed_at'",
      ),
      isEmpty,
    );

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);

    final index = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND tbl_name = 'brews' AND name = 'brews_brewed_at'",
        )
        .get();
    expect(index, hasLength(1));

    final brews = await (db.select(
      db.brews,
    )..orderBy([(b) => OrderingTerm.asc(b.id)])).get();
    expect(brews.map((b) => (b.id, b.doseGrams, b.totalTimeMs)), [
      ('b1', 15.0, 120000),
      ('b2', 20.0, null),
    ]);
    final parts = await (db.select(
      db.brewLots,
    )..orderBy([(p) => OrderingTerm.asc(p.brewId)])).get();
    expect(parts.map((p) => (p.brewId, p.lotId, p.grams)), [
      ('b1', 'l1', 15.0),
      ('b2', 'l1', 20.0),
    ]);
    expect(brews.first.brewedAt, DateTime.utc(2026, 3, 5, 8));
    expect(before, hasLength(2));
    expect((await db.select(db.lots).getSingle()).price, 20.0);
    final rating = await db.select(db.ratings).getSingle();
    expect((rating.brewId, rating.overall, rating.aroma), ('b1', 8, 7));

    final range = StatsRange(
      bucket: StatsBucket.month,
      edges: [DateTime(2026, 3), DateTime(2026, 4)],
    );
    final repo = StatsRepository(db);
    final totals = await repo.watchTotals(range).first;
    expect((totals.brews, totals.grams, totals.rated), (2, 35.0, 1));
    expect(totals.averageOverall, 8.0);
    expect(totals.cost, closeTo(2.8, 1e-9)); // 35 g of a 250 g, 20 bag
    expect(await repo.watchFirstBrewAt().first, DateTime.utc(2026, 3, 5, 8));
    final times = await repo.watchBrewTimes(range).first;
    expect(times.single.medianMs, 120000);
  });

  test('a v6 database without brews gives empty stats', () async {
    final schema = await verifier.schemaAt(6);
    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);
    final repo = StatsRepository(db);
    expect(await repo.watchFirstBrewAt().first, isNull);
    final range = StatsRange(
      bucket: StatsBucket.month,
      edges: [DateTime(2026), DateTime(2026, 2)],
    );
    expect((await repo.watchTotals(range).first).brews, 0);
  });
}
