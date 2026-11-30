// dart format width=80
// ignore_for_file: directives_ordering
// ignore_for_file: unused_local_variable, unused_import
import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      group('from $fromVersion', () {
        for (final toVersion in versions.skip(i + 1)) {
          test('to $toVersion', () async {
            final schema = await verifier.schemaAt(fromVersion);
            final db = AppDatabase(schema.newConnection());
            await verifier.migrateAndValidate(db, toVersion);
            await db.close();
          });
        }
      });
    }
  });

  test('migration from v1 to v2 keeps settings and seeds built-ins', () async {
    final oldSettingsData = <v1.SettingsData>[
      const v1.SettingsData(key: 'themeMode', value: '"dark"'),
      const v1.SettingsData(key: 'lowStockDefaultGrams', value: '80'),
    ];
    final expectedNewSettingsData = <v2.SettingsData>[
      const v2.SettingsData(key: 'themeMode', value: '"dark"'),
      const v2.SettingsData(key: 'lowStockDefaultGrams', value: '80'),
    ];

    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: 2,
      createOld: v1.DatabaseAtV1.new,
      createNew: v2.DatabaseAtV2.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.settings, oldSettingsData);
      },
      validateItems: (newDb) async {
        expect(
          await newDb.select(newDb.settings).get(),
          unorderedEquals(expectedNewSettingsData),
        );
      },
    );
  });

  test('after v1 to v2 upgrade the app database has all built-ins', () async {
    final schema = await verifier.schemaAt(1);
    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, 2);
    // beforeOpen seeds the catalog; the new tables are empty otherwise.
    final expected = CatalogKind.values.fold<int>(
      0,
      (n, k) => n + k.builtInKeys.length,
    );
    expect(await db.select(db.catalogItems).get(), hasLength(expected));
    expect(await db.select(db.coffees).get(), isEmpty);
    expect(await db.select(db.lots).get(), isEmpty);
    expect(await db.select(db.brews).get(), isEmpty);
    final et = await (db.select(
      db.catalogItems,
    )..where((t) => t.id.equals('origin:ET'))).getSingle();
    expect(et.builtInKey, 'ET');
  });
}
