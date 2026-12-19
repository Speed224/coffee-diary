// dart format width=80
// ignore_for_file: directives_ordering
// ignore_for_file: unused_local_variable, unused_import
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:coffee_diary/core/rating/rating.dart';
import 'package:coffee_diary/core/rating/ratings_repository.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;
import 'generated/schema_v4.dart' as v4;
import 'generated/schema_v23.dart' as v23;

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
        // The app database seeds on open, so it only opens the latest schema.
        for (final toVersion
            in versions.skip(i + 1).where((v) => v == versions.last)) {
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

  test('migration from v1 keeps settings and seeds built-ins', () async {
    final oldSettingsData = <v1.SettingsData>[
      const v1.SettingsData(key: 'themeMode', value: '"dark"'),
      const v1.SettingsData(key: 'lowStockDefaultGrams', value: '80'),
    ];
    final expectedNewSettingsData = <v23.SettingsData>[
      const v23.SettingsData(key: 'themeMode', value: '"dark"'),
      const v23.SettingsData(key: 'lowStockDefaultGrams', value: '80'),
    ];

    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: AppDatabase.latestSchemaVersion,
      createOld: v1.DatabaseAtV1.new,
      createNew: v23.DatabaseAtV23.new,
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

  test('after v1 upgrade the app database has all built-ins', () async {
    final schema = await verifier.schemaAt(1);
    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);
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

  test(
    'migration from v2 to v13 keeps rows and seeds built-in methods',
    () async {
      await verifier.testWithDataIntegrity(
        oldVersion: 2,
        newVersion: AppDatabase.latestSchemaVersion,
        createOld: v2.DatabaseAtV2.new,
        createNew: v23.DatabaseAtV23.new,
        openTestedDatabase: AppDatabase.new,
        createItems: (batch, oldDb) {
          batch.insert(
            oldDb.settings,
            const v2.SettingsData(key: 'themeMode', value: '"dark"'),
          );
        },
        validateItems: (newDb) async {
          expect(await newDb.select(newDb.settings).get(), [
            const v23.SettingsData(key: 'themeMode', value: '"dark"'),
          ]);
        },
      );
    },
  );

  test('after v2 to v13 upgrade the built-in methods exist', () async {
    final schema = await verifier.schemaAt(2);
    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);
    expect(
      await db.select(db.brewMethods).get(),
      hasLength(BuiltInMethod.values.length),
    );
    expect(await db.select(db.grinders).get(), isEmpty);
    expect(await db.select(db.recipes).get(), isEmpty);
  });

  test(
    'v2 data survives the upgrade to v13 and new tables are usable',
    () async {
      const t = '2026-03-01T12:00:00.000Z';
      const custom = v2.CatalogItemsData(
        id: 'custom1',
        createdAt: t,
        updatedAt: t,
        kind: 'process',
        label: 'Frozen',
      );
      const coffee = v2.CoffeesData(
        id: 'c1',
        createdAt: t,
        updatedAt: t,
        name: 'Kenya AA',
        roaster: 'R',
      );
      const link = v2.CoffeeCatalogItemsData(coffeeId: 'c1', itemId: 'custom1');
      const lot = v2.LotsData(
        id: 'l1',
        createdAt: t,
        updatedAt: t,
        coffeeId: 'c1',
        weightGrams: 250,
        archived: 0,
        price: 12.5,
      );
      const brew = v2.BrewsData(
        id: 'b1',
        createdAt: t,
        updatedAt: t,
        lotId: 'l1',
        doseGrams: 18.5,
        brewedAt: t,
      );
      const setting = v2.SettingsData(key: 'themeMode', value: '"dark"');

      await verifier.testWithDataIntegrity(
        oldVersion: 2,
        newVersion: AppDatabase.latestSchemaVersion,
        createOld: v2.DatabaseAtV2.new,
        createNew: v23.DatabaseAtV23.new,
        openTestedDatabase: AppDatabase.new,
        createItems: (batch, oldDb) {
          batch.insert(oldDb.settings, setting);
          batch.insert(oldDb.catalogItems, custom);
          batch.insert(oldDb.coffees, coffee);
          batch.insert(oldDb.coffeeCatalogItems, link);
          batch.insert(oldDb.lots, lot);
          batch.insert(oldDb.brews, brew);
        },
        validateItems: (newDb) async {
          final items = await newDb.select(newDb.catalogItems).get();
          final survivor = items.singleWhere((i) => i.id == 'custom1');
          expect(survivor.label, 'Frozen');
          expect(survivor.builtInKey, isNull);
          expect(survivor.kind, 'process');
          // Built-in catalog values are seeded next to the custom one.
          expect(items.where((i) => i.builtInKey != null), isNotEmpty);

          final c = await newDb.select(newDb.coffees).getSingle();
          expect(
            (c.id, c.name, c.roaster, c.createdAt),
            ('c1', 'Kenya AA', 'R', t),
          );
          final l = await newDb.select(newDb.lots).getSingle();
          expect((l.weightGrams, l.price, l.archived), (250, 12.5, 0));
          final b = await newDb.select(newDb.brews).getSingle();
          final part = await newDb.select(newDb.brewLots).getSingle();
          expect((part.lotId, b.doseGrams), ('l1', 18.5));
          expect(
            (b.methodId, b.pours, b.totalTimeMs),
            ('method:v60', '[]', null),
          );
          // A process link moved to the coffee's origin (ADR-0060).
          final links = await newDb.select(newDb.coffeeOriginItems).get();
          expect(links.single.itemId, 'custom1');
          final settings = await newDb.select(newDb.settings).get();
          expect(settings.single.value, '"dark"');

          final methods = await newDb.select(newDb.brewMethods).get();
          expect(methods, hasLength(BuiltInMethod.values.length));
          const converter = BrewFieldSetConverter();
          for (final m in BuiltInMethod.values) {
            final row = methods.singleWhere((r) => r.builtInKey == m.name);
            expect(row.id, 'method:${m.name}');
            expect(converter.fromSql(row.fields), m.fields);
            expect(row.ratioBasis, m.ratioBasis.name);
          }
        },
      );
    },
  );

  test('a v13 database created by upgrade accepts recipe rows', () async {
    final schema = await verifier.schemaAt(2);
    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);
    await db.customStatement('PRAGMA foreign_keys = ON');
    final t = DateTime.utc(2026);
    await db
        .into(db.grinders)
        .insert(
          GrindersCompanion.insert(
            id: 'g',
            name: 'G',
            createdAt: t,
            updatedAt: t,
          ),
        );
    await db
        .into(db.recipes)
        .insert(
          RecipesCompanion.insert(
            id: 'r',
            methodId: 'method:v60',
            name: 'R',
            doseGrams: 15,
            grinderId: const Value('g'),
            createdAt: t,
            updatedAt: t,
          ),
        );
    // Cascade from the method and restrict from the grinder work after upgrade.
    await expectLater(
      db.customStatement("DELETE FROM grinders WHERE id = 'g'"),
      throwsA(anything),
    );
    await db.customStatement(
      "DELETE FROM brew_methods WHERE id = 'method:v60'",
    );
    expect(await db.select(db.recipes).get(), isEmpty);
  });

  test(
    'a v3 brew survives the v13 upgrade with method:v60 and no marks',
    () async {
      const t = '2026-03-01T12:00:00.000Z';
      await verifier.testWithDataIntegrity(
        oldVersion: 3,
        newVersion: AppDatabase.latestSchemaVersion,
        createOld: v3.DatabaseAtV3.new,
        createNew: v23.DatabaseAtV23.new,
        openTestedDatabase: AppDatabase.new,
        createItems: (batch, oldDb) {
          batch.insert(
            oldDb.coffees,
            const v3.CoffeesData(
              id: 'c1',
              createdAt: t,
              updatedAt: t,
              name: 'Kenya',
              roaster: 'R',
            ),
          );
          batch.insert(
            oldDb.lots,
            const v3.LotsData(
              id: 'l1',
              createdAt: t,
              updatedAt: t,
              coffeeId: 'c1',
              weightGrams: 250,
              archived: 0,
            ),
          );
          batch.insert(
            oldDb.brews,
            const v3.BrewsData(
              id: 'b1',
              createdAt: t,
              updatedAt: t,
              lotId: 'l1',
              doseGrams: 18.5,
              brewedAt: t,
            ),
          );
        },
        validateItems: (newDb) async {
          final b = await newDb.select(newDb.brews).getSingle();
          final part = await newDb.select(newDb.brewLots).getSingle();
          expect(
            (b.id, part.lotId, b.doseGrams, b.brewedAt),
            ('b1', 'l1', 18.5, t),
          );
          expect(b.methodId, 'method:v60');
          expect(b.pours, '[]');
          expect(b.recipeId, isNull);
          expect(b.notes, isNull);
          expect(b.totalTimeMs, isNull);
        },
      );
    },
  );

  test('v3 to v13 keeps several brews, grinders and recipes intact', () async {
    const t = '2026-03-01T12:00:00.000Z';
    await verifier.testWithDataIntegrity(
      oldVersion: 3,
      newVersion: AppDatabase.latestSchemaVersion,
      createOld: v3.DatabaseAtV3.new,
      createNew: v23.DatabaseAtV23.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(
          oldDb.coffees,
          const v3.CoffeesData(
            id: 'c1',
            createdAt: t,
            updatedAt: t,
            name: 'Kenya',
            roaster: 'R',
          ),
        );
        batch.insert(
          oldDb.lots,
          const v3.LotsData(
            id: 'l1',
            createdAt: t,
            updatedAt: t,
            coffeeId: 'c1',
            weightGrams: 250,
            archived: 0,
          ),
        );
        batch.insert(
          oldDb.grinders,
          const v3.GrindersData(
            id: 'g1',
            createdAt: t,
            updatedAt: t,
            name: 'Niche',
            archived: 0,
          ),
        );
        batch.insert(
          oldDb.recipes,
          const v3.RecipesData(
            id: 'r1',
            createdAt: t,
            updatedAt: t,
            methodId: 'method:v60',
            name: 'Daily',
            doseGrams: 15,
            grinderId: 'g1',
          ),
        );
        for (final (id, lot, dose) in [
          ('b1', 'l1', 15.0),
          ('b2', 'l1', 18.5),
          ('b3', null, 20.0),
        ]) {
          batch.insert(
            oldDb.brews,
            v3.BrewsData(
              id: id,
              createdAt: t,
              updatedAt: t,
              lotId: lot,
              doseGrams: dose,
              brewedAt: t,
            ),
          );
        }
      },
      validateItems: (newDb) async {
        final brews = await newDb.select(newDb.brews).get();
        expect(brews.map((b) => b.id), unorderedEquals(['b1', 'b2', 'b3']));
        expect(brews.map((b) => b.methodId).toSet(), {'method:v60'});
        expect(brews.map((b) => b.pours).toSet(), {'[]'});
        final lotOf = {
          for (final p in await newDb.select(newDb.brewLots).get())
            p.brewId: p.lotId,
        };
        expect(
          {for (final b in brews) b.id: (lotOf[b.id], b.doseGrams)},
          {'b1': ('l1', 15.0), 'b2': ('l1', 18.5), 'b3': (null, 20.0)},
        );
        final recipe = await newDb.select(newDb.recipes).getSingle();
        expect((recipe.name, recipe.grinderId), ('Daily', 'g1'));
        final grinder = await newDb.select(newDb.grinders).getSingle();
        expect(grinder.name, 'Niche');
        await newDb.customStatement('PRAGMA foreign_keys = ON');
        final fk = await newDb.customSelect('PRAGMA foreign_key_check').get();
        expect(fk, isEmpty);
      },
    );
  });

  test(
    'a migrated v3 brew can be edited with marks through the repository',
    () async {
      final schema = await verifier.schemaAt(3);
      final raw = schema.rawDatabase;
      const t = '2026-03-01T12:00:00.000Z';
      raw.execute(
        'INSERT INTO brews (id, created_at, updated_at, lot_id, dose_grams, '
        'brewed_at) VALUES (?, ?, ?, NULL, 15.0, ?)',
        ['b1', t, t, t],
      );
      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);
      final lots = LotsRepository(db);
      final repo = BrewsRepository(
        db,
        DepletionService(lots, db, autoArchive: () => true),
      );
      final entry = (await repo.watch('b1').first)!;
      expect(entry.method.id, 'method:v60');
      expect(entry.brew.pours, isEmpty);
      await repo.update(
        'b1',
        BrewDraft(
          methodId: 'method:v60',
          values: entry.brew.values,
          timing: const BrewTiming(
            totalMs: 120000,
            bloomEndMs: 30000,
            pours: [PourInterval(60000, 90000)],
          ),
        ),
      );
      final b = (await repo.watch('b1').first)!.brew;
      expect(b.pours, const [PourInterval(60000, 90000)]);
      expect(b.timing.totalMs, 120000);
    },
  );

  test('a v4 brew survives the v13 upgrade unrated and can be rated', () async {
    final schema = await verifier.schemaAt(4);
    const t = '2026-03-01T12:00:00.000Z';
    schema.rawDatabase.execute(
      'INSERT INTO brews (id, created_at, updated_at, method_id, dose_grams, '
      "brewed_at) VALUES ('b1', ?, ?, 'method:v60', 15.0, ?)",
      [t, t, t],
    );
    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);
    expect(await db.select(db.ratings).get(), isEmpty);
    expect(await db.select(db.ratingFlavorTags).get(), isEmpty);
    final brew = await db.select(db.brews).getSingle();
    expect((brew.id, brew.doseGrams), ('b1', 15.0));
    // The 68 flavor built-ins of the wheel are seeded on the upgraded database.
    final flavors = await (db.select(
      db.catalogItems,
    )..where((c) => c.kind.equalsValue(CatalogKind.flavor))).get();
    expect(flavors, hasLength(CatalogKind.flavor.builtInKeys.length));

    final repo = RatingsRepository(db);
    await repo.save(
      'b1',
      const RatingDraft(
        overall: 8,
        scores: {RatingAttribute.aroma: 7},
        flavorIds: ['flavor:berry'],
      ),
    );
    final entry = (await repo.watch('b1').first)!;
    expect((entry.rating.overall, entry.rating.aroma), (8, 7));
    expect(entry.flavors.single.id, 'flavor:berry');
  });

  test('v5 coffees keep their values and get no photo', () async {
    final schema = await verifier.schemaAt(5);
    const t = '2026-03-01T12:00:00.000Z';
    schema.rawDatabase.execute(
      'INSERT INTO coffees (id, created_at, updated_at, name, roaster, notes) '
      "VALUES ('c1', ?, ?, 'Kenya AA', 'R', 'fruity')",
      [t, t],
    );
    final db = AppDatabase(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, AppDatabase.latestSchemaVersion);
    final coffee = await db.select(db.coffees).getSingle();
    expect(
      (coffee.id, coffee.name, coffee.roaster, coffee.notes, coffee.photoPath),
      ('c1', 'Kenya AA', 'R', 'fruity', null),
    );
    await (db.update(db.coffees)..where((c) => c.id.equals('c1'))).write(
      const CoffeesCompanion(photoPath: Value('photos/a.jpg')),
    );
    expect((await db.select(db.coffees).getSingle()).photoPath, 'photos/a.jpg');
  });
}
