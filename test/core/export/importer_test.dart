import 'dart:convert';

import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/import_exception.dart';
import 'package:coffee_diary/core/export/import_reader.dart';
import 'package:coffee_diary/core/export/importer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_repository.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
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
            'coffeeOrigins': [
              for (final id in [coffeeId, loser])
                {
                  'id': '$id:origin',
                  'coffeeId': id,
                  'position': 0,
                  'percent': null,
                  'region': null,
                  'altitudeMinM': null,
                  'altitudeMaxM': null,
                },
            ],
            'coffeeOriginItems': [
              {'originId': '$coffeeId:origin', 'itemId': 'origin:KE'},
              {'originId': '$loser:origin', 'itemId': 'origin:KE'},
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

  group('merge of a brew\'s bags (ADR-0059)', () {
    test('the bags follow the brew: a newer file brew replaces them, an older '
        'one leaves them', () async {
      final f = Fixtures(db);
      final coffee = await f.coffee();
      final a = await f.lot(coffee);
      final b = await f.lot(coffee);
      final brew = await f.brew(a, 15); // updated at fixtureTime
      final file = fileOf(db, await exportText(db));
      rowsOf(file, 'brewLots')
        ..clear()
        ..addAll([
          {'brewId': brew, 'lotId': a, 'grams': 10.0, 'position': 0},
          {'brewId': brew, 'lotId': b, 'grams': 5.0, 'position': 1},
        ]);
      for (final (stamp, wins) in [
        ('2026-03-01T12:00:01.000Z', true),
        ('2026-03-01T12:00:00.000Z', false),
        ('2026-03-01T11:59:59.000Z', false),
      ]) {
        await db.delete(db.brewLots).go();
        await db
            .into(db.brewLots)
            .insert(
              BrewLotsCompanion.insert(
                brewId: brew,
                lotId: a,
                grams: 15,
                position: 0,
              ),
            );
        rowsOf(file, 'brews').single['updatedAt'] = stamp;
        await importer.apply(await plan(file), ImportMode.merge);
        final parts = await (db.select(
          db.brewLots,
        )..orderBy([(t) => OrderingTerm.asc(t.position)])).get();
        expect(
          parts.map((p) => (p.lotId, p.grams)),
          wins ? [(a, 10.0), (b, 5.0)] : [(a, 15.0)],
          reason: stamp,
        );
      }
    });
  });

  group('merge of lot withdrawals (ADR-0054)', () {
    late String lotId;
    late LotWithdrawal device;
    setUp(() async {
      final f = Fixtures(db);
      lotId = await f.lot(await f.coffee());
      device = await LotsRepository(
        db,
        now: () => DateTime.utc(2026, 3, 1, 12),
      ).removeGrams(lotId, 10, reason: 'Device');
    });

    Json row(String id, double grams, String updatedAt, {String? lot}) => {
      'id': id,
      'createdAt': '2026-01-01T00:00:00.000Z',
      'updatedAt': updatedAt,
      'lotId': lot ?? lotId,
      'grams': grams,
      'removedAt': '2026-01-01T00:00:00.000Z',
      'reason': ' File ',
    };

    Future<List<LotWithdrawal>> merge(List<Json> rows) async {
      final lots = await db.select(db.lots).get();
      await importer.apply(
        await plan({
          'format': 'coffee-diary',
          'schemaVersion': 19,
          'coffees': [
            for (final c in await db.select(db.coffees).get())
              {
                'id': c.id,
                'name': c.name,
                'createdAt': '2026-01-01T00:00:00.000Z',
                'updatedAt': '2026-01-01T00:00:00.000Z',
              },
          ],
          'lots': [
            for (final l in lots)
              {
                'id': l.id,
                'coffeeId': l.coffeeId,
                'weightGrams': l.weightGrams,
                'archived': false,
                'createdAt': '2026-01-01T00:00:00.000Z',
                'updatedAt': '2026-01-01T00:00:00.000Z',
              },
          ],
          'lotWithdrawals': rows,
        }),
        ImportMode.merge,
      );
      return (db.select(
        db.lotWithdrawals,
      )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
    }

    test('a new removal is added, reason stored trimmed', () async {
      final rows = await merge([row('new', 5, '2026-01-01T00:00:00.000Z')]);
      expect(rows.map((r) => r.id).toSet(), {device.id, 'new'});
      expect(rows.firstWhere((r) => r.id == 'new').reason, 'File');
    });

    test('newer updatedAt wins, older and a tie keep the device', () async {
      for (final (stamp, wins) in [
        ('2026-03-01T12:00:01.000Z', true),
        ('2026-03-01T11:59:59.000Z', false),
        ('2026-03-01T12:00:00.000Z', false),
      ]) {
        await db.delete(db.lotWithdrawals).go();
        await db.into(db.lotWithdrawals).insert(device);
        final rows = await merge([row(device.id, 99, stamp)]);
        expect(rows.single.grams, wins ? 99 : 10, reason: stamp);
      }
    });
  });

  group('all or nothing', () {
    Future<ImportPlan> brokenPlan() async {
      final good = await planOf(db, await exportText(createTestDb()));
      final ghostBrew = Brew(
        id: 'ghost-brew',
        methodId: 'method:v60',
        doseGrams: 15,
        pours: const [],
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
          'brewLots': [
            const BrewLot(
              brewId: 'ghost-brew',
              lotId: 'no-such-lot',
              grams: 15,
              position: 0,
            ),
          ],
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
              favorite: false,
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
}

/// A row whose insert throws, to fail an import in the middle.
class _Boom extends Coffee {
  _Boom()
    : super(
        id: 'boom',
        favorite: false,
        name: 'Boom',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );

  @override
  Map<String, Expression<Object>> toColumns(bool nullToAbsent) =>
      throw Exception('boom');
}
