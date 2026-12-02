import 'package:coffee_diary/core/brew/brew_defaults.dart';
import 'package:coffee_diary/core/db/app_database.dart';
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
}
