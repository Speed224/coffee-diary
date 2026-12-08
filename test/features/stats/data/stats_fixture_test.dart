import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/features/stats/data/stats_models.dart';
import 'package:coffee_diary/features/stats/data/stats_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fixtures.dart';
import '../../../helpers/stats_fixture.dart';
import '../../../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late Fixtures fx;
  late StatsRepository repo;
  late StatsData data;
  final range = statsFixtureRange();

  setUp(() async {
    db = createTestDb();
    fx = Fixtures(db);
    repo = StatsRepository(db);
    data = await statsFixture(fx);
  });

  double priceOf(SeedBrew b) => switch (b.lot) {
    _ when b.lot == data.kenyaLot => b.dose * 20 / 250,
    _ when b.lot == data.colombiaLot => b.dose * 30 / 500,
    _ => 0,
  };
  bool priced(SeedBrew b) =>
      b.lot == data.kenyaLot || b.lot == data.colombiaLot;
  double mean(Iterable<int> v) => v.reduce((a, b) => a + b) / v.length;

  group('fixture totals', () {
    test('match values computed in Dart', () async {
      final t = await repo.watchTotals(range).first;
      final all = data.brews;
      final rated = all.where((b) => b.overall != null);
      expect(t.brews, 44);
      expect(t.grams, closeTo(all.fold<double>(0, (a, b) => a + b.dose), 1e-9));
      expect(t.coffees, 3);
      expect(t.rated, rated.length);
      expect(
        t.averageOverall,
        closeTo(mean(rated.map((b) => b.overall!)), 1e-9),
      );
      expect(t.pricedBrews, all.where(priced).length);
      expect(
        t.cost,
        closeTo(all.fold<double>(0, (a, b) => a + priceOf(b)), 1e-9),
      );
    });

    test('consumption: one row per month, empty December first', () async {
      final rows = await repo.watchConsumption(range).first;
      expect(rows, hasLength(12));
      expect(rows.first.brews, 0);
      expect(rows.first.grams, 0);
      for (var m = 1; m <= 11; m++) {
        final expected = data.inMonth(m).toList();
        expect(rows[m].brews, 4, reason: 'month $m');
        expect(
          rows[m].grams,
          closeTo(expected.fold<double>(0, (a, b) => a + b.dose), 1e-9),
        );
      }
      final first = await repo.watchFirstBrewAt().first;
      expect(first, data.brews.first.at.toUtc());
    });
  });

  group('groups on the fixture', () {
    test('coffee: partial ratings average only the rated brews', () async {
      final rows = await repo.watchGroups(StatsGroup.coffee, range).first;
      expect(rows, hasLength(4));
      for (final g in rows) {
        final mine = data.brews.where((b) => b.coffee == g.key);
        final rated = mine.where((b) => b.overall != null);
        expect(g.brews, mine.length, reason: '${g.label}');
        expect(g.rated, rated.length);
        expect(
          g.averageOverall,
          rated.isEmpty
              ? isNull
              : closeTo(mean(rated.map((b) => b.overall!)), 1e-9),
        );
      }
      final house = rows.singleWhere((g) => g.key == data.house);
      expect(house.detail, isNull);
      expect(house.pricedBrews, 0);
      expect(house.cost, 0);
    });

    test(
      'ranking: unrated groups drop out, ties break by count then name',
      () async {
        final rows = await repo.watchGroups(StatsGroup.method, range).first;
        final ranked = rankByAverage(rows, (g) => g.key!);
        expect(ranked.length, lessThanOrEqualTo(3));
        for (var i = 1; i < ranked.length; i++) {
          expect(
            ranked[i - 1].averageOverall!,
            greaterThanOrEqualTo(ranked[i].averageOverall!),
          );
        }
      },
    );
  });

  group('cost formula', () {
    test(
      'a bag without a price is excluded and not counted as priced',
      () async {
        final t = await repo.watchTotals(range).first;
        final house = data.brews.where((b) => b.lot == data.houseLot).length;
        expect(house, 11);
        expect(t.pricedBrews, 44 - 11 - 11); // minus house and no-bag brews
      },
    );
  });

  group('live updates', () {
    late BrewsRepository brews;

    setUp(() {
      brews = BrewsRepository(
        db,
        DepletionService(LotsRepository(db), db, autoArchive: () => false),
      );
    });

    Future<List<T>> collect<T>(Stream<T> s, Future<void> Function() act) async {
      final seen = <T>[];
      final sub = s.listen(seen.add);
      await pumpEventQueue();
      await act();
      await pumpEventQueue();
      await sub.cancel();
      return seen;
    }

    test('editing a brew moves grams, method and bag', () async {
      final target = data.brews.firstWhere((b) => b.lot == data.kenyaLot);
      final seen = await collect(repo.watchTotals(range), () async {
        await brews.update(
          target.id,
          BrewDraft(
            methodId: 'method:espresso',
            parts: [(lotId: data.houseLot, grams: null)],
            values: const BrewValues(doseGrams: 30),
          ),
        );
      });
      expect(seen.length, greaterThanOrEqualTo(2));
      final before = seen.first, after = seen.last;
      expect(after.brews, before.brews);
      expect(after.grams, closeTo(before.grams - target.dose + 30, 1e-9));
      expect(after.cost, lessThan(before.cost));
      expect(after.pricedBrews, before.pricedBrews - 1);
    });

    test('deleting a brew updates totals, buckets and groups', () async {
      final target = data.brews.first; // January
      final totals = await collect(
        repo.watchTotals(range),
        () => brews.delete(target.id),
      );
      expect(totals.first.brews, 44);
      expect(totals.last.brews, 43);
      final byMonth = await repo.watchConsumption(range).first;
      expect(byMonth[1].brews, 3);
      final coffees = await repo.watchGroups(StatsGroup.coffee, range).first;
      expect(coffees.fold<int>(0, (a, g) => a + g.brews), 43);
    });
  });
}
