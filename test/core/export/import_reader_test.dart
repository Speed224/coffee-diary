import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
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

    test('a damaged ZIP is unreadable', () async {
      final zip = await _zipOf(dir, {'data.json': utf8.encode('{}')});
      final bytes = zip.readAsBytesSync();
      await expectRefused(
        bytes.sublist(0, bytes.length - 30),
        ImportProblem.unreadable,
      );
    });

    test('a ZIP without data.json is not a backup', () async {
      final zip = await _zipOf(dir, {'../data.json': utf8.encode('{}')});
      await expectRefused(zip.readAsBytesSync(), ImportProblem.notBackup);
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

    test('a newer version', () async {
      await expectRefused(
        base()..['schemaVersion'] = AppDatabase.latestSchemaVersion + 1,
        ImportProblem.newerVersion,
        version: AppDatabase.latestSchemaVersion + 1,
      );
      await expectRefused(
        base()..['schemaVersion'] = 99,
        ImportProblem.newerVersion,
        version: 99,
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

    test('a bare data.json, with BOM and spaces, is accepted', () async {
      final text = File('test/fixtures/export/v5.json').readAsStringSync();
      expect((await read(text)).count('brews'), 1);
      expect((await read('\u{FEFF}  \n$text')).count('brews'), 1);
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
    test('an array that is not a list, a row that is not an object', () async {
      await expectInvalid((j) => j['coffees'] = {'a': 1}, table: 'coffees');
      await expectInvalid(
        (j) => j['coffees'] = [1],
        table: 'coffees',
        row: '#0',
      );
    });

    test('a missing required column', () async {
      await expectInvalid(
        (j) => rowsOf(j, 'coffees').first.remove('name'),
        table: 'coffees',
        row: 'coffee-1',
      );
    });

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

    test('recipe values and names', () async {
      Json recipe() => {
        'id': 'recipe-1',
        'methodId': 'method:v60',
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
      final ok = base()..['recipes'] = [recipe()];
      expect((await read(ok)).count('recipes'), 1);
      await expectInvalid(
        (j) => j['recipes'] = [recipe()..['doseGrams'] = 2000],
        table: 'recipes',
      );
      await expectInvalid(
        (j) => j['recipes'] = [recipe()..['name'] = '  '],
        table: 'recipes',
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

    test('an unknown strict enum value', () async {
      await expectInvalid(
        (j) => rowsOf(j, 'brewMethods').first['ratioBasis'] = 'volume',
        table: 'brewMethods',
        row: 'method:v60',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'catalogItems').first['kind'] = 'brand',
        table: 'catalogItems',
      );
    });

    test('built-in rows with the wrong id or a label', () async {
      await expectInvalid(
        (j) => rowsOf(j, 'catalogItems').first['id'] = 'flavor:other',
        table: 'catalogItems',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'catalogItems').first['label'] = 'Berry',
        table: 'catalogItems',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'brewMethods').first['id'] = 'method:other',
        table: 'brewMethods',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'brewMethods').first['name'] = 'V60',
        table: 'brewMethods',
      );
    });

    test('custom rows without a name', () async {
      await expectInvalid(
        (j) => rowsOf(j, 'coffees').first['name'] = '   ',
        table: 'coffees',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'catalogItems').add({
          ...item('process', 'x'),
          'id': 'custom-1',
          'builtInKey': null,
          'label': ' ',
        }),
        table: 'catalogItems',
        row: 'custom-1',
      );
      await expectInvalid(
        (j) => rowsOf(j, 'brewMethods').add({
          ...rowsOf(j, 'brewMethods').first,
          'id': 'custom-method',
          'builtInKey': null,
          'name': null,
        }),
        table: 'brewMethods',
        row: 'custom-method',
      );
      await expectInvalid(
        (j) => j['grinders'] = [
          {
            'id': 'g',
            'name': '',
            'notes': null,
            'archived': false,
            'createdAt': '2026-03-01T08:00:00.000Z',
            'updatedAt': '2026-03-01T08:00:00.000Z',
          },
        ],
        table: 'grinders',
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

    test('two origins on one coffee', () async {
      await expectInvalid(
        (j) {
          rowsOf(j, 'catalogItems')
            ..add(item('origin', 'ET'))
            ..add(item('origin', 'KE'));
          j['coffeeCatalogItems'] = [
            {'coffeeId': 'coffee-1', 'itemId': 'origin:ET'},
            {'coffeeId': 'coffee-1', 'itemId': 'origin:KE'},
          ];
        },
        table: 'coffeeCatalogItems',
        row: 'coffee-1',
      );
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

  group('refuses broken references', () {
    test('a brew to a missing lot', () async {
      await expectRefusedRef(
        (j) => rowsOf(j, 'brews').first['lotId'] = 'nope',
        'brews',
        'brew-1',
      );
    });

    test('a brew to a missing method, a lot to a missing coffee', () async {
      await expectRefusedRef(
        (j) => rowsOf(j, 'brews').first['methodId'] = 'method:ghost',
        'brews',
        'brew-1',
      );
      await expectRefusedRef(
        (j) => rowsOf(j, 'lots').first['coffeeId'] = 'ghost',
        'lots',
        'lot-1',
      );
    });

    test('a link to a missing item or parent', () async {
      await expectRefusedRef(
        (j) => rowsOf(j, 'ratingFlavorTags').first['itemId'] = 'flavor:ghost',
        'ratingFlavorTags',
        'brew-1|flavor:ghost',
      );
      await expectRefusedRef(
        (j) => j['coffeeCatalogItems'] = [
          {'coffeeId': 'ghost', 'itemId': 'flavor:berry'},
        ],
        'coffeeCatalogItems',
        'ghost|flavor:berry',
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
      final plan = await read(j);
      final brew = plan.rows['brews']!.single as Brew;
      expect(brew.brewedAt, DateTime.utc(2026, 5, 1, 9));
      expect(brew.brewedAt.isUtc, isTrue);
      final lot = plan.rows['lots']!.single as Lot;
      expect(lot.roastDate, DateTime.utc(2026, 2, 20));
      expect(lot.purchaseDate, DateTime.utc(2026, 2, 21));
    });

    test('blank optional text becomes null, text is trimmed', () async {
      final j = base();
      rowsOf(j, 'ratings').first['notes'] = '  \n ';
      rowsOf(j, 'brews').first['notes'] = '';
      rowsOf(j, 'brews').first['grindSetting'] = ' 14 ';
      rowsOf(j, 'coffees').first['roaster'] = '  Roasty ';
      final plan = await read(j);
      expect((plan.rows['ratings']!.single as Rating).notes, isNull);
      final brew = plan.rows['brews']!.single as Brew;
      expect(brew.notes, isNull);
      expect(brew.grindSetting, '14');
      expect((plan.rows['coffees']!.single as Coffee).roaster, 'Roasty');
    });

    test('a method without the dose gets it', () async {
      final j = base();
      rowsOf(j, 'brewMethods').first['fields'] = ['water', 'bogus'];
      final method = (await read(j)).rows['brewMethods']!.single as BrewMethod;
      expect(method.fields, {BrewField.dose, BrewField.water});
    });

    test('pour marks are sorted and junk dropped', () async {
      final j = base();
      rowsOf(j, 'brews').first
        ..['totalTimeMs'] = 180000
        ..['pourMarksMs'] = [90000, 'x', null, 60000];
      final brew = (await read(j)).rows['brews']!.single as Brew;
      expect(brew.pourMarksMs, [60000, 90000]);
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

    test('unknown built-in keys and unknown icons are kept', () async {
      final j = base();
      rowsOf(j, 'catalogItems').add(item('flavor', 'futureFlavor'));
      rowsOf(j, 'brewMethods').first['icon'] = 'rocket';
      rowsOf(j, 'brewMethods').add({
        ...rowsOf(j, 'brewMethods').first,
        'id': 'method:future',
        'builtInKey': 'future',
      });
      final plan = await read(j);
      expect(
        plan.rows['catalogItems']!.cast<CatalogItem>().map((i) => i.id),
        contains('flavor:futureFlavor'),
      );
      final methods = plan.rows['brewMethods']!.cast<BrewMethod>();
      expect(methods.first.icon, 'rocket');
      expect(methods.map((m) => m.builtInKey), contains('future'));
    });

    test('an integer where a double is expected', () async {
      final j = base();
      rowsOf(j, 'brews').first['doseGrams'] = 18;
      final brew = (await read(j)).rows['brews']!.single as Brew;
      expect(brew.doseGrams, 18.0);
    });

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

    test('the plan carries the source version, date and app version', () async {
      final plan = await read(base());
      expect(plan.sourceSchemaVersion, 5);
      expect(plan.exportedAt, DateTime.utc(2026, 5, 1, 10));
      expect(plan.appVersion, '0.0.5');
    });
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
