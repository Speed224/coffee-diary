import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/built_ins.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/equipment_order.dart';
import 'package:coffee_diary/core/equipment/grinders_repository.dart';
import 'package:coffee_diary/core/equipment/methods_repository.dart';
import 'package:coffee_diary/core/equipment/water_params.dart';
import 'package:coffee_diary/core/export/export_migrations.dart';
import 'package:coffee_diary/core/export/export_tables.dart';
import 'package:coffee_diary/core/export/import_exception.dart';
import 'package:coffee_diary/core/export/import_normalizer.dart';
import 'package:coffee_diary/core/export/import_reader.dart';
import 'package:coffee_diary/core/export/importer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/core/sync/sync_content.dart';
import 'package:coffee_diary/core/sync/sync_ids.dart';
import 'package:coffee_diary/core/sync/sync_repository.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_db.dart';
import '../../helpers/transfer.dart';

File fixture(String name) => File('test/fixtures/export/$name');

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  test('exportSteps cover every version below the current schema', () {
    expect(exportSteps.keys.toSet(), {
      for (var v = 1; v < AppDatabase.latestSchemaVersion; v++) v,
    });
    expect(AppDatabase.latestSchemaVersion, createTestDb().schemaVersion);
  });

  test('migrateExport sets the version and leaves the input alone', () {
    final input = <String, Object?>{
      'schemaVersion': 3,
      'brews': [
        {'id': 'b', 'doseGrams': 15},
      ],
    };
    final out = migrateExport(input, 3);
    expect(out['schemaVersion'], AppDatabase.latestSchemaVersion);
    expect((out['brews']! as List).single, {
      'id': 'b',
      'doseGrams': 15,
      'methodId': builtInId('method', 'v60'),
      'bloomPourEndMs': null,
      'pours': <Object?>[],
    });
    expect(input['schemaVersion'], 3);
    expect((input['brews']! as List).single, {'id': 'b', 'doseGrams': 15});
    // A current file is only re-stamped; no steps run.
    const latest = AppDatabase.latestSchemaVersion;
    expect(migrateExport({'x': 1}, latest), {'x': 1, 'schemaVersion': latest});
  });

  Future<(AppDatabase, ImportPlan)> readFixture(String name) async {
    final db = createTestDb();
    final plan = await planOf(db, fixture(name).readAsStringSync());
    return (db, plan);
  }

  test('v1: settings only', () async {
    final (db, plan) = await readFixture('v1.json');
    expect(plan.sourceSchemaVersion, 1);
    expect(plan.appVersion, '0.0.1');
    expect(plan.exportedAt, DateTime.utc(2026, 1, 2, 3, 4, 5));
    expect(plan.settings.handedness, Handedness.left);
    expect(plan.settings.locale, const Locale('it'));
    expect(plan.settings.lowStockDefaultGrams, 75);
    for (final key in plan.rows.keys) {
      expect(plan.count(key), 0, reason: key);
    }
    // Applying it into a device replaces the settings and keeps built-ins.
    await Importer(
      db,
      cancelReminders: () async {},
    ).apply(plan, ImportMode.replace);
    expect((await db.select(db.catalogItems).get()), isNotEmpty);
    expect((await TestTransfer(db).stored()).handedness, Handedness.left);
  });

  test('v2: stock without equipment, brews or ratings', () async {
    final (_, plan) = await readFixture('v2.json');
    expect(plan.sourceSchemaVersion, 2);
    expect(plan.count('catalogItems'), 2);
    expect(plan.count('coffees'), 1);
    // The origin and the process now hang on the coffee's origin (R20).
    expect(plan.count('coffeeOrigins'), 1);
    expect(plan.count('coffeeOriginItems'), 2);
    expect(plan.count('lots'), 1);
    expect(plan.count('brews'), 0);
    expect(plan.count('brewMethods'), 0);
    expect(plan.count('ratings'), 0);
    // Old "center" (rc.8 and earlier) looked like today's center-left.
    expect(plan.settings.handedness, Handedness.centerLeft);
  });

  test('v3: a brew gets method:v60 and no pour marks', () async {
    final (_, plan) = await readFixture('v3.json');
    expect(plan.sourceSchemaVersion, 3);
    final brew = plan.rows['brews']!.single as Brew;
    expect(brew.methodId, 'method:v60');
    expect(brew.pours, isEmpty);
    expect(brew.doseGrams, 15.0);
    expect((plan.rows['brewLots']!.single as BrewLot).lotId, 'lot-1');
    expect(plan.count('grinders'), 1);
    expect(plan.count('recipes'), 1);
    // The dose is always on, so the method keeps it (and the fields it had);
    // the v15 step adds the yield to the built-in V60 (ADR-0047).
    final method = plan.rows['brewMethods']!.single as BrewMethod;
    expect(method.fields, {
      BrewField.dose,
      BrewField.water,
      BrewField.beverage,
      BrewField.temperature,
    });
    expect(plan.count('ratings'), 0);
  });

  test('v4: pour marks sorted, no ratings', () async {
    final (_, plan) = await readFixture('v4.json');
    expect(plan.sourceSchemaVersion, 4);
    final brew = plan.rows['brews']!.single as Brew;
    expect(brew.pours, const [PourInterval(60000), PourInterval(90000)]);
    expect(brew.totalTimeMs, 180000);
    expect(plan.count('ratings'), 0);
    expect(plan.count('ratingFlavorTags'), 0);
    expect(plan.settings.ratingReminderMinutes, 10);
  });

  test('old backups: reminder delay 0 imports as notifications off (R8)', () {
    final off = normalizeImportedSettings({'ratingReminderMinutes': 0});
    expect(off.notifications, isFalse);
    expect(off.ratingReminderMinutes, 15);
    expect(
      normalizeImportedSettings({'ratingReminderMinutes': 240})
          .ratingReminderMinutes,
      60,
    );
  });

  test('v5: ratings and tags', () async {
    final (_, plan) = await readFixture('v5.json');
    expect(plan.sourceSchemaVersion, 5);
    final rating = plan.rows['ratings']!.single as Rating;
    expect(rating.brewId, 'brew-1');
    expect(rating.overall, 8);
    expect(rating.acidity, isNull);
    expect(plan.count('ratingFlavorTags'), 1);
    expect(plan.settings.timerSound, isFalse);
  });

  test(
    'v6: the coffee keeps its relative photo path (bare JSON: no files)',
    () async {
      final (_, plan) = await readFixture('v6.json');
      expect(plan.sourceSchemaVersion, 6);
      // A bare data.json carries no photos: the path is dropped (spec §2.4).
      final coffee = plan.rows['coffees']!.single as Coffee;
      expect(coffee.photoPath, isNull);
      expect(plan.photos, isEmpty);
      expect(plan.count('ratings'), 1);
    },
  );

  test('v6 ZIP with a photo imports the file and the path', () async {
    final t = TestTransfer(createTestDb());
    final plan = await t.transfer.readImport(fixture('v6.zip'));
    expect(plan.sourceSchemaVersion, 6);
    const name = 'photos/0a1b2c3d-0000-4000-8000-000000000001.jpg';
    expect(plan.photos, {name});
    expect((plan.rows['coffees']!.single as Coffee).photoPath, name);
    await t.transfer.applyImport(plan, ImportMode.replace);
    expect(t.photos.fileOf(name).existsSync(), isTrue);
    expect(t.photos.fileOf(name).readAsBytesSync().take(2), [0xFF, 0xD8]);
    final text = await exportText(t.db, photos: t.photos);
    expect(text, contains('"photoPath":"$name"'));
  });

  test('v6: current shape, index-only step to v7', () async {
    final (_, plan) = await readFixture('v6.json');
    expect(plan.sourceSchemaVersion, 6);
    expect(plan.count('brews'), 1);
    expect(plan.count('ratings'), 1);
    expect(exportSteps[6]!({'x': 1}), {'x': 1});
  });

  test(
    'v7: grinder without scales, recipe and brew with a grind setting',
    () async {
      final (_, plan) = await readFixture('v7.json');
      expect(plan.sourceSchemaVersion, 7);
      final grinder = plan.rows['grinders']!.single as Grinder;
      expect(grinder.clickMin, isNull);
      expect(grinder.rpmMax, isNull);
      final recipe = plan.rows['recipes']!.single as Recipe;
      expect(
        (recipe.grindSetting, recipe.grindClicks, recipe.grindRpm),
        ('15', null, null),
      );
      final brew = plan.rows['brews']!.single as Brew;
      expect(
        (brew.grindSetting, brew.grindClicks, brew.grindRpm),
        ('14', null, null),
      );
      expect(exportSteps[7]!({'x': 1}), {'x': 1});
    },
  );

  test('v8: methods and grinders get the default order', () async {
    final (_, plan) = await readFixture('v8.json');
    expect(plan.sourceSchemaVersion, 8);
    final methods = {
      for (final m in plan.rows['brewMethods']!.cast<BrewMethod>())
        m.id: m.sortOrder,
    };
    // Built-ins in enum order, then custom methods.
    expect(methods, {
      'method:v60': 0,
      'method:espresso': 1,
      'method-custom': 2,
    });
    final grinders = {
      for (final g in plan.rows['grinders']!.cast<Grinder>())
        g.name: g.sortOrder,
    };
    expect(grinders, {'baratza': 0, 'Comandante': 1});
    expect(exportSteps[8]!({'x': 1}), {'x': 1});
  });

  test('v9: no waters, brews keep no water', () async {
    final (_, plan) = await readFixture('v9.json');
    expect(plan.sourceSchemaVersion, 9);
    expect(plan.count('waters'), 0);
    final brew = plan.rows['brews']!.single as Brew;
    expect(
      (brew.id, brew.grinderId, brew.waterId),
      ('brew-1', 'grinder-1', null),
    );
    final grinders = {
      for (final g in plan.rows['grinders']!.cast<Grinder>())
        g.name: g.sortOrder,
    };
    // The stored user order is kept as it is (no default order in v9).
    expect(grinders, {'Comandante': 1, 'baratza': 0});
    expect(exportSteps[9]!({'x': 1}), {'x': 1});
  });

  test('v10: waters keep every value, no conductivity, no presets', () async {
    final (_, plan) = await readFixture('v10.json');
    expect(plan.sourceSchemaVersion, 10);
    final waters = plan.rows['waters']!.cast<Water>();
    expect(waters.map((w) => (w.id, w.archived, w.conductivityUsCm)), [
      ('water-1', false, null),
      ('water-2', true, null),
    ]);
    final casa = waters.first;
    expect(
      (casa.kind, casa.tdsMgL, casa.ph, casa.sulfateMgL, casa.nitrateMgL),
      (WaterKind.tap, 310.5, 7.6, 30.25, 8.0),
    );
    expect((plan.rows['brews']!.single as Brew).waterId, 'water-1');
    expect(exportSteps[10]!({'x': 1}), {'x': 1});
  });

  test('v11: coffees get no altitude, conductivity is kept', () async {
    final (_, plan) = await readFixture('v11.json');
    expect(plan.sourceSchemaVersion, 11);
    final coffee = plan.rows['coffees']!.single as Coffee;
    final origin = plan.rows['coffeeOrigins']!.single as CoffeeOrigin;
    expect(origin.coffeeId, coffee.id);
    expect(
      (origin.region, origin.altitudeMinM, origin.altitudeMaxM),
      ('Gedeo', null, null),
    );
    final waters = plan.rows['waters']!.cast<Water>();
    expect(waters.map((w) => w.conductivityUsCm), [520.5, null]);
    expect(exportSteps[11]!({'x': 1}), {'x': 1});
  });

  test('v12: pour marks become pours with unknown ends', () async {
    final (_, plan) = await readFixture('v12.json');
    expect(plan.sourceSchemaVersion, 12);
    final brew = plan.rows['brews']!.single as Brew;
    expect(
      (brew.totalTimeMs, brew.bloomPourEndMs, brew.bloomEndMs),
      (180000, null, 40000),
    );
    expect(brew.pours, const [PourInterval(70000), PourInterval(110000)]);
    expect(brew.timing.drawdownMs, isNull);
    final origin = plan.rows['coffeeOrigins']!.single as CoffeeOrigin;
    expect((origin.altitudeMinM, origin.altitudeMaxM), (1800, 2100));
  });

  test('v13: untouched unused presets are dropped; a replace seeds the '
      'default source, a merge does not', () async {
    final (_, plan) = await readFixture('v13.json');
    expect(plan.sourceSchemaVersion, 13);
    expect(plan.rows['waters']!.map((w) => (w as Water).id), [
      'water-1',
      'water:panna', // edited
      'water:fiuggi', // used by brew-1
      'water:boario', // archived
    ]);
    expect(plan.count('syncSources'), 0);

    final replaced = createTestDb();
    await SyncRepository(replaced).removeSource(defaultSourceId);
    await replaceWith(replaced, fixture('v13.json').readAsStringSync());
    expect(
      (await replaced.select(replaced.syncSources).get()).map((s) => s.id),
      [defaultSourceId],
    );
    // A current file is the truth: a removed default source stays removed.
    await SyncRepository(replaced).removeSource(defaultSourceId);
    await replaceWith(replaced, await exportText(replaced));
    expect(await replaced.select(replaced.syncSources).get(), isEmpty);

    final merged = createTestDb();
    await SyncRepository(merged).removeSource(defaultSourceId);
    await Importer(
      merged,
      cancelReminders: () async {},
    ).apply(plan, ImportMode.merge);
    expect(await merged.select(merged.syncSources).get(), isEmpty);
  });

  test('v14: every source is listed (removed: false)', () async {
    final (_, plan) = await readFixture('v14.json');
    expect(plan.sourceSchemaVersion, 14);
    final sources = plan.rows['syncSources']!.cast<SyncSource>();
    expect(sources.map((s) => (s.id, s.removed)), [
      (defaultSourceId, false),
      ('source-1', false),
    ]);
    expect(plan.count('syncRecords'), 1);
    expect(exportSteps[14]!({'x': 1}), {'x': 1});
  });

  test('v15: built-ins gain the yield (not espresso); no grams', () async {
    final (_, plan) = await readFixture('v15.json');
    expect(plan.sourceSchemaVersion, 15);
    final methods = {
      for (final m in plan.rows['brewMethods']!.cast<BrewMethod>()) m.id: m,
    };
    expect(methods['method:v60']!.fields, contains(BrewField.beverage));
    expect(methods['method:v60']!.updatedAt, DateTime.utc(2026, 5));
    expect(
      methods['method:espresso']!.fields,
      isNot(contains(BrewField.beverage)),
    );
    expect(
      methods['method-custom']!.fields,
      isNot(contains(BrewField.beverage)),
    );
    final brew = plan.rows['brews']!.cast<Brew>().last;
    expect(brew.pours, const [
      PourInterval(45000, 65000),
      PourInterval(75000, 95000),
    ]);
    expect(brew.bloomPourGrams, isNull);
    final recipe = plan.rows['recipes']!.single as Recipe;
    expect(recipe.steps, isNull);
  });

  test('v16: the plan columns become steps, rows and sync baselines '
      '(ADR-0049)', () async {
    final (db, plan) = await readFixture('v16.json');
    expect(plan.sourceSchemaVersion, 16);
    final recipes = {
      for (final r in plan.rows['recipes']!.cast<Recipe>()) r.id: r,
    };
    expect(recipes['recipe-1']!.steps, isNull);
    expect(recipes['recipe-2']!.plan, legacyRecipePlan(40.5, [100, 110.5]));
    expect(recipes['recipe-3']!.plan, legacyRecipePlan(null, [120, 130]));
    expect(recipes['recipe-2']!.updatedAt, recipes['recipe-1']!.updatedAt);
    final baseline = plan.rows['syncRecords']!
        .cast<SyncRecord>()
        .singleWhere((r) => r.target == 'recipes')
        .baseline!;
    final content = jsonDecode(baseline) as Map<String, Object?>;
    expect(content.keys, isNot(contains('pourGrams')));
    expect(content['steps'], [
      {'kind': 'bloom', 'grams': 40.0},
      {'kind': 'pour', 'grams': 100.0},
      {'kind': 'pour', 'grams': 110.0},
    ]);
    // A linked recipe's baseline equals its row's content: not "edited".
    await Importer(
      db,
      cancelReminders: () async {},
    ).apply(plan, ImportMode.replace);
    final linked = recipes['source-1:recipes:v60-plan']!;
    final now = syncContent(exportTableOf('recipes'), linked);
    expect(
      SyncContentEquality(db, exportTableOf('recipes'))(now, baseline),
      isTrue,
    );
    // A row with both shapes is invalid data.
    expect(
      () => exportSteps[16]!({
        'recipes': [
          {
            'steps': <Object>[],
            'pourGrams': <num>[1],
          },
        ],
      }),
      throwsFormatException,
    );
  });

  test('v17: a coffee has no label colour (Automatic); a colour round-trips '
      '(ADR-0052)', () async {
    final (db, plan) = await readFixture('v17.json');
    expect(plan.sourceSchemaVersion, 17);
    expect(plan.rows['coffees']!.cast<Coffee>().single.labelColor, isNull);
    await Importer(
      db,
      cancelReminders: () async {},
    ).apply(plan, ImportMode.replace);
    await (db.update(db.coffees))
        .write(const CoffeesCompanion(labelColor: Value('forest')));
    final other = createTestDb();
    await replaceWith(other, await exportText(db));
    expect(
      (await other.select(other.coffees).getSingle()).labelColor,
      'forest',
    );
  });

  test('v18: no removals; they round-trip from v19 on (ADR-0054)', () async {
    final (db, plan) = await readFixture('v18.json');
    expect(plan.sourceSchemaVersion, 18);
    expect(plan.rows['lotWithdrawals'], isEmpty);
    expect(plan.rows['lots'], hasLength(1));
    await Importer(
      db,
      cancelReminders: () async {},
    ).apply(plan, ImportMode.replace);
    await LotsRepository(db).removeGrams('lot-1', 18.5, reason: 'Spilled');
    final text = await exportText(db);
    expect(
      text,
      contains('"schemaVersion":${AppDatabase.latestSchemaVersion}'),
    );
    final other = createTestDb();
    await replaceWith(other, text);
    expect(
      (await other.select(other.lotWithdrawals).getSingle()).reason,
      'Spilled',
    );
  });

  test('v19: no opened date (null); it round-trips and merges from v20 on '
      '(ADR-0055)', () async {
    final (db, plan) = await readFixture('v19.json');
    expect(plan.sourceSchemaVersion, 19);
    final lot = plan.rows['lots']!.single as Lot;
    expect(lot.openedDate, isNull);
    expect(plan.count('lotWithdrawals'), 1);
    expect(exportSteps[19]!({'x': 1}), {'x': 1});
    await Importer(
      db,
      cancelReminders: () async {},
    ).apply(plan, ImportMode.replace);
    await (db.update(db.lots)..where((t) => t.id.equals('lot-1'))).write(
      LotsCompanion(
        openedDate: Value(DateTime.utc(2026, 11, 28)),
        updatedAt: Value(DateTime.utc(2027)),
      ),
    );
    final text = await exportText(db);
    expect(text, contains('"openedDate":"2026-11-28'));
    final other = createTestDb();
    await replaceWith(other, text);
    expect(
      (await other.select(other.lots).getSingle()).openedDate,
      DateTime.utc(2026, 11, 28),
    );
    expect(await exportText(other), text);

    // Merge: the newer updatedAt wins, the older file leaves the date alone.
    await Importer(
      other,
      cancelReminders: () async {},
    ).apply(plan, ImportMode.merge);
    expect(
      (await other.select(other.lots).getSingle()).openedDate,
      DateTime.utc(2026, 11, 28),
    );
    final newer = createTestDb();
    await replaceWith(newer, fixture('v19.json').readAsStringSync());
    await (newer.update(newer.lots)).write(
      LotsCompanion(
        openedDate: Value(DateTime.utc(2026, 12)),
        updatedAt: Value(DateTime.utc(2028)),
      ),
    );
    await Importer(
      other,
      cancelReminders: () async {},
    ).apply(await planOf(other, await exportText(newer)), ImportMode.merge);
    expect(
      (await other.select(other.lots).getSingle()).openedDate,
      DateTime.utc(2026, 12),
    );
  });

  test('v20: coffees get favorite false, no TDS, no burrs, no items '
      '(ADR-0058)', () async {
    final (db, plan) = await readFixture('v20.json');
    expect(plan.sourceSchemaVersion, 20);
    expect(plan.count('coffees'), 2);
    expect(plan.count('grinders'), 2);
    expect(plan.count('brews'), 3);
    expect(plan.count('lotWithdrawals'), 1);
    expect(plan.count('maintenanceItems'), 0);
    expect(
      plan.rows['coffees']!.cast<Coffee>().map((c) => c.favorite),
      everyElement(isFalse),
    );
    expect(
      plan.rows['brews']!.cast<Brew>().map((b) => b.tdsPercent),
      everyElement(isNull),
    );
    expect(
      plan.rows['grinders']!.cast<Grinder>().map(
        (g) => (g.burrType, g.burrSizeMm),
      ),
      everyElement((null, null)),
    );
    // The step only fills what is missing.
    expect(exportSteps[20]!({'x': 1}), {'x': 1});
    expect(
      (exportSteps[20]!({
                'coffees': [
                  {'id': 'a'},
                  {'id': 'b', 'favorite': true},
                ],
              })['coffees']!
              as List)
          .map((c) => (c as Map)['favorite']),
      [false, true],
    );

    await Importer(
      db,
      cancelReminders: () async {},
    ).apply(plan, ImportMode.replace);
    // New values round-trip and travel by the row's updatedAt.
    await (db.update(db.coffees)..where((t) => t.id.equals('coffee-2'))).write(
      const CoffeesCompanion(favorite: Value(true)),
    );
    await (db.update(db.brews)..where((t) => t.id.equals('brew-3'))).write(
      const BrewsCompanion(tdsPercent: Value(1.38)),
    );
    await (db.update(
      db.grinders,
    )..where((t) => t.id.equals('grinder-1'))).write(
      const GrindersCompanion(burrType: Value('flat'), burrSizeMm: Value(64)),
    );
    await GrindersRepository(db).reorder(['grinder-2', 'grinder-1']);
    await db
        .into(db.maintenanceItems)
        .insert(
          MaintenanceItemsCompanion.insert(
            id: 'm-1',
            name: 'Clean',
            grinderId: const Value('grinder-1'),
            intervalGrams: const Value(5000),
            lastDoneAt: DateTime.utc(2026, 12),
            createdAt: DateTime.utc(2026, 12),
            updatedAt: DateTime.utc(2026, 12),
          ),
        );
    final text = await exportText(db);
    expect(
      text,
      contains('"schemaVersion":${AppDatabase.latestSchemaVersion}'),
    );
    final other = createTestDb();
    await replaceWith(other, text);
    expect(await exportText(other), text);
    expect(
      (await (other.select(
        other.coffees,
      )..where((t) => t.id.equals('coffee-2'))).getSingle()).favorite,
      isTrue,
    );
    expect(
      (await (other.select(
        other.brews,
      )..where((t) => t.id.equals('brew-3'))).getSingle()).tdsPercent,
      1.38,
    );
    expect((await other.select(other.maintenanceItems).getSingle()).id, 'm-1');
  });

  test('v21: each bagged brew becomes one part with grams = dose '
      '(ADR-0059)', () async {
    final (db, plan) = await readFixture('v21.json');
    expect(plan.sourceSchemaVersion, 21);
    expect(plan.count('brews'), 4);
    expect(plan.count('lots'), 3);
    expect(plan.count('ratings'), 1);
    expect(
      plan.rows['brewLots']!.cast<BrewLot>().map(
        (p) => (p.brewId, p.lotId, p.grams, p.position),
      ),
      [
        ('brew-1', 'lot-1', 15.0, 0),
        ('brew-2', 'lot-1', 15.0, 0),
        ('brew-3', 'lot-3', 18.0, 0),
      ],
    );
    // The step only converts what is there.
    expect(exportSteps[21]!({'x': 1}), {'x': 1});
    // ADR-0060: region, altitude, origin and process move to the origin
    // `<coffeeId>:origin`; the roast level stays on the coffee.
    expect(
      plan.rows['coffeeOrigins']!.cast<CoffeeOrigin>().map(
        (o) => (o.id, o.coffeeId, o.position, o.percent, o.region),
      ),
      [
        ('coffee-1:origin', 'coffee-1', 0, null, 'Gedeo'),
        ('coffee-2:origin', 'coffee-2', 0, null, 'Kivu'),
      ],
    );
    expect(
      plan.rows['coffeeOriginItems']!.cast<CoffeeOriginItem>().map(
        (l) => (l.originId, l.itemId),
      ),
      [('coffee-1:origin', 'origin:ET'), ('coffee-1:origin', 'process:washed')],
    );
    expect(
      plan.rows['coffeeCatalogItems']!.cast<CoffeeCatalogItem>().map(
        (l) => l.itemId,
      ),
      ['roastLevel:light'],
    );

    await Importer(
      db,
      cancelReminders: () async {},
    ).apply(plan, ImportMode.replace);
    final text = await exportText(db);
    expect(
      text,
      contains('"schemaVersion":${AppDatabase.latestSchemaVersion}'),
    );
    expect(text, isNot(contains('"lotId":"lot-1","methodId"')));
    expect(
      text,
      contains('{"brewId":"brew-1","lotId":"lot-1","grams":15.0,"position":0}'),
    );
    final other = createTestDb();
    await replaceWith(other, text);
    expect(await exportText(other), text);
  });

  test('the user order survives export and replace import', () async {
    final db = createTestDb();
    await replaceWith(db, fixture('v8.json').readAsStringSync());
    await MethodsRepository(db).reorder(['method-custom', 'method:espresso']);
    await GrindersRepository(db).reorder(['grinder-1']);
    final other = createTestDb();
    await replaceWith(other, await exportText(db));
    final methods = await other.select(other.brewMethods).get()
      ..sort(compareMethods);
    expect(methods.map((m) => m.id).take(3), [
      'method-custom',
      'method:espresso',
      'method:v60',
    ]);
    final grinders = sortByUserOrder(await other.select(other.grinders).get());
    expect(grinders.map((g) => g.id), ['grinder-1', 'grinder-2']);
  });

  for (final name in [
    'v1',
    'v2',
    'v3',
    'v4',
    'v5',
    'v6',
    'v7',
    'v8',
    'v9',
    'v10',
    'v11',
    'v12',
    'v13',
  ]) {
    test(
      '$name can be replace-imported and re-exports as the current version',
      () async {
        final db = createTestDb();
        await replaceWith(db, fixture('$name.json').readAsStringSync());
        final text = await exportText(db);
        expect(text, contains('"schemaVersion":${db.schemaVersion}'));
        // A second pass is stable.
        final other = createTestDb();
        await replaceWith(other, text);
        expect(await exportText(other), text);
      },
    );
  }

  test('the ZIP made by the zip CLI imports (extra entries ignored)', () async {
    final db = createTestDb();
    final plan = await TestTransfer(db).transfer
        .readImport(File('test/fixtures/export/cli.zip'));
    expect(plan.count('ratings'), 1);
    expect(plan.sourceSchemaVersion, 5);
  });

  test('v23: grinders get no calibration and a normal dial; set values '
      'round-trip, invalid ones are refused (ADR-0063)', () async {
    final (db, plan) = await readFixture('v23.json');
    expect(plan.sourceSchemaVersion, 23);
    final grinder = plan.rows['grinders']!.single as Grinder;
    expect(
      (
        grinder.clickMicrons,
        grinder.clicksPerNumber,
        grinder.clicksPerTurn,
        grinder.dialReversed,
      ),
      (null, null, null, false),
    );
    expect((plan.rows['brews']!.single as Brew).quickTaste, 'sour');
    expect(
      exportSteps[23]!({
        'grinders': [
          {'id': 'a'},
        ],
      })['grinders'],
      [
        {'id': 'a', 'dialReversed': false},
      ],
    );

    await Importer(
      db,
      cancelReminders: () async {},
    ).apply(plan, ImportMode.replace);
    await (db.update(db.grinders)).write(
      const GrindersCompanion(
        clickMicrons: Value(12.5),
        clicksPerNumber: Value(5),
        clicksPerTurn: Value(50),
        dialReversed: Value(true),
      ),
    );
    final text = await exportText(db);
    final other = createTestDb();
    await replaceWith(other, text);
    expect(await exportText(other), text);
    expect((await other.select(other.grinders).getSingle()).clickMicrons, 12.5);

    await expectLater(
      planOf(
        createTestDb(),
        text.replaceFirst('"clicksPerNumber":5', '"clicksPerNumber":11'),
      ),
      throwsA(
        isA<ImportException>().having((e) => e.table, 'table', 'grinders'),
      ),
    );
  });
}
