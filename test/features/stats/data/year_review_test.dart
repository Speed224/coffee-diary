import 'package:coffee_diary/core/db/database_provider.dart';
import 'package:coffee_diary/features/stats/data/stats_models.dart';
import 'package:coffee_diary/features/stats/data/stats_period.dart';
import 'package:coffee_diary/features/stats/data/stats_providers.dart';
import 'package:coffee_diary/features/stats/data/stats_repository.dart';
import 'package:coffee_diary/features/stats/data/year_review.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fixtures.dart';
import '../../../helpers/stats_fixture.dart';
import '../../../helpers/test_db.dart';

void main() {
  test('lastReviewYear: last year, the current one in December', () {
    expect(lastReviewYear(DateTime(2026, 11, 30)), 2025);
    expect(lastReviewYear(DateTime(2026, 12)), 2026);
  });

  test('years with brews only: no gap years, newest first (BT28)', () async {
    final db = createTestDb();
    final fx = Fixtures(db);
    final lot = await fx.lot(await fx.coffee(name: 'One'), weight: 500);
    await fx.brew(lot, 18, brewedAt: DateTime(2023, 5, 5).toUtc());
    await fx.brew(lot, 18, brewedAt: DateTime(2025, 12, 31, 23).toUtc());
    final repo = StatsRepository(db);
    expect(await repo.watchYearsWithBrews(2026).first, [2025, 2023]);
    expect(await repo.watchYearsWithBrews(2024).first, [2023]);
  });

  // The years are local calendar years: run under TZ=Europe/Rome and
  // TZ=America/Los_Angeles (CI), where a UTC reading would be off by one.
  test('years with brews near New Year follow the local zone', () async {
    final instants = [
      DateTime(2026, 1, 1, 0, 30).toUtc(), // 00:30 on 1 Jan, Rome
      DateTime.utc(2026, 1, 1, 4), // 20:00 on 31 Dec in Los Angeles
      DateTime(2025, 12, 31, 23, 30).toUtc(),
    ];
    for (final at in instants) {
      final db = createTestDb();
      final fx = Fixtures(db);
      final lot = await fx.lot(await fx.coffee(name: 'One'), weight: 500);
      await fx.brew(lot, 18, brewedAt: at);
      expect(await StatsRepository(db).watchYearsWithBrews(2026).first, [
        at.toLocal().year,
      ], reason: '$at');
    }
  });

  test('yearRange: twelve local months of the year', () {
    final r = yearRange(2026);
    expect(r.bucket, StatsBucket.month);
    expect(r.length, 12);
    expect(r.from, DateTime(2026));
    expect(r.to, DateTime(2027));
    expect(r.edges[2], DateTime(2026, 3));
  });

  test('YearReview equals the Stats rows of the same year', () async {
    final db = createTestDb();
    final data = await statsFixture(Fixtures(db));
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    final sub = container.listen(yearReviewProvider(2026), (_, _) {});
    addTearDown(sub.close);
    while (!container.read(yearReviewProvider(2026)).hasValue) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final review = container.read(yearReviewProvider(2026)).requireValue;

    final repo = StatsRepository(db);
    final totals = await repo.watchTotals(yearRange(2026)).first;
    expect(review.totals.brews, totals.brews);
    expect(review.totals.brews, data.brews.length);
    expect(review.totals.grams, totals.grams);
    expect(review.totals.coffees, totals.coffees);
    expect(review.totals.averageOverall, totals.averageOverall);
    // Same cost rule as the Stats cost card.
    expect(review.cost.total, CupCost.of(totals).total);
    expect(review.cost.average, CupCost.of(totals).average);
    expect(review.cost.average, isNotNull);

    expect(review.months, [for (var m = 1; m <= 12; m++) m <= 11 ? 4 : 0]);
    // Two built-in origins and the custom one; one roaster ("Rossi"/"rossi").
    expect(review.origins, hasLength(3));
    expect(review.roasters, 1);
    final perMethod = <String, int>{};
    for (final b in data.brews) {
      perMethod.update(b.method, (n) => n + 1, ifAbsent: () => 1);
    }
    final most = perMethod.values.reduce((a, b) => a > b ? a : b);
    expect(review.topMethod!.brews, most);
    expect(review.topMethodPercent, (most * 100 / totals.brews).round());
    expect(review.bestCoffee, isNotNull);
    expect(review.bestCoffee!.rated, greaterThanOrEqualTo(2));
  });

  test('best coffee needs two rated brews; nothing is invented', () async {
    final db = createTestDb();
    final fx = Fixtures(db);
    final lot = await fx.lot(await fx.coffee(name: 'One'), weight: 250);
    final b = await fx.brew(lot, 18, brewedAt: DateTime(2025, 5, 5).toUtc());
    await fx.rating(b, 9);
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    final sub = container.listen(yearReviewProvider(2025), (_, _) {});
    addTearDown(sub.close);
    while (!container.read(yearReviewProvider(2025)).hasValue) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final review = container.read(yearReviewProvider(2025)).requireValue;
    expect(review.bestCoffee, isNull);
    expect(review.topCoffee!.label, 'One');
    expect(review.cost.average, isNull); // no price on the bag
    expect(review.origins, isEmpty);
  });
}
