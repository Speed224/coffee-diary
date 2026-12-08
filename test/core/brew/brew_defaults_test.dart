import 'package:coffee_diary/core/brew/brew_defaults.dart';
import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/core/stock/stock_math.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late Fixtures fx;

  setUp(() {
    db = createTestDb();
    fx = Fixtures(db);
  });

  Future<List<BrewMethod>> methods() => db.select(db.brewMethods).get();
  Future<List<LotChoice>> choices() => LotsRepository(db).watchChoices().first;

  test('the first method that is not archived wins', () async {
    final all = await methods();
    expect(all.length, greaterThan(2));
    final sorted = [all[0].copyWith(archived: true), all[1], all[2]];
    final d = chooseBrewDefaults(
      sortedMethods: sorted,
      lastLotId: null,
      choices: const [],
      lastWaterId: null,
      waters: const [],
    );
    expect(d.methodId, all[1].id);
    expect(d.lotId, isNull);
  });

  test('the last bag is kept while it exists and is active', () async {
    final id = await fx.lot(await fx.coffee());
    final d = chooseBrewDefaults(
      sortedMethods: await methods(),
      lastLotId: id,
      choices: await choices(),
      lastWaterId: null,
      waters: const [],
    );
    expect(d.lotId, id);
  });

  test(
    'the last water is kept while it is active, dropped when archived',
    () async {
      final active = await fx.water(name: 'Aurora');
      final archived = await fx.water(name: 'Old', archived: true);
      final waters = await db.select(db.waters).get();
      final all = await methods();
      BrewDefaults pick(String? last) => chooseBrewDefaults(
        sortedMethods: all,
        lastLotId: null,
        choices: const [],
        lastWaterId: last,
        waters: waters,
      );
      expect(pick(active).waterId, active);
      expect(pick(archived).waterId, isNull);
      expect(pick('gone').waterId, isNull);
    },
  );

  group('brewAgainStart', () {
    Future<BrewEntry> entry(String id) async => (await BrewsRepository(
      db,
      DepletionService(LotsRepository(db), db, autoArchive: () => false),
    ).watch(id).first)!;

    Future<BrewAgainStart> start(String brewId) async => brewAgainStart(
      await entry(brewId),
      await choices(),
      await db.select(db.recipes).get(),
    );

    test(
      'copies the values and keeps an active bag with coffee left',
      () async {
        final lot = await fx.lot(await fx.coffee());
        final id = await fx.brew(
          lot,
          18,
          water: 300,
          grindSetting: '15',
          tds: 1.4,
          notes: 'sour',
        );
        final s = await start(id);
        expect(s.parts, [(lotId: lot, grams: 18.0)]);
        expect(s.bagSwitched, isFalse);
        expect((s.values.doseGrams, s.values.waterGrams), (18, 300));
        expect(s.values.grindSetting, '15');
      },
    );

    test('a finished bag gives way to the newest active bag', () async {
      final coffee = await fx.coffee();
      final old = await fx.lot(coffee, weight: 18);
      await fx.lot(coffee, roastDate: DateTime.utc(2026, 1, 1));
      final newest = await fx.lot(coffee, roastDate: DateTime.utc(2026, 2, 1));
      await fx.lot(coffee, roastDate: DateTime.utc(2026, 3, 1), archived: true);
      final id = await fx.brew(old, 18);
      final s = await start(id);
      expect(s.parts, [(lotId: newest, grams: 18.0)]);
      expect(s.bagSwitched, isTrue);
    });

    test('a blend is copied part by part: finished bags switch, parts landing '
        'on one bag merge (BL21)', () async {
      final x = await fx.coffee(name: 'X');
      final y = await fx.coffee(name: 'Y');
      final x1 = await fx.lot(x, weight: 10);
      final x2 = await fx.lot(x, weight: 5);
      final newest = await fx.lot(x, roastDate: DateTime.utc(2026, 2, 1));
      final yBag = await fx.lot(y);
      // Both X bags run out through the blend, so both give way.
      final merged = await fx.brew(
        null,
        15,
        parts: [(lotId: x1, grams: 10), (lotId: x2, grams: 5)],
      );
      final s = await start(merged);
      expect(s.parts, [(lotId: newest, grams: 15.0)]);
      expect(s.bagSwitched, isTrue);
      expect(s.values.doseGrams, 15);

      // An untouched bag stays, in order, with its own grams.
      final mixed = await fx.brew(
        null,
        15,
        parts: [(lotId: yBag, grams: 10), (lotId: newest, grams: 5)],
      );
      final m = await start(mixed);
      expect(m.parts, [
        (lotId: yBag, grams: 10.0),
        (lotId: newest, grams: 5.0),
      ]);
      expect(m.bagSwitched, isFalse);
    });

    test('no other bag with coffee keeps the old one, quietly', () async {
      final coffee = await fx.coffee();
      final old = await fx.lot(coffee, weight: 18);
      await fx.lot(coffee, weight: 10, archived: true);
      final id = await fx.brew(old, 18);
      final s = await start(id);
      expect(s.parts, [(lotId: old, grams: 18.0)]);
      expect(s.bagSwitched, isFalse);
    });

    test(
      'a brew without a bag stays without; a deleted recipe is dropped',
      () async {
        final id = await fx.brew(null, 18, recipeId: null);
        final s = await start(id);
        expect(s.parts, isEmpty);
        expect(s.recipeId, isNull);
        final recipe = await fx.recipe('method:v60');
        final withRecipe = await fx.brew(null, 18, recipeId: recipe);
        expect((await start(withRecipe)).recipeId, recipe);
        await (db.delete(db.recipes)..where((r) => r.id.equals(recipe))).go();
        expect((await start(withRecipe)).recipeId, isNull);
      },
    );
  });
}
