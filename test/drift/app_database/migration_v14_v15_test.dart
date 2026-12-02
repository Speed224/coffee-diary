import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/sync/sync_ids.dart' show SyncState;
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v14 -> v15 adds
// `sync_sources.removed` (kept sources of released records).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('v14 sources stay listed with their records', () async {
    final schema = await verifier.schemaAt(14);
    const t = '2026-03-01T12:00:00.000Z';
    final raw = schema.rawDatabase
      ..execute(
        'INSERT INTO sync_sources (id, created_at, updated_at, name, '
        "base_url, enabled) VALUES ('s1', ?, ?, 'Club', "
        "'https://example.com/club/', 0)",
        [t, t],
      );
    raw.execute(
      'INSERT INTO sync_records (id, created_at, updated_at, source_id, '
      "target, record_id, state) VALUES ('s1:waters:a', ?, ?, 's1', "
      "'waters', 'a', 'released')",
      [t, t],
    );

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);

    final sources = await db.select(db.syncSources).get();
    expect(sources.map((s) => (s.id, s.enabled, s.removed)), [
      ('s1', false, false),
    ]);
    final record = await db.select(db.syncRecords).getSingle();
    expect((record.sourceId, record.state), ('s1', SyncState.released));
  });
}
