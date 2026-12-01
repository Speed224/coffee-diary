// Builds the demo backup attached to every release (m11 section 4.3).
//
//   DEMO_OUT=build/demo/coffee-diary-demo.zip \
//     flutter test test/tool/demo_data_test.dart
//
// The file comes from the real backup writer, so it follows every schema
// change. The test imports it into an empty database and compares counts.
// Import the ZIP in Settings > Backup & export (replace mode).
import 'dart:io';
import 'dart:math';

import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/export_tables.dart';
import 'package:coffee_diary/core/export/importer.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fixtures.dart';
import '../helpers/temp_dir.dart';
import '../helpers/test_db.dart';
import '../helpers/transfer.dart';

/// The last day of the demo data (fixed, so the file is reproducible).
final DateTime _end = DateTime.utc(2026, 12, 1, 18);

const _origins = ['ET', 'CO', 'BR', 'KE', 'GT', 'RW', 'PE', 'CR', 'ID', 'HN'];
const _processes = ['washed', 'natural', 'honey', 'anaerobic'];
const _varieties = ['bourbon', 'gesha', 'sl28', 'caturra', 'typica', 'sidra'];
const _flavors = [
  'blueberry', 'cherry', 'peach', 'orange', 'lemon', 'apple', 'mango', //
  'bergamot', 'grapefruit', 'plum',
];
const _roasters = ['Terra Alta', 'Fornace', 'Nord Roasters', 'Casa Moka'];

Future<void> _seed(AppDatabase db) async {
  final rnd = Random(42);
  final fx = Fixtures(db);
  final catalog = CatalogRepository(db);

  // 12 coffees: 10 built-in origins plus 1 custom (the 12th reuses one).
  final custom = await catalog.createCustom(CatalogKind.origin, 'Hawaii');
  final coffees = <String>[];
  for (var i = 0; i < 12; i++) {
    final id = await fx.coffee(
      name: 'Demo coffee ${i + 1}',
      roaster: _roasters[i % _roasters.length],
      createdAt: _end.subtract(Duration(days: 200 - i * 10)),
    );
    coffees.add(id);
    if (i == 10) {
      await fx.link(id, custom.id);
    } else {
      await fx.linkBuiltIn(id, CatalogKind.origin, _origins[i % 10]);
    }
    await fx.linkBuiltIn(id, CatalogKind.process, _processes[i % 4]);
    await fx.linkBuiltIn(id, CatalogKind.variety, _varieties[i % 6]);
    if (i.isEven) {
      await fx.linkBuiltIn(id, CatalogKind.variety, _varieties[(i + 1) % 6]);
    }
    await fx.linkBuiltIn(id, CatalogKind.roastLevel, 'medium');
  }

  // 16 bags; every fourth is finished.
  final lots = <String>[];
  for (var i = 0; i < 16; i++) {
    final roast = _end.subtract(Duration(days: 180 - i * 11));
    lots.add(
      await fx.lot(
        coffees[i % coffees.length],
        weight: 250 + (i % 3) * 250,
        archived: i % 4 == 3,
        threshold: 40,
        roastDate: roast,
        price: 11.0 + i % 7,
        purchaseDate: roast.add(const Duration(days: 3)),
        createdAt: roast.add(const Duration(days: 3)),
      ),
    );
  }

  final grinders = [
    await fx.grinder(
      name: 'Hand grinder',
      clickMin: 0,
      clickMax: 40,
      clickStep: 1,
    ),
    await fx.grinder(
      name: 'Electric grinder',
      clickMin: 1,
      clickMax: 30,
      clickStep: 0.5,
    ),
    await fx.grinder(name: 'Old grinder', archived: true),
  ];

  const methods = [
    'method:v60',
    'method:espresso',
    'method:aeropress',
    'method:chemex',
    'method:frenchPress',
    'method:moka',
  ];
  final v60Recipe = await fx.recipe(
    'method:v60',
    name: 'Morning V60',
    dose: 15,
    water: 250,
    tempC: 93,
    grinderId: grinders[0],
    grindClicks: 22,
  );
  await fx.recipe(
    'method:espresso',
    name: 'House espresso',
    dose: 18,
    beverage: 36,
    tempC: 93,
    grinderId: grinders[1],
    grindClicks: 6,
  );

  // About 200 brews over the 6 months before the end date.
  final brews = <String>[];
  const span = 183 * 24 * 60;
  for (var i = 0; i < 200; i++) {
    final at = _end.subtract(Duration(minutes: span * (199 - i) ~/ 199));
    final m = methods[rnd.nextInt(methods.length)];
    final espresso = m == 'method:espresso';
    final dose = espresso ? 18.0 : 14.0 + rnd.nextInt(8);
    final lot = lots[rnd.nextInt(lots.length)];
    brews.add(
      await fx.brew(
        lot,
        dose,
        methodId: m,
        recipeId: m == 'method:v60' && i % 3 == 0 ? v60Recipe : null,
        grinderId: grinders[rnd.nextInt(2)],
        water: espresso ? null : dose * 16,
        beverage: espresso ? dose * 2 : null,
        tempC: 90 + rnd.nextInt(7),
        grindClicks: 5.0 + rnd.nextInt(25),
        totalTimeMs: 25000 + rnd.nextInt(180000),
        notes: i % 10 == 0 ? 'Demo note ${i ~/ 10}' : null,
        brewedAt: at,
        createdAt: at,
      ),
    );
  }

  // About 150 ratings with flavor notes.
  for (var i = 0; i < brews.length; i++) {
    if (i % 4 == 3) continue;
    await fx.rating(
      brews[i],
      5 + rnd.nextInt(5),
      aroma: 5 + rnd.nextInt(5),
      acidity: 5 + rnd.nextInt(5),
      body: 5 + rnd.nextInt(5),
      flavors: {
        _flavors[rnd.nextInt(_flavors.length)],
        _flavors[rnd.nextInt(_flavors.length)],
      }.toList(),
    );
  }
}

Future<Map<String, int>> _counts(AppDatabase db) async => {
  for (final t in exportTables)
    t.key: (await db.select(t.table(db)).get()).length,
};

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  test(
    'the demo backup imports into an empty database with the same counts',
    () async {
      final source = createTestDb();
      await _seed(source);
      final zip = await TestTransfer(
        source,
        now: () => _end,
      ).transfer.buildBackup(dir: createTestDir());

      final out = Platform.environment['DEMO_OUT'];
      if (out != null) {
        File(out).parent.createSync(recursive: true);
        zip.copySync(out);
      }

      final target = createTestDb();
      final t = TestTransfer(target);
      final plan = await t.transfer.readImport(zip);
      await t.transfer.applyImport(plan, ImportMode.replace);

      final counts = await _counts(source);
      expect(counts['coffees'], 12);
      expect(counts['lots'], 16);
      expect(counts['brews'], 200);
      expect(await _counts(target), counts);
    },
  );
}
