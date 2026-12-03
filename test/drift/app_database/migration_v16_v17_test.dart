import 'dart:convert';

import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/export/export_tables.dart';
import 'package:coffee_diary/core/sync/sync_content.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v16 -> v17 turns
// the two recipe plan columns into `steps` (ADR-0049).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('plans become steps, columns go, indexes stay, stamps and sync '
      'baselines keep matching', () async {
    final schema = await verifier.schemaAt(16);
    const t = '2026-01-01T00:00:00.000Z';
    final raw = schema.rawDatabase;
    void recipe(String id, double? bloom, String? pours) => raw.execute(
      'INSERT INTO recipes (id, created_at, updated_at, method_id, name, '
      'dose_grams, bloom_pour_grams, pour_grams) VALUES '
      "(?, ?, ?, 'method:v60', ?, 15.0, ?, ?)",
      [id, t, t, id, bloom, pours],
    );
    recipe('both', 40.5, '[100.0,110.5]');
    recipe('pours', null, '[120.0]');
    recipe('none', null, null);
    recipe('empty', null, '[]');
    // A linked recipe whose baseline was written by v16 (ADR-0043).
    recipe('source-1:recipes:r1', 40, '[100.0,110.0]');
    final v16Baseline = jsonEncode({
      'methodId': 'method:v60',
      'name': 'source-1:recipes:r1',
      'doseGrams': 15.0,
      'waterGrams': null,
      'beverageGrams': null,
      'waterTempC': null,
      'grinderId': null,
      'grindSetting': null,
      'grindClicks': null,
      'grindRpm': null,
      'notes': null,
      'bloomPourGrams': 40.0,
      'pourGrams': [100.0, 110.0],
    });
    raw.execute(
      'INSERT INTO sync_sources (id, created_at, updated_at, name, base_url, '
      'enabled, removed) VALUES (?, ?, ?, ?, ?, 1, 0)',
      ['source-1', t, t, 'S', 'https://example.org/'],
    );
    raw.execute(
      'INSERT INTO sync_records (id, created_at, updated_at, source_id, '
      'target, record_id, state, baseline, gone_upstream) VALUES (?, ?, ?, '
      "'source-1', 'recipes', 'r1', 'linked', ?, 0)",
      ['source-1:recipes:r1', t, t, v16Baseline],
    );

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);

    final recipes = {
      for (final r in await db.select(db.recipes).get()) r.id: r,
    };
    expect(recipes['both']!.plan, legacyRecipePlan(40.5, [100, 110.5]));
    expect(recipes['pours']!.plan, legacyRecipePlan(null, [120]));
    expect(recipes['none']!.steps, isNull);
    expect(recipes['empty']!.steps, isNull);
    expect(recipes['both']!.updatedAt, DateTime.utc(2026));

    final columns = await db
        .customSelect('SELECT name FROM pragma_table_info(\'recipes\')')
        .get();
    final names = [for (final c in columns) c.read<String>('name')];
    expect(names, contains('steps'));
    expect(names, isNot(contains('bloom_pour_grams')));
    expect(names, isNot(contains('pour_grams')));
    final indexes = await db
        .customSelect("SELECT name FROM pragma_index_list('recipes')")
        .get();
    expect([
      for (final i in indexes) i.read<String>('name'),
    ], containsAll(['recipes_method', 'recipes_grinder']));

    final baseline = (await db.select(db.syncRecords).getSingle()).baseline!;
    final table = exportTableOf('recipes');
    final content = syncContent(table, recipes['source-1:recipes:r1']!);
    expect(SyncContentEquality(db, table)(content, baseline), isTrue);
  });
}
