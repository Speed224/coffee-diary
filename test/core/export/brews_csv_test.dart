import 'dart:io';

import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/export/brews_csv.dart';
import 'package:coffee_diary/core/export/csv.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/temp_dir.dart';
import '../../helpers/test_db.dart';

/// A minimal RFC 4180 reader for the tests.
List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c == '"' && i + 1 < text.length && text[i + 1] == '"') {
        cell.write('"');
        i++;
      } else if (c == '"') {
        quoted = false;
      } else {
        cell.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == ',') {
      row.add(cell.toString());
      cell.clear();
    } else if (c == '\r' && text[i + 1] == '\n') {
      row.add(cell.toString());
      cell.clear();
      rows.add(row);
      row = [];
      i++;
    } else {
      cell.write(c);
    }
  }
  return rows;
}

void main() {
  late AppLocalizations en;
  late AppLocalizations it;
  setUp(() {
    en = lookupAppLocalizations(const Locale('en'));
    it = lookupAppLocalizations(const Locale('it'));
  });

  Future<List<BrewCsvRow>> rowsOf(Fixtures f) async {
    final db = f.db;
    final brews = BrewsRepository(
      db,
      DepletionService(LotsRepository(db), db, autoArchive: () => false),
    );
    final catalog = CatalogRepository(db);
    final coffeeItems = await catalog.itemsByOwner(CatalogLink.coffees);
    final flavors = await catalog.itemsByOwner(CatalogLink.ratings);
    return [
      for (final e in (await brews.watchDiary().first).reversed)
        BrewCsvRow(
          entry: e,
          coffeeItems: coffeeItems[e.coffee?.id] ?? const [],
          flavors: flavors[e.brew.id] ?? const [],
        ),
    ];
  }

  Future<List<Map<String, String>>> csvOf(
    List<BrewCsvRow> rows,
    AppLocalizations l10n,
  ) async {
    final file = File('${createTestDir().path}/brews.csv');
    final sink = file.openWrite();
    await writeBrewsCsv(sink, rows, l10n);
    await sink.close();
    final bytes = file.readAsBytesSync();
    expect(bytes.take(3), [0xEF, 0xBB, 0xBF], reason: 'UTF-8 BOM');
    final table = parseCsv(file.readAsStringSync().replaceFirst(csvBom, ''));
    final header = table.first;
    return [
      for (final r in table.skip(1))
        {for (var i = 0; i < header.length; i++) header[i]: r[i]},
    ];
  }

  test('the columns are the spec keys in order', () {
    expect(
      [for (final c in brewCsvColumns) c.key],
      [
        'brewedAt', 'coffee', 'roaster', 'origin', 'process', 'roastLevel', //
        'variety', 'roastDate', 'method', 'recipe', 'grinder', 'grindSetting',
        'grindClicks',
        'grindRpm',
        'dose',
        'water',
        'yield',
        'ratio',
        'temperature',
        'totalTime',
        'bloomEnd', 'pours', 'brewNotes', 'overall', 'aroma', 'acidity', 'body',
        'sweetness', 'aftertaste', 'flavors', 'ratingNotes', 'brewId',
      ],
    );
  });

  test('every column has a header in both languages', () {
    for (final l10n in [en, it]) {
      for (final c in brewCsvColumns) {
        expect(l10n.csvColumn(c.key), isNotEmpty, reason: c.key);
      }
    }
    expect(en.csvColumn('dose'), 'Dose (g)');
    expect(it.csvColumn('dose'), 'Dose (g)');
    expect(en.csvColumn('method'), 'Method');
    expect(it.csvColumn('method'), 'Metodo');
  });

  test('headers follow the app language', () async {
    final f = Fixtures(createTestDb());
    expect((await csvOf([], en)), isEmpty);
    final file = File('${createTestDir().path}/h.csv');
    final sink = file.openWrite();
    await writeBrewsCsv(sink, await rowsOf(f), it);
    await sink.close();
    final header = parseCsv(file.readAsStringSync().replaceFirst(csvBom, ''))
        .first;
    expect(header.first, 'Preparato il');
    expect(header.length, brewCsvColumns.length);
  });

  test('a bag-less, unrated brew leaves the other cells empty', () async {
    final f = Fixtures(createTestDb());
    final id = await f.brew(
      null,
      18,
      beverage: 36,
      methodId: 'method:espresso',
      brewedAt: DateTime.utc(2026, 3, 1, 8, 5),
    );
    final row = (await csvOf(await rowsOf(f), en)).single;
    expect(row['Brew ID'], id);
    expect(row['Method'], 'Espresso');
    expect(row['Dose (g)'], '18');
    expect(row['Yield (g)'], '36');
    expect(row['Ratio'], '2');
    for (final key in [
      'Coffee', 'Roaster', 'Origin', 'Roast date', 'Overall', 'Aroma', //
      'Flavor notes', 'Rating notes', 'Pours (s)', 'Total time (s)',
      'Water (g)', 'Temperature (°C)', 'Recipe', 'Grinder',
    ]) {
      expect(row[key], '', reason: key);
    }
  });

  test('a full brew: coffee, bag, rating, flavors, pours, ratio', () async {
    final db = createTestDb();
    final f = Fixtures(db);
    final coffee = await f.coffee(name: 'Kivu', roaster: 'Roasty');
    await f.linkBuiltIn(coffee, CatalogKind.origin, 'ET');
    await f.linkBuiltIn(coffee, CatalogKind.variety, 'typica');
    await f.linkBuiltIn(coffee, CatalogKind.variety, 'bourbon');
    final lot = await f.lot(coffee, roastDate: DateTime.utc(2026, 2, 5));
    final grinder = await f.grinder(name: 'Niche');
    final recipe = await f.recipe('method:v60', name: 'Basic');
    final brew = await f.brew(
      lot,
      15,
      water: 250,
      tempC: 93,
      grinderId: grinder,
      recipeId: recipe,
      grindSetting: '14',
      grindClicks: 24.5,
      grindRpm: 1200,
      totalTimeMs: 185999,
      bloomEndMs: 40500,
      pourMarksMs: [70000, 110250],
      notes: 'Line one\nline, two',
    );
    await f.rating(
      brew,
      9,
      aroma: 8,
      flavors: ['cherry', 'berry'],
      notes: '- sweet',
    );
    final row = (await csvOf(await rowsOf(f), en)).single;
    expect(row['Coffee'], 'Kivu');
    expect(row['Roaster'], 'Roasty');
    expect(row['Origin'], 'Ethiopia');
    expect(row['Varieties'], 'Bourbon; Typica');
    expect(row['Roast date'], '2026-02-05');
    expect(row['Recipe'], 'Basic');
    expect(row['Grinder'], 'Niche');
    expect(row['Grind setting'], '14');
    expect(row['Clicks'], '24.5');
    expect(row['RPM'], '1200');
    expect(row['Dose (g)'], '15');
    expect(row['Water (g)'], '250');
    expect(row['Ratio'], '16.7');
    expect(row['Temperature (°C)'], '93');
    expect(row['Total time (s)'], '185');
    expect(row['Bloom end (s)'], '40');
    expect(row['Pours (s)'], '70; 110');
    expect(row['Brew notes'], 'Line one\nline, two');
    expect(row['Overall'], '9');
    expect(row['Aroma'], '8');
    expect(row['Acidity'], '');
    expect(row['Flavor notes'], 'Berry; Cherry');
    expect(row['Rating notes'], "'- sweet");
    final italian = (await csvOf(await rowsOf(f), it)).single;
    expect(italian['Origine'], 'Etiopia');
    expect(italian['Metodo'], 'V60');
  });

  test(
    'rows are written in the order given; text cells are formula safe',
    () async {
      final f = Fixtures(createTestDb());
      await f.coffee(name: '=HYPERLINK("x")');
      final lot = await f.lot(
        (await f.db.select(f.db.coffees).get()).single.id,
      );
      await f.brew(
        lot,
        15,
        brewedAt: DateTime.utc(2026, 3, 2),
        grindSetting: '@fine',
      );
      await f.brew(lot, 16, brewedAt: DateTime.utc(2026, 3, 1));
      final rows = await rowsOf(f);
      expect([for (final r in rows) r.entry.brew.doseGrams], [16, 15]);
      final out = await csvOf(rows, en);
      expect(out.map((r) => r['Dose (g)']), ['16', '15']);
      expect(out.last['Coffee'], '\'=HYPERLINK("x")');
      expect(out.last['Grind setting'], "'@fine");
    },
  );
}
