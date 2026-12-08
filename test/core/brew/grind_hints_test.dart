import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/brew/grind_hints.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late Fixtures fx;
  late String coffee;
  late String lot;
  late String grinder;

  setUp(() async {
    db = createTestDb();
    fx = Fixtures(db);
    coffee = await fx.coffee();
    lot = await fx.lot(coffee, weight: 5000);
    grinder = await fx.grinder();
  });

  Future<String> brew(
    String? setting, {
    int? score,
    int day = 1,
    double? clicks,
    String? grinderId,
    String? lotId,
  }) async {
    final id = await fx.brew(
      lotId ?? lot,
      18,
      grinderId: grinderId ?? grinder,
      grindSetting: setting,
      grindClicks: clicks,
      brewedAt: DateTime.utc(2026, 3, day),
    );
    if (score != null) await fx.rating(id, score);
    return id;
  }

  Future<List<GrindHint>> hints({String? exclude, int max = 4}) async {
    final repo = BrewsRepository(
      db,
      DepletionService(LotsRepository(db), db, autoArchive: () => false),
    );
    return grindHints(
      await repo.watchDiary().first,
      coffeeIds: {coffee},
      grinderId: grinder,
      excludeBrewId: exclude,
      max: max,
    );
  }

  test('groups by the stored triple and averages the rated brews', () async {
    await brew('15', score: 8, day: 1);
    await brew('15', score: 6, day: 2);
    await brew('15', day: 3);
    await brew(null, clicks: 20, day: 4);
    await brew(null, day: 5);
    final h = await hints();
    expect(h, hasLength(2));
    expect((h[0].setting, h[0].averageScore), ('15', 7.0));
    expect(h[0].lastAt, DateTime.utc(2026, 3, 3));
    expect((h[1].clicks, h[1].averageScore), (20, null));
  });

  test('best rated first, unrated by newest, at most max', () async {
    await brew('a', score: 6, day: 1);
    await brew('b', score: 9, day: 2);
    await brew('c', day: 3);
    await brew('d', day: 4);
    await brew('e', score: 6, day: 5);
    final h = await hints(max: 4);
    expect([for (final x in h) x.setting], ['b', 'e', 'a', 'd']);
  });

  test(
    'other coffee and other grinder are left out, and the edited brew',
    () async {
      final other = await fx.lot(await fx.coffee(name: 'Other'));
      await brew('x', lotId: other);
      await brew('y', grinderId: await fx.grinder(name: 'Second'));
      final edited = await brew('z', score: 9);
      await brew('w', score: 5);
      expect([for (final x in await hints()) x.setting], ['z', 'w']);
      expect([for (final x in await hints(exclude: edited)) x.setting], ['w']);
    },
  );

  test(
    'a blend only hints from brews of the same set of coffees (BL22)',
    () async {
      final other = await fx.lot(await fx.coffee(name: 'Other'));
      Future<void> blend(String setting, List<String> lots) async => fx.brew(
        null,
        18,
        grinderId: grinder,
        grindSetting: setting,
        brewedAt: DateTime.utc(2026, 3, 1),
        parts: [for (final l in lots) (lotId: l, grams: 9)],
      );
      await brew('single');
      await blend('mix', [lot, other]);
      await blend('mix-reversed', [other, lot]);
      await blend('trio', [lot, other, await fx.lot(await fx.coffee())]);

      final repo = BrewsRepository(
        db,
        DepletionService(LotsRepository(db), db, autoArchive: () => false),
      );
      final diary = await repo.watchDiary().first;
      Set<String?> settings(Set<String> coffees) => {
        for (final h in grindHints(
          diary,
          coffeeIds: coffees,
          grinderId: grinder,
        ))
          h.setting,
      };
      final otherCoffee = (await fx.readLot(other)).coffeeId;
      expect(settings({coffee}), {'single'});
      expect(settings({coffee, otherCoffee}), {'mix', 'mix-reversed'});
      expect(settings({}), isEmpty);
    },
  );
}
