import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/import_exception.dart';
import 'package:coffee_diary/core/export/import_reader.dart';
import 'package:coffee_diary/core/export/importer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_repository.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/everything.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';
import '../../helpers/transfer.dart';

typedef Json = Map<String, dynamic>;

Json fileOf(AppDatabase db, String text) => jsonDecode(text) as Json;

List<Json> rowsOf(Json json, String key) => (json[key] as List).cast<Json>();

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late AppDatabase db;
  late int cancelled;
  late Importer importer;
  setUp(() {
    db = createTestDb();
    cancelled = 0;
    importer = Importer(db, cancelReminders: () async => cancelled++);
  });

  Future<ImportPlan> plan(Json json) => planOf(db, jsonEncode(json));

  /// A file made from a database that has [fill] applied, as JSON.
  Future<Json> fileFrom(
    Future<void> Function(Fixtures f) fill, {
    AppSettings settings = const AppSettings(),
  }) async {
    final other = createTestDb();
    await fill(Fixtures(other));
    return fileOf(other, await exportText(other, settings: settings));
  }

  group('replace', () {
    test('wipes the data, loads the file, replaces the settings', () async {
      await Fixtures(db).everything();
      await SettingsRepository(db).save(nonDefaultSettings);
      final file = await fileFrom((f) async {
        final c = await f.coffee(name: 'Only');
        await f.lot(c);
      }, settings: const AppSettings(handedness: Handedness.center));
      await importer.apply(await plan(file), ImportMode.replace);

      final coffees = await db.select(db.coffees).get();
      expect(coffees.map((c) => c.name), ['Only']);
      expect(await db.select(db.lots).get(), hasLength(1));
      expect(await db.select(db.brews).get(), isEmpty);
      expect(await db.select(db.ratings).get(), isEmpty);
      expect(await db.select(db.grinders).get(), isEmpty);
      expect(
        (await TestTransfer(db).stored()),
        const AppSettings(handedness: Handedness.center),
      );
      expect(cancelled, 1);
    });

    test('an older file without some built-ins gets them re-seeded', () async {
      final file = {
        'format': 'coffee-diary',
        'schemaVersion': 5,
        'catalogItems': [
          {
            'id': 'origin:ET',
            'kind': 'origin',
            'builtInKey': 'ET',
            'label': null,
            'createdAt': '2026-01-01T00:00:00.000Z',
            'updatedAt': '2026-01-01T00:00:00.000Z',
          },
        ],
      };
      await importer.apply(await plan(file), ImportMode.replace);
      final kinds = {
        for (final i in await db.select(db.catalogItems).get()) i.kind,
      };
      expect(kinds, CatalogKind.values.toSet());
      final methods = await db.select(db.brewMethods).get();
      expect(methods.map((m) => m.id), contains('method:v60'));
      expect(methods.length, greaterThanOrEqualTo(9));
    });

    test('reminders are cancelled before anything changes', () async {
      var coffeesWhenCancelled = -1;
      importer = Importer(
        db,
        cancelReminders: () async {
          coffeesWhenCancelled = (await db.select(db.coffees).get()).length;
        },
      );
      await Fixtures(db).coffee();
      await importer.apply(
        await plan({'format': 'coffee-diary', 'schemaVersion': 5}),
        ImportMode.replace,
      );
      expect(coffeesWhenCancelled, 1);
      expect(await db.select(db.coffees).get(), isEmpty);
    });

    test('no reminder cancel for a merge', () async {
      await importer.apply(
        await plan({'format': 'coffee-diary', 'schemaVersion': 5}),
        ImportMode.merge,
      );
      expect(cancelled, 0);
    });
  });

  group('merge', () {
    late String coffeeId;
    setUp(() async {
      final f = Fixtures(db);
      coffeeId = await f.coffee(name: 'Device', createdAt: DateTime.utc(2026));
    });

    Json coffeeRow(String id, String name, String updatedAt) => {
      'id': id,
      'roaster': null,
      'name': name,
      'region': null,
      'farm': null,
      'notes': null,
      'createdAt': '2026-01-01T00:00:00.000Z',
      'updatedAt': updatedAt,
    };

    Json file({List<Json> coffees = const [], Json? extra}) => {
      'format': 'coffee-diary',
      'schemaVersion': 5,
      'coffees': coffees,
      ...?extra,
    };

    Future<Coffee> coffeeById(String id) =>
        (db.select(db.coffees)..where((c) => c.id.equals(id))).getSingle();

    test('inserts a new row', () async {
      await importer.apply(
        await plan(
          file(coffees: [coffeeRow('new', 'New', '2026-01-01T00:00:00Z')]),
        ),
        ImportMode.merge,
      );
      expect((await coffeeById('new')).name, 'New');
      expect((await coffeeById(coffeeId)).name, 'Device');
    });

    test(
      'the newer edit wins, the older loses, a tie keeps the device',
      () async {
        // The device row was updated at 2026-03-01T12:00:00Z by the fixture.
        for (final (stamp, wins) in [
          ('2026-03-01T12:00:01.000Z', true),
          ('2026-03-01T11:59:59.000Z', false),
          ('2026-03-01T12:00:00.001Z', true),
          ('2026-03-01T12:00:00.000Z', false),
          ('2026-03-01T11:59:59.999Z', false),
        ]) {
          await (db.update(
            db.coffees,
          )..where((c) => c.id.equals(coffeeId))).write(
            CoffeesCompanion(
              name: const Value('Device'),
              updatedAt: Value(DateTime.utc(2026, 3, 1, 12)),
            ),
          );
          await importer.apply(
            await plan(file(coffees: [coffeeRow(coffeeId, 'File', stamp)])),
            ImportMode.merge,
          );
          expect(
            (await coffeeById(coffeeId)).name,
            wins ? 'File' : 'Device',
            reason: stamp,
          );
        }
      },
    );

    test('a bare data.json keeps the device photo of a winning row', () async {
      await (db.update(db.coffees)..where((c) => c.id.equals(coffeeId))).write(
        const CoffeesCompanion(photoPath: Value('photos/device.jpg')),
      );
      await importer.apply(
        await plan(
          file(
            coffees: [
              coffeeRow(coffeeId, 'File', '2030-01-01T00:00:00.000Z'),
              coffeeRow('fresh', 'Fresh', '2030-01-01T00:00:00.000Z'),
            ],
          ),
        ),
        ImportMode.merge,
      );
      final merged = await coffeeById(coffeeId);
      expect(merged.name, 'File');
      expect(merged.photoPath, 'photos/device.jpg');
      expect((await coffeeById('fresh')).photoPath, equals(null));
    });

    test('replace with a bare data.json drops the photo paths', () async {
      await (db.update(db.coffees)..where((c) => c.id.equals(coffeeId))).write(
        const CoffeesCompanion(photoPath: Value('photos/device.jpg')),
      );
      await importer.apply(
        await plan(
          file(
            coffees: [coffeeRow(coffeeId, 'File', '2030-01-01T00:00:00.000Z')],
          ),
        ),
        ImportMode.replace,
      );
      expect((await coffeeById(coffeeId)).photoPath, equals(null));
    });

    test('sub-second order: device .100 vs file .900, file wins', () async {
      await (db.update(db.coffees)..where((c) => c.id.equals(coffeeId))).write(
        CoffeesCompanion(
          updatedAt: Value(DateTime.utc(2026, 3, 1, 12, 0, 0, 100)),
        ),
      );
      await importer.apply(
        await plan(
          file(
            coffees: [coffeeRow(coffeeId, 'File', '2026-03-01T12:00:00.900Z')],
          ),
        ),
        ImportMode.merge,
      );
      expect((await coffeeById(coffeeId)).name, 'File');
    });

    test('a device time with microseconds is a tie with its export', () async {
      await (db.update(db.coffees)..where((c) => c.id.equals(coffeeId))).write(
        CoffeesCompanion(
          updatedAt: Value(DateTime.utc(2026, 3, 1, 12, 0, 0, 123, 456)),
        ),
      );
      await importer.apply(
        await plan(
          file(
            coffees: [coffeeRow(coffeeId, 'File', '2026-03-01T12:00:00.123Z')],
          ),
        ),
        ImportMode.merge,
      );
      expect((await coffeeById(coffeeId)).name, 'Device');
    });

    test(
      'a winning coffee replaces its links, a losing one keeps them',
      () async {
        final f = Fixtures(db);
        final loser = await f.coffee(name: 'Loser');
        await f.linkBuiltIn(coffeeId, CatalogKind.origin, 'ET');
        await f.linkBuiltIn(loser, CatalogKind.origin, 'ET');
        await f.linkBuiltIn(loser, CatalogKind.process, 'washed');
        final json = file(
          coffees: [
            coffeeRow(coffeeId, 'Winner', '2026-06-01T00:00:00Z'),
            coffeeRow(loser, 'Loser edited', '2026-01-01T00:00:00Z'),
          ],
          extra: {
            'catalogItems': [
              for (final (kind, key) in [('origin', 'KE'), ('origin', 'ET')])
                {
                  'id': '$kind:$key',
                  'kind': kind,
                  'builtInKey': key,
                  'label': null,
                  'createdAt': '2026-01-01T00:00:00.000Z',
                  'updatedAt': '2026-01-01T00:00:00.000Z',
                },
            ],
            'coffeeCatalogItems': [
              {'coffeeId': coffeeId, 'itemId': 'origin:KE'},
              {'coffeeId': loser, 'itemId': 'origin:KE'},
            ],
          },
        );
        await importer.apply(await plan(json), ImportMode.merge);
        expect(await f.linksOf(coffeeId), {'origin:KE'});
        expect(await f.linksOf(loser), {'origin:ET', 'process:washed'});
        expect((await coffeeById(loser)).name, 'Loser');
      },
    );

    test('a rating merges by brew id, independently of its brew', () async {
      final f = Fixtures(db);
      final lot = await f.lot(coffeeId);
      final brew = await f.brew(lot, 15, createdAt: DateTime.utc(2026, 5));
      await f.rating(brew, 5, createdAt: DateTime.utc(2026, 1));
      final other = createTestDb();
      final of = Fixtures(other);
      final oc = await of.coffee(createdAt: DateTime.utc(2026));
      final ol = await of.lot(oc);
      final ob = await of.brew(ol, 15, createdAt: DateTime.utc(2026, 2));
      await of.rating(
        ob,
        9,
        createdAt: DateTime.utc(2026, 8),
        flavors: ['berry'],
      );
      // Make the file's brew carry the device ids and be older than the
      // device brew, while its rating is newer.
      var text = await exportText(other);
      text = text
          .replaceAll(oc, coffeeId)
          .replaceAll(ol, lot)
          .replaceAll(ob, brew);
      await importer.apply(await planOf(db, text), ImportMode.merge);
      final rating = await (db.select(db.ratings)).getSingle();
      expect(rating.overall, 9);
      expect(await db.select(db.ratingFlavorTags).get(), hasLength(1));
      expect(
        (await (db.select(db.brews)).getSingle()).createdAt,
        DateTime.utc(2026, 5),
      );
    });

    test('the device settings are kept', () async {
      await SettingsRepository(db).save(nonDefaultSettings);
      final json = file(extra: {'settings': const AppSettings().toJson()});
      await importer.apply(await plan(json), ImportMode.merge);
      expect(await TestTransfer(db).stored(), nonDefaultSettings);
    });

    test('merging the same file twice changes nothing', () async {
      await Fixtures(db).everything();
      final source = createTestDb();
      await Fixtures(source).everything();
      final text = await exportText(source);
      await importer.apply(await planOf(db, text), ImportMode.merge);
      final once = await exportText(db);
      await importer.apply(await planOf(db, text), ImportMode.merge);
      expect(await exportText(db), once);
    });

    test(
      'merging an older copy of the data keeps the device rows exactly',
      () async {
        await Fixtures(db).everything();
        final text = await exportText(db);
        await (db.update(
          db.coffees,
        )..where((c) => c.id.equals('coffee-full'))).write(
          CoffeesCompanion(
            name: const Value('Edited on the phone'),
            updatedAt: Value(DateTime.utc(2027)),
          ),
        );
        final before = await exportText(db);
        await importer.apply(await planOf(db, text), ImportMode.merge);
        expect(await exportText(db), before);
      },
    );

    test('a merge never deletes a device row or its children', () async {
      final f = Fixtures(db);
      await f.everything();
      final before = await exportText(db);
      // A file with only a newer copy of one parent: no children listed.
      final json = file(
        coffees: [coffeeRow('coffee-full', 'Newer', '2030-01-01T00:00:00Z')],
      );
      await importer.apply(await plan(json), ImportMode.merge);
      expect((await coffeeById('coffee-full')).name, 'Newer');
      // Lots cascade from coffees: an upsert must not have removed them.
      expect(await db.select(db.lots).get(), hasLength(2));
      expect(await db.select(db.brews).get(), hasLength(3));
      expect(await db.select(db.ratings).get(), hasLength(2));
      // The links of the winning coffee follow the file: now none.
      expect(await f.linksOf('coffee-full'), isEmpty);
      expect(before, isNot(await exportText(db)));
    });
  });

  group('all or nothing', () {
    Future<ImportPlan> brokenPlan() async {
      final good = await planOf(db, await exportText(createTestDb()));
      final ghostBrew = Brew(
        id: 'ghost-brew',
        lotId: 'no-such-lot',
        methodId: 'method:v60',
        doseGrams: 15,
        pourMarksMs: const [],
        brewedAt: DateTime.utc(2026),
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      return ImportPlan(
        sourceSchemaVersion: 5,
        exportedAt: null,
        appVersion: null,
        settings: const AppSettings(handedness: Handedness.center),
        rows: {
          ...good.rows,
          'brews': [ghostBrew],
        },
      );
    }

    for (final mode in ImportMode.values) {
      test('a foreign key broken at commit rolls back ($mode)', () async {
        await Fixtures(db).everything();
        await SettingsRepository(db).save(nonDefaultSettings);
        final before = await exportText(db, settings: nonDefaultSettings);
        await expectLater(
          importer.apply(await brokenPlan(), mode),
          throwsA(
            isA<ImportException>().having(
              (e) => e.problem,
              'problem',
              ImportProblem.failed,
            ),
          ),
        );
        expect(await exportText(db, settings: nonDefaultSettings), before);
        expect(await TestTransfer(db).stored(), nonDefaultSettings);
      });
    }

    test('an exception in the middle of the inserts rolls back', () async {
      await Fixtures(db).everything();
      await SettingsRepository(db).save(nonDefaultSettings);
      final before = await exportText(db, settings: nonDefaultSettings);
      final good = await planOf(db, await exportText(createTestDb()));
      final boom = _Boom();
      final bad = ImportPlan(
        sourceSchemaVersion: 5,
        exportedAt: null,
        appVersion: null,
        settings: const AppSettings(),
        rows: {
          ...good.rows,
          'coffees': [
            ...good.rows['coffees']!,
            Coffee(
              id: 'fine',
              name: 'Fine',
              createdAt: DateTime.utc(2026),
              updatedAt: DateTime.utc(2026),
            ),
            boom,
          ],
        },
      );
      await expectLater(
        importer.apply(bad, ImportMode.replace),
        throwsA(isA<ImportException>()),
      );
      expect(await exportText(db, settings: nonDefaultSettings), before);
      expect(await TestTransfer(db).stored(), nonDefaultSettings);
    });
  });

  test('the source never uses insert-or-replace in lib/core/export', () {
    // A guard for the ADR-0020 rule: replace would cascade-delete children.
    // (Read as text: the rule is about the code, not about runtime.)
    final forbidden = RegExp(r'insertOrReplace|InsertMode\.replace');
    final dir = Directory('lib/core/export');
    for (final f in dir.listSync().whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      expect(forbidden.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
    }
  });
}

/// A row whose insert throws, to fail an import in the middle.
class _Boom extends Coffee {
  _Boom()
    : super(
        id: 'boom',
        name: 'Boom',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );

  @override
  Map<String, Expression<Object>> toColumns(bool nullToAbsent) =>
      throw Exception('boom');
}
