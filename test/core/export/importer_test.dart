import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/preset_waters.dart';
import 'package:coffee_diary/core/equipment/waters_repository.dart';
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
      }, settings: const AppSettings(handedness: Handedness.centerRight));
      await importer.apply(await plan(file), ImportMode.replace);

      final coffees = await db.select(db.coffees).get();
      expect(coffees.map((c) => c.name), ['Only']);
      expect(await db.select(db.lots).get(), hasLength(1));
      expect(await db.select(db.brews).get(), isEmpty);
      expect(await db.select(db.ratings).get(), isEmpty);
      expect(await db.select(db.grinders).get(), isEmpty);
      expect(
        (await TestTransfer(db).stored()),
        const AppSettings(handedness: Handedness.centerRight),
      );
      expect(cancelled, 1);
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
        settings: const AppSettings(handedness: Handedness.centerRight),
        rows: {
          ...good.rows,
          'brews': [ghostBrew],
        },
      );
    }

    for (final mode in [ImportMode.replace]) {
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

  group('merge and preset waters (ADR-0040)', () {
    late AppDatabase device;
    late Importer merger;
    setUp(() {
      device = createTestDb(presetWaters: true);
      merger = Importer(device, cancelReminders: () async {});
    });

    Future<List<Water>> waters() => device.select(device.waters).get();
    String preset(PresetWater p) => presetWaterId(p);

    /// Phone A: the user had their own "Panna" (the preset was skipped)
    /// and deleted Rocchetta.
    Future<String> phoneA() async {
      final a = createTestDb(presetWaters: true);
      await WatersRepository(a).delete(preset(PresetWater.panna));
      await WatersRepository(a).delete(preset(PresetWater.rocchetta));
      await WatersRepository(a).create(const WaterDraft(name: 'panna '));
      return exportText(a);
    }

    test('drops untouched presets the file deleted or shadows', () async {
      // Content decides, not the stamp: a newer untouched row still goes.
      await (device.update(device.waters)
            ..where((w) => w.id.equals(preset(PresetWater.rocchetta))))
          .write(WatersCompanion(updatedAt: Value(DateTime.utc(2027))));
      await merger.apply(
        await planOf(device, await phoneA()),
        ImportMode.merge,
      );

      final rows = await waters();
      final names = rows.map((w) => waterNameKey(w.name)).toList();
      expect(names.where((n) => n == 'panna'), hasLength(1));
      expect(names, isNot(contains('rocchetta')));
      expect(rows, hasLength(11));
      expect(rows.map((w) => w.id), isNot(contains(preset(PresetWater.panna))));
    });

    test('keeps a preset that is used or edited', () async {
      await Fixtures(device).brew(null, 15, waterId: preset(PresetWater.panna));
      await WatersRepository(device).update(
        preset(PresetWater.rocchetta),
        WaterDraft(
          name: 'Rocchetta',
          notes: 'My bottle',
          values: PresetWater.rocchetta.analysis,
        ),
      );
      await merger.apply(
        await planOf(device, await phoneA()),
        ImportMode.merge,
      );

      final ids = (await waters()).map((w) => w.id);
      expect(ids, contains(preset(PresetWater.panna)));
      expect(ids, contains(preset(PresetWater.rocchetta)));
      expect(ids, hasLength(13));
    });

    test('a v10 file leaves the device presets alone', () async {
      await merger.apply(
        await planOf(
          device,
          File('test/fixtures/export/v10.json').readAsStringSync(),
        ),
        ImportMode.merge,
      );
      final ids = (await waters()).map((w) => w.id).toSet();
      expect(ids, hasLength(14));
      expect(ids, containsAll(PresetWater.values.map(presetWaterId)));
    });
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
