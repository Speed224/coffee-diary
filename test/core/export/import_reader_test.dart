import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/export/import_exception.dart';
import 'package:coffee_diary/core/export/import_reader.dart';
import 'package:coffee_diary/core/export/zip.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/temp_dir.dart';
import '../../helpers/test_db.dart';

typedef Json = Map<String, dynamic>;

Json base() =>
    jsonDecode(File('test/fixtures/export/v5.json').readAsStringSync()) as Json;

List<Json> rowsOf(Json json, String key) => (json[key] as List).cast<Json>();

Json item(String kind, String key) => {
  'id': '$kind:$key',
  'kind': kind,
  'builtInKey': key,
  'label': null,
  'createdAt': '2026-01-01T00:00:00.000Z',
  'updatedAt': '2026-01-01T00:00:00.000Z',
};

void main() {
  late Directory dir;
  late AppDatabase db;
  setUp(() {
    dir = createTestDir();
    db = createTestDb();
  });

  Future<ImportPlan> read(Object content, {String name = 'in.file'}) async {
    final file = File('${dir.path}/$name');
    if (content is Json) {
      file.writeAsStringSync(jsonEncode(content));
    } else if (content is String) {
      file.writeAsStringSync(content);
    } else {
      file.writeAsBytesSync(content as List<int>);
    }
    return ImportReader(db).read(file);
  }

  Future<ImportException> refused(Object content) async {
    try {
      await read(content);
    } on ImportException catch (e) {
      return e;
    }
    fail('the import was accepted');
  }

  Future<void> expectRefused(
    Object content,
    ImportProblem problem, {
    String? table,
    String? row,
    int? version,
  }) async {
    final e = await refused(content);
    expect(e.problem, problem, reason: '$e');
    if (table != null) expect(e.table, table);
    if (row != null) expect(e.row, row);
    if (version != null) expect(e.version, version);
  }

  Future<void> expectInvalid(
    void Function(Json json) change, {
    String? table,
    String? row,
  }) {
    final json = base();
    change(json);
    return expectRefused(
      json,
      ImportProblem.invalidData,
      table: table,
      row: row,
    );
  }

  Future<void> expectRefusedRef(
    void Function(Json json) change,
    String table,
    String row,
  ) {
    final json = base();
    change(json);
    return expectRefused(
      json,
      ImportProblem.brokenReference,
      table: table,
      row: row,
    );
  }

  test('v13 pours: a valid timing imports, broken ones are refused', () async {
    Json v13(void Function(Json brew) change) {
      final json = jsonDecode(
        File('test/fixtures/export/v12.json').readAsStringSync(),
      ) as Json..['schemaVersion'] = 13;
      final brew = rowsOf(json, 'brews').first
        ..remove('pourMarksMs')
        ..['bloomPourEndMs'] = 10000
        ..['pours'] = [
          {'startMs': 45000, 'endMs': 65000},
          {'startMs': 75000, 'endMs': null},
        ];
      change(brew);
      return json;
    }

    final plan = await read(v13((_) {}));
    expect((plan.rows['brews']!.single as Brew).timing.pourDurationsMs, [
      20000,
      null,
    ]);
    for (final change in <void Function(Json)>[
      (b) => b['pours'] = [
        {'startMs': 45000, 'endMs': 80000},
        {'startMs': 75000, 'endMs': null},
      ],
      (b) => b['bloomPourEndMs'] = 50000,
      (b) => b['pours'] = 'x',
    ]) {
      final e = await refused(v13(change));
      expect((e.problem, e.table), (ImportProblem.invalidData, 'brews'));
    }
  });

  test('v16 grams: valid pour grams and plans import, bad ones are refused '
      '(ADR-0047)', () async {
    Json v16(void Function(Json brew, Json recipe) change) {
      final json = jsonDecode(
        File('test/fixtures/export/v15.json').readAsStringSync(),
      ) as Json..['schemaVersion'] = 16;
      final brew = rowsOf(json, 'brews').last
        ..['bloomPourGrams'] = 40.5
        ..['pours'] = <Json>[
          {'startMs': 45000, 'endMs': 65000, 'grams': 100},
          {'startMs': 75000, 'endMs': 95000, 'grams': 109.5},
        ];
      final recipe = rowsOf(json, 'recipes').single
        ..['bloomPourGrams'] = 40
        ..['pourGrams'] = <num>[100, 110.5];
      change(brew, recipe);
      return json;
    }

    final plan = await read(v16((_, _) {}));
    final brew = plan.rows['brews']!.last as Brew;
    expect(brew.timing.bloomPourGrams, 40.5);
    expect([for (final p in brew.pours) p.grams], [100, 109.5]);
    final recipe = plan.rows['recipes']!.single as Recipe;
    expect(recipe.plan.pourGrams, [100, 110.5]);
    final noPours = await read(v16((_, r) => r['pourGrams'] = <num>[]));
    expect(
      (noPours.rows['recipes']!.single as Recipe).plan,
      legacyRecipePlan(40, []),
    );
    for (final (table, change) in <(String, void Function(Json, Json))>[
      ('brews', (b, _) => (b['pours']! as List<Json>).first['grams'] = 5000.1),
      ('brews', (b, _) => (b['pours']! as List<Json>).first['grams'] = 10.25),
      ('brews', (b, _) => b['bloomPourGrams'] = -1),
      ('brews', (b, _) => b['bloomEndMs'] = b['bloomPourEndMs'] = null),
      ('recipes', (_, r) => r['pourGrams'] = [100, 0.05]),
      ('recipes', (_, r) => r['bloomPourGrams'] = 6000),
      ('recipes', (_, r) => r['pourGrams'] = List.filled(31, 10)),
    ]) {
      final e = await refused(v16(change));
      expect((e.problem, e.table), (ImportProblem.invalidData, table));
    }
  });

  test('v17 steps: a guided plan imports, malformed ones are refused '
      '(ADR-0049)', () async {
    Json v17(Object? steps) {
      final json = jsonDecode(
        File('test/fixtures/export/v15.json').readAsStringSync(),
      ) as Json..['schemaVersion'] = 17;
      final recipe = rowsOf(json, 'recipes').single
        ..remove('bloomPourGrams')
        ..remove('pourGrams')
        ..['steps'] = steps;
      expect(recipe['steps'], steps);
      return json;
    }

    final plan = await read(
      v17([
        {'kind': 'bloom', 'startMs': 0, 'endMs': 10000, 'grams': 45},
        {'kind': 'swirl', 'startMs': 10000},
      ]),
    );
    expect((plan.rows['recipes']!.single as Recipe).plan.isGuided, isTrue);
    final unsorted = await read(
      v17([
        {'kind': 'swirl', 'startMs': 10000},
        {'kind': 'bloom', 'startMs': 0, 'endMs': 10000, 'grams': 45},
      ]),
    );
    expect(
      [
        for (final s in (unsorted.rows['recipes']!.single as Recipe).steps!)
          s.kind.name,
      ],
      ['bloom', 'swirl'],
      reason: 'a guided plan is stored sorted by time',
    );
    for (final bad in <Object?>[
      'x',
      [
        {'kind': 'dance'},
      ],
      [
        {'kind': 'pour', 'startMs': 0},
      ],
      [
        {'kind': 'swirl', 'startMs': 0, 'grams': 5},
      ],
    ]) {
      final e = await refused(v17(bad));
      expect((e.problem, e.table), (ImportProblem.invalidData, 'recipes'));
    }
  });

  group('container and header', () {
    test('not a ZIP and not JSON', () async {
      await expectRefused('hello world', ImportProblem.unreadable);
      await expectRefused(<int>[], ImportProblem.unreadable);
      await expectRefused('[1, 2]', ImportProblem.unreadable);
      await expectRefused('{ not json', ImportProblem.unreadable);
      await expectRefused('{"a":1}garbage', ImportProblem.unreadable);
      await expectRefused([
        0x50,
        0x4B,
        0x03,
        0x04,
        1,
        2,
        3,
        4,
      ], ImportProblem.unreadable);
      await expectRefused('"text"', ImportProblem.unreadable);
    });

    test('wrong format or version field', () async {
      await expectRefused({'a': 1}, ImportProblem.notBackup);
      await expectRefused(
        base()..['format'] = 'other',
        ImportProblem.notBackup,
      );
      await expectRefused(
        base()..remove('schemaVersion'),
        ImportProblem.notBackup,
      );
      await expectRefused(
        base()..['schemaVersion'] = '5',
        ImportProblem.notBackup,
      );
      await expectRefused(
        base()..['schemaVersion'] = 0,
        ImportProblem.notBackup,
      );
      await expectRefused(
        base()..['schemaVersion'] = 5.5,
        ImportProblem.notBackup,
      );
    });

    test('a data.json over the limit', () async {
      final big = File('${dir.path}/big.json')
        ..writeAsStringSync(
          '{"format":"coffee-diary"${' ' * (maxDataJsonBytes + 10)}}',
        );
      await expectRefused(big.readAsBytesSync(), ImportProblem.tooLarge);
      final zip = await _zipOf(dir, {
        'data.json': Uint8List(maxDataJsonBytes + 10),
      });
      await expectRefused(zip.readAsBytesSync(), ImportProblem.tooLarge);
    });

    test('a ZIP backup is accepted and other entries are ignored', () async {
      final text = File('test/fixtures/export/v5.json').readAsBytesSync();
      final zip = await _zipOf(dir, {
        '__MACOSX/._data.json': [1, 2],
        'notes.txt': [3],
        '../evil': [4],
        'data.json': text,
      });
      final plan = await read(zip.readAsBytesSync());
      expect(plan.count('ratings'), 1);
      expect(
        Directory(dir.path).parent
            .listSync()
            .any((e) => e.path.endsWith('/evil')),
        isFalse,
      );
    });
  });

  group('refuses invalid rows with the table and row', () {
    test('a duplicate primary key', () async {
      await expectInvalid(
        (j) => rowsOf(j, 'coffees').add({...rowsOf(j, 'coffees').first}),
        table: 'coffees',
        row: 'coffee-1',
      );
      await expectInvalid(
        (j) => rowsOf(
          j,
          'ratingFlavorTags',
        ).add({...rowsOf(j, 'ratingFlavorTags').first}),
        table: 'ratingFlavorTags',
      );
    });

    test('a date that does not parse', () async {
      await expectInvalid(
        (j) => rowsOf(j, 'brews').first['brewedAt'] = 'yesterday',
        table: 'brews',
        row: 'brew-1',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'lots').first['roastDate'] = 12,
        table: 'lots',
      );
    });

    test('values outside the rules', () async {
      await expectInvalid(
        (j) => rowsOf(j, 'brews').first['doseGrams'] = 0,
        table: 'brews',
        row: 'brew-1',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'brews').first['doseGrams'] = 15.55,
        table: 'brews',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'brews').first['waterTempC'] = 140,
        table: 'brews',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'brews').first['totalTimeMs'] = 0,
        table: 'brews',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'brews').first['bloomEndMs'] = 5000,
        table: 'brews',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'ratings').first['overall'] = 11,
        table: 'ratings',
        row: 'brew-1',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'ratings').first['aroma'] = 0,
        table: 'ratings',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'lots').first['weightGrams'] = 0,
        table: 'lots',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'lots').first['price'] = -1,
        table: 'lots',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'lots').first['lowStockThresholdGrams'] = 9000,
        table: 'lots',
      );
    });

    test('a brew whose recipe belongs to another method', () async {
      Json recipe(String method) => {
        'id': 'recipe-1',
        'methodId': method,
        'name': 'Basic',
        'doseGrams': 15.0,
        'waterGrams': null,
        'beverageGrams': null,
        'waterTempC': null,
        'grinderId': null,
        'grindSetting': null,
        'notes': null,
        'createdAt': '2026-03-01T08:30:00.000Z',
        'updatedAt': '2026-03-01T08:30:00.000Z',
      };
      void twoMethods(Json j) {
        final other = Json.of(rowsOf(j, 'brewMethods').first)
          ..['id'] = 'method:other'
          ..['builtInKey'] = null
          ..['name'] = 'Other';
        j['brewMethods'] = [...rowsOf(j, 'brewMethods'), other];
      }

      final ok = base();
      twoMethods(ok);
      ok['recipes'] = [recipe('method:v60')];
      rowsOf(ok, 'brews').first['recipeId'] = 'recipe-1';
      expect((await read(ok)).count('brews'), 1);
      await expectInvalid(
        (j) {
          twoMethods(j);
          j['recipes'] = [recipe('method:other')];
          rowsOf(j, 'brews').first['recipeId'] = 'recipe-1';
        },
        table: 'brews',
        row: 'brew-1',
      );
    });

    test('grinder scales and grind clicks/RPM (ADR-0035)', () async {
      Json grinder() => {
        'id': 'g',
        'name': 'Comandante',
        'notes': null,
        'archived': false,
        'clickMin': 0.0,
        'clickMax': 40.0,
        'clickStep': 0.5,
        'rpmMin': 400,
        'rpmMax': 1200,
        'createdAt': '2026-03-01T08:00:00.000Z',
        'updatedAt': '2026-03-01T08:00:00.000Z',
      };
      final ok = base()..['grinders'] = [grinder()];
      final g = (await read(ok)).rows['grinders']!.single as Grinder;
      expect((g.clickStep, g.rpmMax), (0.5, 1200));
      for (final change in <void Function(Json)>[
        (r) => r.remove('clickMax'),
        (r) => r['clickStep'] = 0.3,
        (r) => r['clickMax'] = 1000.0,
        (r) => r['rpmMin'] = 405,
        (r) => r['rpmMax'] = 100,
      ]) {
        final row = grinder();
        change(row);
        await expectInvalid((j) => j['grinders'] = [row], table: 'grinders');
      }
      await expectInvalid(
        (j) => rowsOf(j, 'brews').first['grindClicks'] = 1000.0,
        table: 'brews',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'brews').first['grindRpm'] = 5,
        table: 'brews',
      );
      final good = base();
      rowsOf(good, 'brews').first['grindClicks'] = 24.5;
      rowsOf(good, 'brews').first['grindRpm'] = 1200;
      final brew = (await read(good)).rows['brews']!.single as Brew;
      expect((brew.grindClicks, brew.grindRpm), (24.5, 1200));
    });

    test('a rating tag that is not a flavor', () async {
      await expectInvalid((j) {
        rowsOf(j, 'catalogItems').add(item('process', 'washed'));
        rowsOf(
          j,
          'ratingFlavorTags',
        ).add({'brewId': 'brew-1', 'itemId': 'process:washed'});
      }, table: 'ratingFlavorTags');
    });
  });

  test('coffee altitude: a range is read, out of range or min > max refused '
      '(ADR-0042)', () async {
    Json v12(Object? min, Object? max) {
      final json = jsonDecode(
        File('test/fixtures/export/v11.json').readAsStringSync(),
      ) as Json;
      json['schemaVersion'] = 12;
      rowsOf(json, 'coffees').first
        ..['altitudeMinM'] = min
        ..['altitudeMaxM'] = max;
      return json;
    }

    final plan = await read(v12(1800, 2100));
    final origin = plan.rows['coffeeOrigins']!.single as CoffeeOrigin;
    expect((origin.altitudeMinM, origin.altitudeMaxM), (1800, 2100));
    for (final (min, max) in [
      (2100, 1800),
      (1800, 6001),
      (-10, 100),
      (1800, null),
    ]) {
      await expectRefused(
        v12(min, max),
        ImportProblem.invalidData,
        table: 'coffeeOrigins',
      );
    }
  });

  test('coffee label colour: null, any 1-32 character name kept, 33 refused '
      '(ADR-0052)', () async {
    Json v18(Object? colour) {
      final json = jsonDecode(
        File('test/fixtures/export/v17.json').readAsStringSync(),
      ) as Json;
      json['schemaVersion'] = 18;
      rowsOf(json, 'coffees').first['labelColor'] = colour;
      return json;
    }

    for (final ok in [null, 'sage', 'aNewerPaletteColour']) {
      final plan = await read(v18(ok));
      expect((plan.rows['coffees']!.single as Coffee).labelColor, ok);
    }
    for (final bad in ['x' * 33]) {
      await expectRefused(
        v18(bad),
        ImportProblem.invalidData,
        table: 'coffees',
        row: 'coffee-1',
      );
    }
  });

  group('lot withdrawals (ADR-0054)', () {
    Json v19(void Function(Json row) change) {
      final json = jsonDecode(
        File('test/fixtures/export/v18.json').readAsStringSync(),
      ) as Json;
      json['schemaVersion'] = 19;
      final row = <String, dynamic>{
        'id': 'w-1',
        'createdAt': '2026-02-01T09:00:00.000Z',
        'updatedAt': '2026-02-01T09:00:00.000Z',
        'lotId': 'lot-1',
        'grams': 18.0,
        'removedAt': '2026-02-01T09:00:00.000Z',
        'reason': '  ',
      };
      change(row);
      json['lotWithdrawals'] = [row];
      return json;
    }

    test('a valid removal imports, a blank reason becomes null', () async {
      final plan = await read(v19((_) {}));
      final w = plan.rows['lotWithdrawals']!.single as LotWithdrawal;
      expect((w.grams, w.reason), (18.0, null));
    });

    test(
      'the reason counts characters: 100 emoji import, 101 refused',
      () async {
        final plan = await read(v19((r) => r['reason'] = '\u{1F600}' * 100));
        final w = plan.rows['lotWithdrawals']!.single as LotWithdrawal;
        expect(w.reason!.runes, hasLength(100));
        await expectRefused(
          v19((r) => r['reason'] = '\u{1F600}' * 101),
          ImportProblem.invalidData,
          table: 'lotWithdrawals',
          row: 'w-1',
        );
      },
    );

    test('a removal of a bag missing from the file is refused', () async {
      await expectRefused(
        v19((r) => r['lotId'] = 'nope'),
        ImportProblem.brokenReference,
        table: 'lotWithdrawals',
        row: 'w-1',
      );
    });

    test(
      '0, 2 decimals, too many grams and a long reason are refused',
      () async {
        for (final change in <void Function(Json)>[
          (r) => r['grams'] = 0,
          (r) => r['grams'] = 1.25,
          (r) => r['grams'] = 100000.5,
          (r) => r['reason'] = 'x' * 101,
        ]) {
          await expectRefused(
            v19(change),
            ImportProblem.invalidData,
            table: 'lotWithdrawals',
            row: 'w-1',
          );
        }
      },
    );
  });

  group('waters (ADR-0039)', () {
    Json v9() =>
        jsonDecode(File('test/fixtures/export/v9.json').readAsStringSync())
            as Json;
    Json water() => {
      'id': 'w',
      'name': 'Aurora',
      'brand': null,
      'kind': 'bottled',
      'tdsMgL': 158.0,
      'calciumMgL': null,
      'magnesiumMgL': null,
      'bicarbonateMgL': null,
      'ph': 7.6,
      'sodiumMgL': null,
      'potassiumMgL': null,
      'chlorideMgL': null,
      'sulfateMgL': null,
      'nitrateMgL': null,
      'notes': null,
      'sortOrder': 0,
      'archived': false,
      'createdAt': '2026-03-01T08:00:00.000Z',
      'updatedAt': '2026-03-01T08:00:00.000Z',
    };

    test('a pH out of range is invalid data', () async {
      final ok = v9()..['waters'] = [water()];
      rowsOf(ok, 'brews').first['waterId'] = 'w';
      final plan = await read(ok);
      expect((plan.rows['brews']!.single as Brew).waterId, 'w');
      final bad = v9()..['waters'] = [water()..['ph'] = 15.0];
      await expectRefused(bad, ImportProblem.invalidData, table: 'waters');
    });

    test('a conductivity out of range is invalid data', () async {
      Json v11(double conductivity) => v9()
        ..['schemaVersion'] = 11
        ..['waters'] = [water()..['conductivityUsCm'] = conductivity];
      final plan = await read(v11(20000));
      expect((plan.rows['waters']!.single as Water).conductivityUsCm, 20000);
      await expectRefused(
        v11(20000.01),
        ImportProblem.invalidData,
        table: 'waters',
      );
    });

    test('a brew whose water is not in the file', () async {
      final json = v9();
      rowsOf(json, 'brews').first['waterId'] = 'ghost';
      await expectRefused(
        json,
        ImportProblem.brokenReference,
        table: 'brews',
        row: 'brew-1',
      );
    });
  });

  group('refuses broken references', () {
    test('a brew to a missing lot', () async {
      await expectRefusedRef(
        (j) => rowsOf(j, 'brews').first['lotId'] = 'nope',
        'brewLots',
        'brew-1|nope',
      );
    });

    test('a rating whose brew is missing', () async {
      await expectRefusedRef(
        (j) => rowsOf(j, 'ratings').first['brewId'] = 'ghost',
        'ratings',
        'ghost',
      );
    });
  });

  group('normalization', () {
    test('timestamps become UTC, date-only values midnight UTC', () async {
      final j = base();
      rowsOf(j, 'brews').first['brewedAt'] = '2026-05-01T11:00:00+02:00';
      rowsOf(j, 'lots').first['roastDate'] = '2026-02-20T13:45:10Z';
      rowsOf(j, 'lots').first['purchaseDate'] = '2026-02-21';
      rowsOf(j, 'lots').first['openedDate'] = '2026-11-28';
      final plan = await read(j);
      final brew = plan.rows['brews']!.single as Brew;
      expect(brew.brewedAt, DateTime.utc(2026, 5, 1, 9));
      expect(brew.brewedAt.isUtc, isTrue);
      final lot = plan.rows['lots']!.single as Lot;
      expect(lot.roastDate, DateTime.utc(2026, 2, 20));
      expect(lot.purchaseDate, DateTime.utc(2026, 2, 21));
      expect(lot.openedDate, DateTime.utc(2026, 11, 28));
    });

    test(
      'an unsupported locale becomes null, settings are normalized',
      () async {
        final j = base();
        j['settings'] = {
          'locale': 'fr',
          'handedness': 'both',
          'lowStockDefaultGrams': -3,
          'themeMode': 'dark',
        };
        final settings = (await read(j)).settings;
        expect(settings.locale, isNull);
        expect(settings.handedness.name, 'right');
        expect(settings.lowStockDefaultGrams, 50);
        expect(settings.themeMode.name, 'dark');
        j['settings'] = {'locale': 'it'};
        expect((await read(j)).settings.locale, const Locale('it'));
        j['settings'] = 'nonsense';
        expect((await read(j)).settings.locale, isNull);
        j.remove('settings');
        expect((await read(j)).settings.themeMode.name, 'system');
      },
    );

    test('missing arrays mean empty, extra keys are ignored', () async {
      final plan = await read({
        'format': 'coffee-diary',
        'schemaVersion': 5,
        'unknownTable': [1, 2],
        'coffees': <Json>[],
      });
      for (final key in plan.rows.keys) {
        expect(plan.count(key), 0);
      }
      expect(plan.exportedAt, isNull);
      expect(plan.appVersion, isNull);
    });
  });

  group('R19 rows (ADR-0058)', () {
    Json v21(void Function(Json json) change) {
      final json = jsonDecode(
        File('test/fixtures/export/v20.json').readAsStringSync(),
      ) as Json;
      json['schemaVersion'] = 21;
      for (final c in rowsOf(json, 'coffees')) {
        c['favorite'] = false;
      }
      json['maintenanceItems'] = [
        {
          'id': 'm-1',
          'createdAt': '2026-12-01T09:00:00.000Z',
          'updatedAt': '2026-12-01T09:00:00.000Z',
          'name': '  Clean burrs ',
          'grinderId': 'grinder-1',
          'intervalDays': null,
          'intervalGrams': 5000,
          'lastDoneAt': '2026-12-01T09:00:00.000Z',
        },
      ];
      change(json);
      return json;
    }

    test('valid TDS, burrs and an item import; the name is trimmed', () async {
      final plan = await read(
        v21((j) {
          rowsOf(j, 'brews').first['tdsPercent'] = 1.38;
          rowsOf(j, 'grinders').first
            ..['burrType'] = 'conical'
            ..['burrSizeMm'] = 64;
          rowsOf(j, 'grinders').last['burrType'] = 'aFutureShape';
        }),
      );
      expect((plan.rows['brews']!.first as Brew).tdsPercent, 1.38);
      final grinders = plan.rows['grinders']!.cast<Grinder>();
      expect(
        (grinders.first.burrType, grinders.first.burrSizeMm),
        ('conical', 64),
      );
      expect(grinders.last.burrType, 'aFutureShape');
      expect(
        (plan.rows['maintenanceItems']!.single as MaintenanceItem).name,
        'Clean burrs',
      );
    });

    test('rows that break a rule are refused as invalid data', () async {
      for (final (table, id, change) in <(String, String, void Function(Json))>[
        ('brews', 'brew-1', (j) => rowsOf(j, 'brews').first['tdsPercent'] = 31),
        (
          'brews',
          'brew-1',
          (j) => rowsOf(j, 'brews').first['tdsPercent'] = 1.385,
        ),
        (
          'grinders',
          'grinder-1',
          (j) {
            rowsOf(j, 'grinders').first
              ..['burrType'] = 'blade'
              ..['burrSizeMm'] = 64;
          },
        ),
        (
          'grinders',
          'grinder-1',
          (j) => rowsOf(j, 'grinders').first['burrSizeMm'] = 9,
        ),
        (
          'maintenanceItems',
          'm-1',
          (j) => rowsOf(j, 'maintenanceItems').single['grinderId'] = null,
        ),
        (
          'maintenanceItems',
          'm-1',
          (j) => rowsOf(j, 'maintenanceItems').single['intervalGrams'] = 150,
        ),
        (
          'maintenanceItems',
          'm-1',
          (j) => rowsOf(j, 'maintenanceItems').single['intervalDays'] = 7,
        ),
        (
          'maintenanceItems',
          'm-1',
          (j) => rowsOf(j, 'maintenanceItems').single['name'] = ' ',
        ),
      ]) {
        await expectRefused(
          v21(change),
          ImportProblem.invalidData,
          table: table,
          row: id,
        );
      }
    });

    test('an item of a grinder missing from the file is refused', () async {
      await expectRefused(
        v21((j) => rowsOf(j, 'maintenanceItems').single['grinderId'] = 'nope'),
        ImportProblem.brokenReference,
        table: 'maintenanceItems',
        row: 'm-1',
      );
    });
  });

  test('R20 blends: a valid one imports, broken ones are refused '
      '(ADR-0059)', () async {
    // v22 file: brew-1 (dose 15) uses [parts] (lot, grams) in order.
    Json v22(List<(String, num)> parts, {num? dose, List<int>? positions}) {
      final json = jsonDecode(
        File('test/fixtures/export/v21.json').readAsStringSync(),
      ) as Json;
      json['schemaVersion'] = 22;
      // The v21 fixture's origin links are in the old shape (ADR-0060).
      json.remove('coffeeCatalogItems');
      for (var i = 4; i <= 6; i++) {
        rowsOf(
          json,
          'lots',
        ).add({...rowsOf(json, 'lots').first, 'id': 'lot-$i'});
      }
      for (final b in rowsOf(json, 'brews')) {
        b.remove('lotId');
      }
      if (dose != null) rowsOf(json, 'brews').first['doseGrams'] = dose;
      json['brewLots'] = [
        for (final (i, (lot, grams)) in parts.indexed)
          {
            'brewId': 'brew-1',
            'lotId': lot,
            'grams': grams,
            'position': positions?[i] ?? i,
          },
      ];
      return json;
    }

    final plan = await read(v22([('lot-1', 10), ('lot-2', 5)]));
    expect(plan.rows['brewLots']!.cast<BrewLot>().map((p) => p.grams), [10, 5]);

    for (final (name, json, problem) in <(String, Json, ImportProblem)>[
      (
        'six parts',
        v22([for (var i = 1; i <= 6; i++) ('lot-$i', 2.5)]),
        ImportProblem.invalidData,
      ),
      (
        'a bag twice',
        v22([('lot-1', 10), ('lot-1', 5)]),
        ImportProblem.invalidData,
      ),
      (
        'a gap in positions',
        v22([('lot-1', 10), ('lot-2', 5)], positions: [0, 2]),
        ImportProblem.invalidData,
      ),
      (
        'sum differs from the dose',
        v22([('lot-1', 10), ('lot-2', 4)]),
        ImportProblem.invalidData,
      ),
      (
        'zero grams',
        v22([('lot-1', 15), ('lot-2', 0)]),
        ImportProblem.invalidData,
      ),
      (
        'negative grams',
        v22([('lot-1', 20), ('lot-2', -5)]),
        ImportProblem.invalidData,
      ),
      (
        'two decimals',
        v22([('lot-1', 10.25), ('lot-2', 4.75)]),
        ImportProblem.invalidData,
      ),
      (
        'a bag missing from the file',
        v22([('lot-1', 10), ('ghost', 5)]),
        ImportProblem.brokenReference,
      ),
    ]) {
      final e = await refused(json);
      expect(e.problem, problem, reason: '$name: $e');
      expect(e.table, 'brewLots', reason: name);
    }
  });

  test('R20 origins: broken blends are refused, a v21 max-only altitude is not '
      'dropped (RB5)', () async {
    // v22 file: coffee-1 has the given origins (percent, position).
    Json v22(List<(int?, int)> origins) {
      final json = jsonDecode(
        File('test/fixtures/export/v21.json').readAsStringSync(),
      ) as Json;
      json['schemaVersion'] = 22;
      json.remove('coffeeCatalogItems');
      for (final b in rowsOf(json, 'brews')) {
        b.remove('lotId');
      }
      json['brewLots'] = <Object?>[];
      json['coffeeOrigins'] = [
        for (final (i, (percent, position)) in origins.indexed)
          {
            'id': 'o$i',
            'coffeeId': 'coffee-1',
            'position': position,
            'percent': percent,
            'region': null,
            'altitudeMinM': null,
            'altitudeMaxM': null,
          },
      ];
      return json;
    }

    final plan = await read(v22([(70, 0), (null, 1)]));
    expect(plan.rows['coffeeOrigins']!.length, 2);

    for (final (name, json) in <(String, Json)>[
      ('a single origin with a percent', v22([(100, 0)])),
      ('a gap in positions', v22([(null, 0), (null, 2)])),
      ('70 + 40', v22([(70, 0), (40, 1)])),
      ('six origins', v22([for (var i = 0; i < 6; i++) (null, i)])),
    ]) {
      final e = await refused(json);
      expect(e.problem, ImportProblem.invalidData, reason: '$name: $e');
      expect(e.table, 'coffeeOrigins', reason: name);
    }

    // v21 coffee with only a max altitude: the origin is made (the value does
    // not vanish) and the half-set range is refused like a v12 one.
    final v21 = jsonDecode(
      File('test/fixtures/export/v21.json').readAsStringSync(),
    ) as Json;
    rowsOf(v21, 'coffees').last['altitudeMaxM'] = 2100;
    final e = await refused(v21);
    expect(e.problem, ImportProblem.invalidData);
    expect(e.table, 'coffeeOrigins');
  });

  test('reading never writes to the database', () async {
    final before = await db.select(db.coffees).get();
    await read(base());
    expect(await db.select(db.coffees).get(), before);
    expect(await db.select(db.brews).get(), isEmpty);
  });
}

Future<File> _zipOf(Directory dir, Map<String, List<int>> entries) async {
  final file = File('${dir.path}/backup.zip');
  final zip = await ZipWriter.create(file);
  for (final e in entries.entries) {
    await zip.addBytes(e.key, e.value);
  }
  await zip.close();
  return file;
}
