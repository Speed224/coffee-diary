import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/brews_csv.dart';
import 'package:coffee_diary/core/export/import_exception.dart';
import 'package:coffee_diary/core/export/import_reader.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';
import '../../helpers/transfer.dart';

typedef Json = Map<String, dynamic>;

// R22 (ADR-0061): brews.quickTaste and brewMethods.brewStyle in data.json v23
// and the CSV.
void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  Json parse(String text) => jsonDecode(text) as Json;
  List<Json> rows(Json json, String key) => (json[key] as List).cast<Json>();

  test(
    'a v22 file imports with built-in styles filled and no quick taste',
    () async {
      final text = File('test/fixtures/export/v22.json').readAsStringSync();
      final plan = await planOf(createTestDb(), text);
      final methods = {
        for (final m in plan.rows['brewMethods']!.cast<BrewMethod>())
          m.builtInKey ?? m.id: m,
      };
      expect(methods['v60']!.brewStyle, 'percolation');
      expect(methods['method-custom']!.brewStyle, isNull);
      for (final b in plan.rows['brews']!.cast<Brew>()) {
        expect(b.quickTaste, isNull);
      }
    },
  );

  group('round trip', () {
    late AppDatabase db;
    late String text;

    setUp(() async {
      db = createTestDb();
      final fx = Fixtures(db);
      final lot = await fx.lot(await fx.coffee(name: 'Kivu'));
      final tasted = await fx.brew(lot, 15, water: 250);
      final unknown = await fx.brew(lot, 15, water: 250);
      await fx.brew(lot, 15, water: 250); // no taste
      final custom = await fx.method(name: 'Kalita');
      final odd = await fx.method(name: 'Odd');
      await db.customStatement(
        "UPDATE brews SET quick_taste = 'bitter' WHERE id = '$tasted'",
      );
      await db.customStatement(
        "UPDATE brews SET quick_taste = 'zesty' WHERE id = '$unknown'",
      );
      await db.customStatement(
        "UPDATE brew_methods SET brew_style = 'percolation' "
        "WHERE id = '$custom'",
      );
      await db.customStatement(
        "UPDATE brew_methods SET brew_style = 'someNewStyle' "
        "WHERE id = '$odd'",
      );
      text = await exportText(db);
    });

    test('the export carries both fields; an unknown value is kept', () {
      final json = parse(text);
      expect(json['schemaVersion'], AppDatabase.latestSchemaVersion);
      expect(text, contains('"ratioBasis":"water","brewStyle":"percolation"'));
      expect(text, contains('"tdsPercent":null,"quickTaste":"bitter"'));
      expect(
        rows(json, 'brews').map((b) => b['quickTaste']),
        unorderedEquals(['bitter', 'zesty', null]),
      );
      final styles = {
        for (final m in rows(json, 'brewMethods')) m['id']: m['brewStyle'],
      };
      expect(styles['method:v60'], 'percolation');
      expect(styles['method:aeropress'], 'immersion');
      expect(styles['method:espresso'], isNull);
      expect(styles.values, contains('someNewStyle'));
    });

    test('replace-import then export is byte-identical', () async {
      final target = createTestDb();
      await replaceWith(target, text);
      expect(await exportText(target), text);
    });
  });

  test('a value of 33 characters is refused, 32 and blank are fine', () async {
    final db = createTestDb();
    final fx = Fixtures(db);
    await fx.brew(await fx.lot(await fx.coffee()), 15);
    final base = parse(await exportText(db));

    Future<ImportPlan> read(void Function(Json json) change) {
      final json = parse(jsonEncode(base));
      change(json);
      return planOf(createTestDb(), jsonEncode(json));
    }

    final ok = await read((j) {
      rows(j, 'brews').first['quickTaste'] = 'x' * 32;
      rows(j, 'brewMethods').first['brewStyle'] = 'y' * 32;
    });
    expect(ok.rows['brews']!.cast<Brew>().first.quickTaste, 'x' * 32);

    final blank = await read((j) {
      rows(j, 'brews').first['quickTaste'] = '  ';
      rows(j, 'brewMethods').first['brewStyle'] = '';
    });
    expect(blank.rows['brews']!.cast<Brew>().first.quickTaste, isNull);
    final edited = rows(base, 'brewMethods').first['id'];
    expect(
      blank.rows['brewMethods']!
          .cast<BrewMethod>()
          .firstWhere((m) => m.id == edited)
          .brewStyle,
      isNull,
    );

    for (final (table, key) in [
      ('brews', 'quickTaste'),
      ('brewMethods', 'brewStyle'),
    ]) {
      await expectLater(
        read((j) => rows(j, table).first[key] = 'x' * 33),
        throwsA(
          isA<ImportException>()
              .having((e) => e.problem, 'problem', ImportProblem.invalidData)
              .having((e) => e.table, 'table', table),
        ),
        reason: table,
      );
    }
  });

  group('CSV', () {
    test('the column sits right before the overall score', () {
      final keys = [for (final c in brewCsvColumns) c.key];
      expect(keys.indexOf('quickTaste') + 1, keys.indexOf('overall'));
    });

    test(
      'header and value are localized; unknown or missing is empty',
      () async {
        final db = createTestDb();
        final fx = Fixtures(db);
        final lot = await fx.lot(await fx.coffee());
        final repo = BrewsRepository(
          db,
          DepletionService(LotsRepository(db), db, autoArchive: () => false),
        );
        final sour = await fx.brew(lot, 15);
        final unknown = await fx.brew(lot, 15);
        final none = await fx.brew(lot, 15);
        await db.customStatement(
          "UPDATE brews SET quick_taste = 'sour' WHERE id = '$sour'",
        );
        await db.customStatement(
          "UPDATE brews SET quick_taste = 'zesty' WHERE id = '$unknown'",
        );
        final column = brewCsvColumns.firstWhere((c) => c.key == 'quickTaste');
        Future<String?> cell(String id, AppLocalizations l10n) async =>
            column.cell(BrewCsvRow(entry: (await repo.watch(id).first)!), l10n);

        final en = lookupAppLocalizations(const Locale('en'));
        final it = lookupAppLocalizations(const Locale('it'));
        expect(en.csvColumn('quickTaste'), 'How was it');
        // The Italian arb uses the typographic apostrophe.
        expect(it.csvColumn('quickTaste'), 'Com\u2019era');
        expect(await cell(sour, en), 'Sour');
        expect(await cell(sour, it), 'Aspra');
        for (final id in [unknown, none]) {
          expect(await cell(id, en) ?? '', isEmpty);
        }
      },
    );
  });
}
