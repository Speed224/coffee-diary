import 'dart:io';

import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/brew/pour_interval.dart';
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
    final origins = await db.select(db.coffeeOrigins).get();
    return [
      for (final e in (await brews.watchDiary().first).reversed)
        BrewCsvRow(
          entry: e,
          coffeeItems: [for (final id in e.coffeeIds) ...?coffeeItems[id]],
          origins: [
            for (final o in origins)
              if (e.coffeeIds.contains(o.coffeeId)) o,
          ],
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
        'brewedAt', 'coffee', 'roaster', 'coffeeGrams', 'origin', 'species', //
        'process',
        'roastLevel', 'variety',
        'altitudeMin',
        'altitudeMax',
        'roastDate',
        'method',
        'recipe',
        'grinder',
        'grindSetting',
        'grindClicks',
        'grindRpm',
        'brewWater',
        'dose',
        'water',
        'yield',
        'tdsPercent',
        'extractionYield',
        'ratio',
        'temperature',
        'totalTime',
        'bloomPourEnd',
        'bloomPourGrams',
        'bloomEnd',
        'pours',
        'drawdown',
        'brewNotes',
        'quickTaste',
        'overall',
        'aroma',
        'acidity',
        'body',
        'sweetness', 'aftertaste', 'flavors', 'ratingNotes', 'brewId',
      ],
    );
  });

  test('a full brew: coffee, bag, rating, flavors, pours, ratio', () async {
    final db = createTestDb();
    final f = Fixtures(db);
    final coffee = await f.coffee(
      name: 'Kivu',
      roaster: 'Roasty',
      altitudeMinM: 1800,
      altitudeMaxM: 2100,
    );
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
      bloomPourEndMs: 12000,
      bloomEndMs: 40500,
      bloomPourGrams: 40.5,
      pours: const [PourInterval(45000, 65500, 100), PourInterval(75000)],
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
    expect(row['Altitude min (m)'], '1800');
    expect(row['Altitude max (m)'], '2100');
    expect(row['Roast date'], '2026-02-05');
    expect(row['Recipe'], 'Basic');
    expect(row['Grinder'], 'Niche');
    expect(row['Grind setting'], '14');
    expect(row['Clicks'], '24.5');
    expect(row['RPM'], '1200');
    expect(row['Dose (g)'], '15');
    expect(row['Water (g)'], '250');
    expect(row['Ratio'], '16.7');
    expect(row['Water temperature (°C)'], '93');
    expect(row['Total time (s)'], '185');
    expect(row['Blooming end (s)'], '40');
    expect(row['Blooming water end (s)'], '12');
    expect(row['Blooming water (g)'], '40.5');
    expect(row['Pours'], '0:45–1:05 · 100 g; 1:15');
    // The last pour's end is unknown: no drawdown.
    expect(row['Drawdown (s)'], '');
    expect(row['Brew notes'], 'Line one\nline, two');
    expect(row['Overall'], '9');
    expect(row['Aroma'], '8');
    expect(row['Acidity'], '');
    expect(row['Flavor notes'], 'Berry; Cherry');
    expect(row['Rating notes'], "'- sweet");
    final italian = (await csvOf(await rowsOf(f), it)).single;
    expect(italian['Origine'], 'Etiopia');
    expect(italian['Metodo'], 'V60');
    // Italian UI is fully Italian: drawdown = Percolazione (R9).
    expect(italian.keys, contains('Percolazione (s)'));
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
