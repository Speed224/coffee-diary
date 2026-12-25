import 'dart:convert';

import 'package:coffee_diary/core/brew/dial_in.dart';
import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/recipes_repository.dart';
import 'package:coffee_diary/core/equipment/water_values.dart';
import 'package:coffee_diary/core/equipment/waters_repository.dart';
import 'package:coffee_diary/core/sync/sync_ids.dart';
import 'package:coffee_diary/core/sync/sync_plan.dart';
import 'package:coffee_diary/core/sync/sync_repository.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_https_fetcher.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';
import '../../helpers/transfer.dart';

const _base = defaultSourceUrl;

/// The repository's data/ with waters.json replaced by [records].
FakeHttpsFetcher _withWaters(List<Map<String, Object?>> records) =>
    FakeHttpsFetcher.dataDir()
      ..files['${_base}waters.json'] = utf8.encode(
        jsonEncode({
          'format': 'coffee-diary-dataset',
          'target': 'waters',
          'schemaVersion': 1,
          'records': records,
        }),
      );

String _id(String recordId) => syncLocalId(defaultSourceId, 'waters', recordId);

void main() {
  final t0 = DateTime.utc(2026, 12, 2, 10);

  test('waters: adds the 12, tags them, a second run is a no-op', () async {
    final db = createTestDb();
    final report = await syncInto(db, now: () => t0);
    expect(report.sources.single.counts, {SyncOutcome.added: 12});
    expect(report.changed, isTrue);
    final waters = await db.select(db.waters).get();
    expect(waters, hasLength(12));
    expect(
      waters.map((w) => (w.id, w.sortOrder)),
      contains((_id('levissima'), 0)),
    );
    final tags = await SyncRepository(db).watchTags('waters').first;
    expect(tags[_id('panna')], const SourceTag(sourceName: 'Coffee Diary'));
    final source = await db.select(db.syncSources).getSingle();
    expect(source.lastSyncedAt, t0);

    final before = await exportText(db);
    final again = await syncInto(db, now: () => t0);
    expect(again.changed, isFalse);
    expect(again.worthShowing, isFalse);
    expect(await exportText(db), before);
  });

  test('upstream change: edited, used and deleted rows are never '
      'overwritten or re-added; untouched ones are updated', () async {
    final db = createTestDb();
    await syncInto(db);
    final repo = WatersRepository(db);
    // Edited: a note. Used: a brew. Deleted: gone. Untouched: Lauretana.
    final panna = await (db.select(
      db.waters,
    )..where((w) => w.id.equals(_id('panna')))).getSingle();
    await repo.update(
      panna.id,
      WaterDraft(name: panna.name, notes: 'Mine', values: {...panna.values}),
    );
    await Fixtures(db).brew(null, 15, waterId: _id('fiuggi'));
    await repo.delete(_id('boario'));

    final changed = [
      for (final id in ['panna', 'fiuggi', 'boario', 'lauretana'])
        {'id': id, 'name': '$id 2027', 'tdsMgL': 99},
      {
        'id': 'levissima',
        'name': 'Levissima',
        'kind': 'bottled',
        'tdsMgL': 88,
        'bicarbonateMgL': 58,
        'calciumMgL': 23.1,
        'magnesiumMgL': 1.8,
        'sodiumMgL': 2.1,
        'conductivityUsCm': 135,
      },
    ];
    final report = await syncInto(db, fetcher: _withWaters(changed));
    expect(report.sources.single.counts, {
      SyncOutcome.keptEdited: 1,
      SyncOutcome.keptUsed: 1,
      SyncOutcome.updated: 1,
      // The other 7 left the dataset: kept, marked.
      SyncOutcome.goneUpstream: 7,
    });
    Future<Water?> row(String id) => (db.select(
      db.waters,
    )..where((w) => w.id.equals(_id(id)))).getSingleOrNull();
    expect((await row('panna'))!.notes, 'Mine');
    expect((await row('fiuggi'))!.name, 'Fiuggi'); // history unchanged
    expect(await row('boario'), isNull);
    expect((await row('lauretana'))!.name, 'lauretana 2027');
    final tags = await SyncRepository(db).watchTags('waters').first;
    expect(tags.keys, isNot(contains(_id('fiuggi')))); // now "Yours"
    expect(tags[_id('rocchetta')]!.goneUpstream, isTrue);
    expect(tags[_id('levissima')]!.goneUpstream, isFalse);

    // A third run: released rows stay as they are, the deleted one stays out.
    await syncInto(db, fetcher: _withWaters(changed));
    expect(await row('boario'), isNull);
    expect((await row('fiuggi'))!.name, 'Fiuggi');
  });

  test('used but unchanged upstream: stays linked and keeps its tag', () async {
    final db = createTestDb();
    await syncInto(db);
    await Fixtures(db).brew(null, 15, waterId: _id('panna'));
    final report = await syncInto(db);
    expect(report.changed, isFalse);
    final tags = await SyncRepository(db).watchTags('waters').first;
    expect(tags.keys, contains(_id('panna')));
  });

  test('offline: allOffline, nothing written', () async {
    final db = createTestDb();
    final before = await exportText(db);
    final report = await syncInto(
      db,
      fetcher: FakeHttpsFetcher.dataDir()..offline = true,
    );
    expect(report.allOffline, isTrue);
    expect(await exportText(db), before);
  });

  test('an invalid dataset is skipped while another source applies', () async {
    final db = createTestDb();
    final other = await SyncRepository(db)
        .addSource(name: 'Friends', url: 'https://example.com/d/');
    final fetcher = _withWaters([
      {'id': 'bad', 'name': 'Bad', 'tdsMgL': -1},
    ]);
    fetcher.files.addAll({
      'https://example.com/d/manifest.json': utf8.encode(
        jsonEncode({
          'format': 'coffee-diary-sync',
          'formatVersion': 1,
          'datasets': [
            {
              'id': 'g',
              'target': 'grinders',
              'schemaVersion': 1,
              'version': 1,
              'path': 'g.json',
            },
            {
              'id': 'w',
              'target': 'waters',
              'schemaVersion': 2,
              'version': 1,
              'path': 'w.json',
            },
          ],
        }),
      ),
      'https://example.com/d/g.json': utf8.encode(
        jsonEncode({
          'format': 'coffee-diary-dataset',
          'target': 'grinders',
          'schemaVersion': 1,
          'records': [
            {
              'id': 'c40',
              'name': 'Comandante C40',
              'clickMin': 0,
              'clickMax': 40,
              'clickStep': 1,
            },
          ],
        }),
      ),
    });
    final report = await syncInto(
      db,
      targets: {'waters', 'grinders'},
      fetcher: fetcher,
    );
    final [ours, friends] = report.sources;
    expect(ours.problems.single.datasetId, 'waters');
    expect(ours.problems.single.detail, 'waters#bad');
    expect(friends.problems.single.needsNewerApp, isTrue);
    expect(friends.counts, {SyncOutcome.added: 1});
    expect(await db.select(db.waters).get(), isEmpty);
    // data/ has grinders too: look at the other source's row only.
    final c40 =
        await (db.select(db.grinders)..where(
              (g) => g.id.equals(syncLocalId(other.id, 'grinders', 'c40')),
            ))
            .getSingle();
    expect(c40.name, 'Comandante C40');
    expect(report.worthShowing, isTrue);
  });

  test('methods and recipes: a recipe refers to a method of its source; '
      'a method used only by its own recipes is not "used"', () async {
    final db = createTestDb();
    FakeHttpsFetcher fetcher(String methodName) {
      final f = FakeHttpsFetcher.dataDir();
      Map<String, Object?> dataset(String target, List<Object> records) => {
        'format': 'coffee-diary-dataset',
        'target': target,
        'schemaVersion': 1,
        'records': records,
      };
      f.files
        ..['${_base}manifest.json'] = utf8.encode(
          jsonEncode({
            'format': 'coffee-diary-sync',
            'formatVersion': 1,
            'datasets': [
              {
                'id': 'recipes',
                'target': 'recipes',
                'schemaVersion': 1,
                'version': 1,
                'path': 'r.json',
              },
              {
                'id': 'methods',
                'target': 'methods',
                'schemaVersion': 1,
                'version': 1,
                'path': 'm.json',
              },
            ],
          }),
        )
        ..['${_base}m.json'] = utf8.encode(
          jsonEncode(
            dataset('methods', [
              {
                'id': 'kalita',
                'name': methodName,
                'icon': 'pourOver',
                'fields': ['dose', 'water'],
                'ratioBasis': 'water',
              },
            ]),
          ),
        )
        ..['${_base}r.json'] = utf8.encode(
          jsonEncode(
            dataset('recipes', [
              {
                'id': 'k1',
                'methodId': 'kalita',
                'name': 'Base',
                'doseGrams': 15,
                'waterGrams': 250,
                'pourGrams': <num>[],
              },
              {
                'id': 'v1',
                'methodId': 'method:v60',
                'name': '4:6',
                'doseGrams': 20,
                'waterGrams': 300,
                'waterTempC': 93,
                'bloomPourGrams': 40,
                'pourGrams': [130, 130],
              },
            ]),
          ),
        );
      return f;
    }

    final first = await syncInto(
      db,
      targets: {'methods', 'recipes'},
      fetcher: fetcher('Kalita'),
    );
    expect(first.sources.single.counts, {SyncOutcome.added: 3});
    final kalita = syncLocalId(defaultSourceId, 'methods', 'kalita');
    final recipes = await db.select(db.recipes).get();
    expect(recipes.map((r) => r.methodId).toSet(), {kalita, 'method:v60'});
    // The records carry the legacy plan keys (ADR-0047): they are converted
    // to steps (ADR-0049) and an empty plan is stored as none.
    final v60 = recipes.singleWhere((r) => r.methodId == 'method:v60');
    expect(v60.plan, legacyRecipePlan(40, [130, 130]));
    expect(recipes.singleWhere((r) => r.methodId == kalita).steps, isNull);
    final second = await syncInto(
      db,
      targets: {'methods', 'recipes'},
      fetcher: fetcher('Kalita Wave'),
    );
    expect(second.sources.single.counts, {SyncOutcome.updated: 1});
    final method = await (db.select(
      db.brewMethods,
    )..where((m) => m.id.equals(kalita))).getSingle();
    expect(method.name, 'Kalita Wave');
  });

  test(
    'recipes (schema 3 steps): an edited plan is yours, a brewed recipe '
    'is frozen, an untouched one updates, a deleted one stays deleted',
    () async {
      final db = createTestDb();
      FakeHttpsFetcher fetcher(int grams) {
        Map<String, Object?> record(String id) => {
          'id': id,
          'methodId': 'method:v60',
          'name': id,
          'doseGrams': 15,
          'steps': [
            {'kind': 'pour', 'startMs': 0, 'endMs': 20000, 'grams': grams},
          ],
        };
        return FakeHttpsFetcher.dataDir()
          ..files['${_base}manifest.json'] = utf8.encode(
            jsonEncode({
              'format': 'coffee-diary-sync',
              'formatVersion': 1,
              'datasets': [
                {
                  'id': 'recipes',
                  'target': 'recipes',
                  'schemaVersion': 3,
                  'version': 1,
                  'path': 'r.json',
                },
              ],
            }),
          )
          ..files['${_base}r.json'] = utf8.encode(
            jsonEncode({
              'format': 'coffee-diary-dataset',
              'target': 'recipes',
              'schemaVersion': 3,
              'records': [
                for (final id in ['edited', 'brewed', 'plain', 'deleted'])
                  record(id),
              ],
            }),
          );
      }

      String rid(String id) => syncLocalId(defaultSourceId, 'recipes', id);
      final first = await syncInto(
        db,
        targets: {'recipes'},
        fetcher: fetcher(100),
      );
      expect(first.sources.single.counts, {SyncOutcome.added: 4});
      // Edited: the plan changed by the user. Used: a brew. Deleted: gone.
      await (db.update(
        db.recipes,
      )..where((r) => r.id.equals(rid('edited')))).write(
        const RecipesCompanion(
          steps: Value([
            RecipeStep(
              RecipeStepKind.pour,
              startMs: 0,
              endMs: 30000,
              grams: 250,
            ),
          ]),
        ),
      );
      await Fixtures(db).brew(null, 15, recipeId: rid('brewed'));
      await RecipesRepository(db).delete(rid('deleted'));

      final report = await syncInto(
        db,
        targets: {'recipes'},
        fetcher: fetcher(200),
      );
      expect(report.sources.single.counts, {
        SyncOutcome.keptEdited: 1,
        SyncOutcome.keptUsed: 1,
        SyncOutcome.updated: 1,
      });
      Future<double?> grams(String id) async {
        final row = await (db.select(
          db.recipes,
        )..where((r) => r.id.equals(rid(id)))).getSingleOrNull();
        return row?.plan.steps.first.grams;
      }

      expect(await grams('edited'), 250);
      expect(await grams('brewed'), 100);
      expect(await grams('plain'), 200);
      expect(await grams('deleted'), isNull);
      // Another run changes nothing.
      final again = await syncInto(
        db,
        targets: {'recipes'},
        fetcher: fetcher(200),
      );
      expect(again.changed, isFalse);
      expect(await grams('deleted'), isNull);
    },
  );

  group('grinders, record schema 2 (ADR-0058)', () {
    FakeHttpsFetcher grinders(int schema, List<Map<String, Object?>> records) =>
        FakeHttpsFetcher.dataDir()
          ..files['${_base}manifest.json'] = utf8.encode(
            jsonEncode({
              'format': 'coffee-diary-sync',
              'formatVersion': 1,
              'datasets': [
                {
                  'id': 'grinders',
                  'target': 'grinders',
                  'schemaVersion': schema,
                  'version': 1,
                  'path': 'g.json',
                },
              ],
            }),
          )
          ..files['${_base}g.json'] = utf8.encode(
            jsonEncode({
              'format': 'coffee-diary-dataset',
              'target': 'grinders',
              'schemaVersion': schema,
              'records': records,
            }),
          );

    String gid(String id) => syncLocalId(defaultSourceId, 'grinders', id);
    Future<Grinder> grinder(AppDatabase db, String id) => (db.select(
      db.grinders,
    )..where((g) => g.id.equals(gid(id)))).getSingle();

    test('a schema 1 record (no burrs) and a schema 2 record both sync; '
        'a blade with a size is skipped', () async {
      final db = createTestDb();
      final old = await syncInto(
        db,
        targets: {'grinders'},
        fetcher: grinders(1, [
          {
            'id': 'old',
            'name': 'Old',
            'clickMin': 0,
            'clickMax': 40,
            'clickStep': 1,
          },
        ]),
      );
      expect(old.sources.single.counts, {SyncOutcome.added: 1});
      final o = await grinder(db, 'old');
      expect((o.burrType, o.burrSizeMm), (null, null));

      final report = await syncInto(
        db,
        targets: {'grinders'},
        fetcher: grinders(2, [
          {
            'id': 'old',
            'name': 'Old',
            'clickMin': 0,
            'clickMax': 40,
            'clickStep': 1,
          },
          {'id': 'ek43', 'name': 'EK43', 'burrType': 'flat', 'burrSizeMm': 98},
        ]),
      );
      final e = await grinder(db, 'ek43');
      expect((e.burrType, e.burrSizeMm), ('flat', 98));
      expect(report.sources.single.counts, {SyncOutcome.added: 1});

      // One invalid record skips the whole dataset (as every dataset).
      final bad = await syncInto(
        db,
        targets: {'grinders'},
        fetcher: grinders(2, [
          {'id': 'ek43', 'name': 'EK43', 'burrType': 'flat', 'burrSizeMm': 83},
          {
            'id': 'blade',
            'name': 'Blade',
            'burrType': 'blade',
            'burrSizeMm': 40,
          },
        ]),
      );
      expect(bad.sources.single.problems.single.detail, 'grinders#blade');
      expect((await grinder(db, 'ek43')).burrSizeMm, 98);
    });

    test('a burr the user edited is kept: the grinder is theirs', () async {
      final db = createTestDb();
      Map<String, Object?> record(int mm) => {
        'id': 'ek43',
        'name': 'EK43',
        'burrType': 'flat',
        'burrSizeMm': mm,
      };
      await syncInto(
        db,
        targets: {'grinders'},
        fetcher: grinders(2, [record(98)]),
      );
      await (db.update(db.grinders)..where((g) => g.id.equals(gid('ek43'))))
          .write(const GrindersCompanion(burrSizeMm: Value(95)));
      final report = await syncInto(
        db,
        targets: {'grinders'},
        fetcher: grinders(2, [record(83)]),
      );
      expect(report.sources.single.counts, {SyncOutcome.keptEdited: 1});
      expect((await grinder(db, 'ek43')).burrSizeMm, 95);
    });

    // R24 (ADR-0063): record schema 3.
    Map<String, Object?> c5(Map<String, Object?> extra) => {
      'id': 'c5',
      'name': 'C5',
      'clickMin': 0,
      'clickMax': 150,
      'clickStep': 1,
      ...extra,
    };
    const calibration = {
      'clickMicrons': 15,
      'clicksPerNumber': 5,
      'clicksPerTurn': 50,
    };

    test('schema 3 stores the calibration and the dial direction', () async {
      final db = createTestDb();
      await syncInto(
        db,
        targets: {'grinders'},
        fetcher: grinders(3, [
          c5({...calibration, 'dialReversed': true}),
        ]),
      );
      final g = await grinder(db, 'c5');
      expect(
        (g.clickMicrons, g.clicksPerNumber, g.clicksPerTurn, g.dialReversed),
        (15.0, 5, 50, true),
      );
    });

    test(
      'a row synced before v24 is not released: it gets the new values',
      () async {
        final db = createTestDb();
        await syncInto(
          db,
          targets: {'grinders'},
          fetcher: grinders(2, [c5({})]),
        );
        // The baseline as an older app stored it: without the new keys.
        final record = await db.select(db.syncRecords).getSingle();
        final baseline = jsonDecode(record.baseline!) as Map<String, Object?>
          ..removeWhere(
            (k, _) => calibration.containsKey(k) || k == 'dialReversed',
          );
        await db
            .update(db.syncRecords)
            .write(SyncRecordsCompanion(baseline: Value(jsonEncode(baseline))));

        // The same old dataset again changes nothing.
        final same = await syncInto(
          db,
          targets: {'grinders'},
          fetcher: grinders(2, [c5({})]),
        );
        expect(same.changed, isFalse);

        final report = await syncInto(
          db,
          targets: {'grinders'},
          fetcher: grinders(3, [c5(calibration)]),
        );
        expect(report.sources.single.counts, {SyncOutcome.updated: 1});
        expect((await grinder(db, 'c5')).clickMicrons, 15);
        final tags = await SyncRepository(db).watchTags('grinders').first;
        expect(tags.keys, contains(gid('c5')));
      },
    );

    test('an invalid calibration makes the dataset invalid', () async {
      final db = createTestDb();
      final report = await syncInto(
        db,
        targets: {'grinders'},
        fetcher: grinders(3, [
          c5({'clickStep': 0.5, 'clicksPerNumber': 5}),
        ]),
      );
      expect(report.sources.single.problems.single.detail, 'grinders#c5');
      expect(await db.select(db.grinders).get(), isEmpty);
    });

    // Spec section 2, the dataset table: what each ready-made grinder does.
    test('data/grinders.json: taste step and notation per grinder', () async {
      final db = createTestDb();
      await syncInto(db, targets: {'grinders'});
      final expected = <String, (double, int?, int?)>{
        '1zpresso-j-ultra': (6, 10, 100),
        '1zpresso-k-ultra': (2, 10, null),
        'aeropress-manual-grinder': (2, null, null),
        'kingrinder-k6': (3, null, null),
        'millab-m01': (4, null, null),
        'timemore-c3-esp-pro': (2, null, null),
        'timemore-c5-esp-pro': (3, 5, 50),
        'timemore-c5-pro': (1, null, null),
        'timemore-s5-pro': (3, null, null),
      };
      for (final MapEntry(:key, :value) in expected.entries) {
        final g = await grinder(db, key);
        expect(
          (scaleOf(g)!.tasteStep, g.clicksPerNumber, g.clicksPerTurn),
          value,
          reason: key,
        );
        expect(g.dialReversed, isFalse, reason: key);
      }
    });

    test('a dataset of schema 4 needs a newer app', () async {
      final db = createTestDb();
      final report = await syncInto(
        db,
        targets: {'grinders'},
        fetcher: grinders(4, [
          {'id': 'x', 'name': 'X'},
        ]),
      );
      expect(report.sources.single.problems.single.needsNewerApp, isTrue);
      expect(await db.select(db.grinders).get(), isEmpty);
    });
  });
}
