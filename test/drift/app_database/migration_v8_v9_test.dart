import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v8 -> v9 adds
// `sortOrder` to methods and grinders, starting from the order the lists had
// (built-ins in enum order, then custom methods A-Z; grinders A-Z).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  const t = '2026-03-01T12:00:00.000Z';

  test('v8 rows get the order they were shown in', () async {
    final schema = await verifier.schemaAt(8);
    final raw = schema.rawDatabase;
    for (final (id, key, name) in [
      ('m-zeta', null, 'Zeta'),
      ('method:espresso', 'espresso', null),
      ('m-alpha', null, 'alpha'),
      ('method:v60', 'v60', null),
    ]) {
      raw.execute(
        'INSERT INTO brew_methods (id, created_at, updated_at, built_in_key, '
        "name, icon, fields, ratio_basis) VALUES (?, ?, ?, ?, ?, 'cup', "
        "'dose', 'water')",
        [id, t, t, key, name],
      );
    }
    for (final (id, name) in [('g-b', 'b'), ('g-a', 'A')]) {
      raw.execute(
        'INSERT INTO grinders (id, created_at, updated_at, name) '
        'VALUES (?, ?, ?, ?)',
        [id, t, t, name],
      );
    }

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);

    final methods = {
      for (final m in await db.select(db.brewMethods).get()) m.id: m.sortOrder,
    };
    expect(
      [
        methods['method:v60'],
        methods['method:espresso'],
        methods['m-alpha'],
        methods['m-zeta'],
      ],
      [0, 1, 2, 3],
    );
    // Built-ins seeded on open go after them; timestamps are untouched.
    expect(methods['method:chemex'], 4);
    expect(methods, hasLength(BuiltInMethod.values.length + 2));
    final grinders = {
      for (final g in await db.select(db.grinders).get()) g.name: g.sortOrder,
    };
    expect(grinders, {'A': 0, 'b': 1});
    final zeta = await (db.select(
      db.brewMethods,
    )..where((m) => m.id.equals('m-zeta'))).getSingle();
    expect(zeta.updatedAt, DateTime.parse(t));
  });
}
