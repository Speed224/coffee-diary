import 'package:coffee_diary/core/db/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v22 -> v23 adds
// brew_methods.brew_style (built-ins seeded) and brews.quick_taste (R22,
// ADR-0061).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  const created = '2026-01-01T00:00:00.000Z';
  const edited = '2026-02-03T04:05:06.000Z';

  test('built-in filter and immersion methods get their style, the rest '
      'stay null, nothing is touched', () async {
    final schema = await verifier.schemaAt(22);
    final raw = schema.rawDatabase;
    void method(String id, {String? key, String? name}) => raw.execute(
      'INSERT INTO brew_methods (id, created_at, updated_at, built_in_key, '
      'name, icon, fields, ratio_basis, archived, sort_order) VALUES '
      "(?, ?, ?, ?, ?, 'drop', 'dose,water', 'water', 0, 0)",
      [id, created, edited, key, name],
    );
    for (final key in [
      'v60',
      'chemex',
      'hoop',
      'aeropress',
      'frenchPress',
      'espresso',
      'moka',
      'siphon',
      'coldBrew',
    ]) {
      method('method:$key', key: key);
    }
    method('custom-1', name: 'Kalita');
    raw.execute(
      'INSERT INTO brews (id, created_at, updated_at, method_id, '
      'dose_grams, brewed_at) VALUES '
      "('b1', ?, ?, 'method:v60', 15.0, ?)",
      [created, edited, created],
    );

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 23);

    final rows = {
      for (final m in await db.select(db.brewMethods).get()) m.id: m,
    };
    for (final id in ['v60', 'chemex', 'hoop']) {
      expect(rows['method:$id']!.brewStyle, 'percolation', reason: id);
    }
    for (final id in ['aeropress', 'frenchPress']) {
      expect(rows['method:$id']!.brewStyle, 'immersion', reason: id);
    }
    for (final id in [
      'method:espresso',
      'method:moka',
      'method:siphon',
      'method:coldBrew',
      'custom-1',
    ]) {
      expect(rows[id]!.brewStyle, isNull, reason: id);
    }
    // A column the user could not have set: no row looks edited.
    expect(rows['method:v60']!.updatedAt, DateTime.utc(2026, 2, 3, 4, 5, 6));
    expect(rows['custom-1']!.updatedAt, DateTime.utc(2026, 2, 3, 4, 5, 6));

    final brew = await db.select(db.brews).getSingle();
    expect(brew.quickTaste, isNull);
    expect(brew.updatedAt, DateTime.utc(2026, 2, 3, 4, 5, 6));
    expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    await db.close();
  });
}
