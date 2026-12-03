import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

// Hand-written companion of the generated migration tests: v15 -> v16 adds the
// pour grams columns and the yield to built-in methods (ADR-0047).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;
  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('built-ins gain the yield unless espresso dropped it; pours keep '
      'their times and read without grams', () async {
    final schema = await verifier.schemaAt(15);
    const t = '2026-01-01T00:00:00.000Z';
    final raw = schema.rawDatabase;
    void method(String key, String fields, {String? name}) => raw.execute(
      'INSERT INTO brew_methods (id, created_at, updated_at, built_in_key, '
      'name, icon, fields, ratio_basis, archived, sort_order) VALUES '
      "(?, ?, ?, ?, ?, 'drop', ?, 'water', 0, 0)",
      [
        name == null ? 'method:$key' : key,
        t,
        t,
        name == null ? key : null,
        name,
        fields,
      ],
    );
    // V60 customized (no bloom): still gains the yield.
    method('v60', 'dose,water,temperature,pours');
    // Espresso without the yield: the user removed it; it stays removed.
    method('espresso', 'dose,temperature');
    method('custom-1', 'dose,water', name: 'Kalita');
    raw
      ..execute(
        'INSERT INTO brews (id, created_at, updated_at, method_id, '
        'dose_grams, total_time_ms, bloom_end_ms, pours, brewed_at) VALUES '
        "('b1', ?, ?, 'method:v60', 15.0, 90000, 30000, "
        '\'[{"startMs":40000,"endMs":60000}]\', ?)',
        [t, t, t],
      )
      ..execute(
        'INSERT INTO recipes (id, created_at, updated_at, method_id, name, '
        "dose_grams) VALUES ('r1', ?, ?, 'method:v60', 'Plain', 15.0)",
        [t, t],
      );

    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);

    final methods = {
      for (final m in await db.select(db.brewMethods).get()) m.id: m,
    };
    final v60 = methods['method:v60']!;
    expect(v60.fields, {
      BrewField.dose,
      BrewField.water,
      BrewField.beverage,
      BrewField.temperature,
      BrewField.pours,
    });
    expect(v60.updatedAt.isAfter(DateTime.utc(2026)), isTrue);
    final espresso = methods['method:espresso']!;
    expect(espresso.fields, {BrewField.dose, BrewField.temperature});
    expect(espresso.updatedAt, DateTime.utc(2026));
    expect(methods['custom-1']!.fields, {BrewField.dose, BrewField.water});
    // Built-ins missing from the v15 file are seeded with the new defaults.
    expect(methods['method:chemex']!.fields, contains(BrewField.beverage));

    final brew = await db.select(db.brews).getSingle();
    expect(brew.pours, const [PourInterval(40000, 60000)]);
    expect(brew.bloomPourGrams, isNull);
    final recipe = await db.select(db.recipes).getSingle();
    expect(recipe.pourPlan.isEmpty, isTrue);
  });
}
