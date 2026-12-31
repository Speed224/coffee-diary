import 'dart:io';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/temp_dir.dart';
import 'generated/schema.dart';

// An upgrade that fails half way (app killed, storage full) must leave the
// old database as it was, or every later launch fails on a column that is
// already there.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('a failed upgrade rolls back whole and the next launch works', () async {
    final verifier = SchemaVerifier(GeneratedHelper());
    final schema = await verifier.schemaAt(22);
    final raw = schema.rawDatabase;
    List<String> stored() => [
      'version ${raw.userVersion}',
      for (final r in raw.select('SELECT name, sql FROM sqlite_master'))
        '${r['name']}: ${r['sql']}',
    ];
    Future<List<Grinder>> launch() async {
      final db = AppDatabase(schema.newConnection());
      try {
        return await db.select(db.grinders).get();
      } finally {
        await db.close();
      }
    }

    // The last column of v23 → v24 is taken: v22 → v23 succeeds, v23 →
    // v24 fails after three of its four columns.
    raw
      ..execute(
        'INSERT INTO grinders (id, created_at, updated_at, name, archived, '
        "sort_order) VALUES ('g1', '2026-01-01T00:00:00.000Z', "
        "'2026-01-01T00:00:00.000Z', 'Comandante', 0, 0)",
      )
      ..execute('ALTER TABLE grinders ADD dial_reversed INTEGER');
    final before = stored();
    expect(before.first, 'version 22');

    await expectLater(launch(), throwsA(isA<SqliteException>()));
    expect(stored(), before);

    raw.execute('ALTER TABLE grinders DROP COLUMN dial_reversed');
    expect((await launch()).single.name, 'Comandante');
    expect(raw.userVersion, AppDatabase.latestSchemaVersion);
  });

  test('a failed first launch leaves nothing and the next one works', () async {
    final file = File('${createTestDir().path}/new.sqlite');
    Future<List<SyncSource>> launch({bool block = false}) async {
      final db = AppDatabase(
        NativeDatabase(
          file,
          // A view with the name of a later table: creation fails after
          // earlier tables and indexes are in.
          setup: (raw) => block
              ? raw.execute('CREATE VIEW sync_records AS SELECT 1 AS id')
              : raw.execute('DROP VIEW IF EXISTS sync_records'),
        ),
      );
      try {
        return await db.select(db.syncSources).get();
      } finally {
        await db.close();
      }
    }

    await expectLater(launch(block: true), throwsA(isA<SqliteException>()));
    expect(await launch(), hasLength(1));
  });
}
