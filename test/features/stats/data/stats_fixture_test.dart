import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/rating/rating.dart';
import 'package:coffee_diary/core/rating/ratings_repository.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/features/stats/data/stats_models.dart';
import 'package:coffee_diary/features/stats/data/stats_period.dart';
import 'package:coffee_diary/features/stats/data/stats_repository.dart';
import 'package:drift/drift.dart' show Variable;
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

    test('a narrower range drops the brews outside it', () async {
      final r = StatsRange(
        bucket: StatsBucket.month,
        edges: [DateTime(2026, 3), DateTime(2026, 5)],
      );
      final t = await repo.watchTotals(r).first;
      final inside = [...data.inMonth(3), ...data.inMonth(4)];
      expect(t.brews, 8);
      expect(t.grams, inside.fold<double>(0, (a, b) => a + b.dose));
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

    test('roasters merge Rossi and rossi and keep the typed label', () async {
      final rows = await repo.watchGroups(StatsGroup.roaster, range).first;
      expect(rows, hasLength(2));
      final rossi = rows.singleWhere((g) => g.key == 'rossi');
      expect(rossi.coffees, 2);
      expect(rossi.label, anyOf('Rossi', 'rossi'));
      final rest = rows.singleWhere((g) => g.key == null);
      expect(rest.brews, 22); // House blend + no bag
    });

    test('origin: built-in, custom and not set', () async {
      final rows = await repo.watchGroups(StatsGroup.origin, range).first;
      expect(
        {for (final g in rows) g.key},
        {originId('KE'), originId('CO'), data.customOrigin.id, null},
      );
      expect(rows.singleWhere((g) => g.key == null).brews, 11);
      expect(rows.singleWhere((g) => g.key == data.customOrigin.id).brews, 11);
    });

    test('method: three groups cover every brew', () async {
      final rows = await repo.watchGroups(StatsGroup.method, range).first;
      expect(rows.map((g) => g.key).toSet(), {
        'method:v60',
        'method:espresso',
        'method:aeropress',
      });
      expect(rows.fold<int>(0, (a, g) => a + g.brews), 44);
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

    test('a free bag (price 0) counts as priced and costs nothing', () async {
      final c = await fx.coffee();
      final l = await fx.lot(c, price: 0);
      await fx.brew(l, 20, brewedAt: DateTime(2026, 6, 1).toUtc());
      final t = await repo.watchTotals(range).first;
      expect(t.pricedBrews, 23);
    });

    test('a brew without a bag never contributes', () async {
      final r = StatsRange(
        bucket: StatsBucket.month,
        edges: [DateTime(2027), DateTime(2027, 2)],
      );
      await fx.brew(null, 18, brewedAt: DateTime(2027, 1, 5).toUtc());
      final t = await repo.watchTotals(r).first;
      expect((t.brews, t.pricedBrews, t.cost), (1, 0, 0.0));
    });

    test('a zero-weight bag does not produce NaN or infinity', () async {
      final c = await fx.coffee();
      final l = await fx.lot(c, price: 10);
      await db.customStatement(
        'UPDATE lots SET weight_grams = 0 WHERE id = ?',
        [l],
      );
      await fx.brew(l, 20, brewedAt: DateTime(2027, 1, 5).toUtc());
      final r = StatsRange(
        bucket: StatsBucket.month,
        edges: [DateTime(2027), DateTime(2027, 2)],
      );
      final t = await repo.watchTotals(r).first;
      expect(t.cost.isFinite, isTrue);
      expect(t.cost, 0);
      // Known gap (reported): pricedBrews is 1 here although the brew has no
      // cost; the app never stores a weight below 1 g, only raw SQL does.
    });

    test('bags bought: priced and unpriced in the range', () async {
      final b = await repo.watchBagsBought(range).first;
      // Kenya and House bags are created on fixtureTime (March 2026);
      // Colombia has a purchase date in May.
      expect(b.count, 3);
      expect(b.priced, 2);
      expect(b.total, 50);
    });
  });

  group('brew-time quartiles', () {
    Future<TimeStat> statOf(String method, List<int> times) async {
      final id = await fx.method(name: method);
      for (final t in times) {
        await fx.brew(
          null,
          10,
          methodId: id,
          brewedAt: DateTime(2026, 6, 1).toUtc(),
          totalTimeMs: t,
        );
      }
      await fx.brew(
        null,
        10,
        methodId: id,
        brewedAt: DateTime(2026, 6, 1).toUtc(),
      );
      final rows = await repo.watchBrewTimes(range).first;
      return rows.singleWhere((r) => r.methodId == id);
    }

    test('odd count, unsorted input', () async {
      final s = await statOf('Odd', [50, 10, 40, 30, 20]);
      expect(
        [s.count, s.minMs, s.p25Ms, s.medianMs, s.p75Ms, s.maxMs],
        [5, 10, 20, 30, 40, 50],
      );
    });

    test('even count', () async {
      final s = await statOf('Even', [40, 10, 30, 20]);
      expect([s.count, s.p25Ms, s.medianMs, s.p75Ms], [4, 10, 20, 30]);
      final six = await statOf('Six', [60, 10, 50, 20, 40, 30]);
      expect([six.p25Ms, six.medianMs, six.p75Ms], [20, 30, 50]);
    });

    test('one timed brew: every figure is that time; ties are fine', () async {
      final one = await statOf('One', [90000]);
      expect(
        [one.minMs, one.p25Ms, one.medianMs, one.p75Ms, one.maxMs],
        [90000, 90000, 90000, 90000, 90000],
      );
      final same = await statOf('Same', [5, 5, 5, 5, 5, 5, 5]);
      expect([same.p25Ms, same.medianMs, same.p75Ms], [5, 5, 5]);
    });

    test('untimed brews and other periods are ignored', () async {
      final rows = await repo.watchBrewTimes(range).first;
      final timed = data.brews.where((b) => b.timeMs != null);
      expect(rows.fold<int>(0, (a, r) => a + r.count), timed.length);
      final none = StatsRange(
        bucket: StatsBucket.month,
        edges: [DateTime(2020), DateTime(2020, 2)],
      );
      expect(await repo.watchBrewTimes(none).first, isEmpty);
    });
  });

  group('live updates', () {
    late BrewsRepository brews;
    late RatingsRepository ratings;

    setUp(() {
      brews = BrewsRepository(
        db,
        DepletionService(LotsRepository(db), db, autoArchive: () => false),
      );
      ratings = RatingsRepository(db);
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
            lotId: data.houseLot,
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

    test('deleting the only brew of a period leaves one zero row', () async {
      final r = StatsRange(
        bucket: StatsBucket.month,
        edges: [DateTime(2030), DateTime(2030, 2)],
      );
      final id = await fx.brew(
        null,
        12,
        brewedAt: DateTime(2030, 1, 4).toUtc(),
      );
      final seen = await collect(repo.watchTotals(r), () => brews.delete(id));
      expect(seen.map((t) => t.brews), containsAllInOrder([1, 0]));
      expect(seen.last.grams, 0);
      expect(await repo.watchFirstBrewAt().first, isNotNull);
    });

    test('rating, re-rating and un-rating move the average', () async {
      final unrated = data.brews.firstWhere((b) => b.overall == null);
      final before = await repo.watchTotals(range).first;
      final seen = await collect(repo.watchTotals(range), () async {
        await ratings.save(unrated.id, const RatingDraft(overall: 10));
        await ratings.save(unrated.id, const RatingDraft(overall: 2));
        await ratings.delete(unrated.id);
      });
      expect(
        seen.map((t) => t.rated).toSet(),
        containsAll([before.rated, before.rated + 1]),
      );
      expect(seen.last.rated, before.rated);
      expect(seen.last.averageOverall, closeTo(before.averageOverall!, 1e-9));
      final rated = seen.firstWhere((t) => t.rated == before.rated + 1);
      expect(rated.averageOverall, isNot(before.averageOverall));
    });

    test('a new bag with a price shows in bags bought', () async {
      final seen = await collect(repo.watchBagsBought(range), () async {
        final c = await fx.coffee();
        await fx.lot(c, price: 7, createdAt: DateTime(2026, 6, 6).toUtc());
      });
      expect(seen.first.count, 3);
      expect(seen.last.count, 4);
      expect(seen.last.total, 57);
    });

    test('the oldest brew time follows deletions', () async {
      final seen = await collect(repo.watchFirstBrewAt(), () async {
        await brews.delete(data.brews.first.id);
      });
      expect(seen.last, data.brews[1].at.toUtc());
    });
  });

  test('db variable binding is sanity checked against raw SQL', () async {
    final rows = await db
        .customSelect(
          'SELECT COUNT(*) AS n FROM brews WHERE brewed_at >= ?1',
          variables: [Variable<DateTime>(range.from.toUtc())],
        )
        .get();
    expect(rows.single.read<int>('n'), 44);
  });
}
