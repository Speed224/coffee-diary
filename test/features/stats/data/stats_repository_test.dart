import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/maintenance/maintenance_repository.dart';
import 'package:coffee_diary/core/stock/stock_math.dart';
import 'package:coffee_diary/features/stats/data/stats_models.dart';
import 'package:coffee_diary/features/stats/data/stats_period.dart';
import 'package:coffee_diary/features/stats/data/stats_repository.dart';
import 'package:drift/drift.dart'
    show
        ApplyInterceptor,
        QueryExecutor,
        QueryInterceptor,
        Value,
        Variable,
        driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fixtures.dart';
import '../../../helpers/stats_bulk.dart';
import '../../../helpers/test_db.dart';

void main() {
  final range = StatsRange(
    bucket: StatsBucket.month,
    edges: [DateTime(2026, 1), DateTime(2026, 2), DateTime(2026, 3)],
  );
  late AppDatabase db;
  late Fixtures fx;
  late StatsRepository repo;

  setUp(() {
    db = createTestDb();
    fx = Fixtures(db);
    repo = StatsRepository(db);
  });

  DateTime jan(int d) => DateTime(2026, 1, d, 9).toUtc();

  test('totals: bounds, rating average and cost over priced bags', () async {
    final c = await fx.coffee(name: 'A', roaster: 'Rossi');
    final priced = await fx.lot(c, weight: 200, price: 10);
    final free = await fx.lot(c, weight: 200);
    final b1 = await fx.brew(priced, 20, brewedAt: range.from.toUtc());
    final b2 = await fx.brew(free, 10, brewedAt: jan(5));
    await fx.brew(null, 5, brewedAt: jan(6));
    await fx.brew(priced, 99, brewedAt: range.to.toUtc()); // out
    await fx.rating(b1, 8);
    await fx.rating(b2, 7);
    final t = await repo.watchTotals(range).first;
    expect(t.brews, 3);
    expect(t.grams, 35);
    expect(t.coffees, 1);
    expect(t.rated, 2);
    expect(t.averageOverall, 7.5);
    expect(t.pricedBrews, 1);
    expect(t.cost, closeTo(1.0, 1e-9));
    // The brew detail's per-brew cost and the Stats sum agree (R9).
    expect(t.cost, closeTo(brewCost(20, 10, 200)!, 1e-9));
    final cup = CupCost.of(t);
    expect(cup.average, closeTo(1.0, 1e-9));
    expect(cup.total, closeTo(1.0, 1e-9));
    expect(cup.unpriced, 2);
    expect(await repo.watchFirstBrewAt().first, range.from.toUtc());
  });

  test('groups: coffee, roaster case, method, origin, null keys', () async {
    final a = await fx.coffee(name: 'A', roaster: 'Rossi');
    final b = await fx.coffee(name: 'B', roaster: 'rossi');
    final c = await fx.coffee(name: 'C');
    await fx.linkBuiltIn(a, CatalogKind.origin, 'ET');
    await fx.linkBuiltIn(b, CatalogKind.origin, 'ET');
    final la = await fx.lot(a);
    final lb = await fx.lot(b);
    final lc = await fx.lot(c);
    final b1 = await fx.brew(la, 10, brewedAt: jan(2));
    await fx.brew(la, 10, brewedAt: jan(3));
    final b3 = await fx.brew(lb, 10, brewedAt: jan(4), methodId: 'method:v60');
    await fx.brew(lc, 10, brewedAt: jan(5));
    await fx.brew(null, 10, brewedAt: jan(6));
    await fx.rating(b1, 9);
    await fx.rating(b3, 6);

    final coffee = await repo.watchGroups(StatsGroup.coffee, range).first;
    expect(coffee, hasLength(4));
    final byKey = {for (final g in coffee) g.key: g};
    expect(byKey[a]!.brews, 2);
    expect(byKey[a]!.coffees, 1);
    expect(byKey[a]!.label, 'A');
    expect(byKey[a]!.detail, 'Rossi');
    expect(byKey[null]!.brews, 1);

    final roaster = await repo.watchGroups(StatsGroup.roaster, range).first;
    final rossi = roaster.singleWhere((g) => g.key == 'rossi');
    expect(rossi.brews, 3);
    expect(rossi.coffees, 2);
    expect(rossi.rated, 2);
    expect(rossi.averageOverall, 7.5);
    expect(roaster.singleWhere((g) => g.key == null).brews, 2);

    final method = await repo.watchGroups(StatsGroup.method, range).first;
    expect(method.single.key, 'method:v60');
    expect(method.single.brews, 5);

    final origin = await repo.watchGroups(StatsGroup.origin, range).first;
    final et = origin.singleWhere((g) => g.key == 'origin:ET');
    expect(et.brews, 3);
    expect(et.coffees, 2);
    expect(origin.singleWhere((g) => g.key == null).brews, 2);

    final only = await repo
        .watchGroups(
          StatsGroup.coffee,
          range,
          filter: const StatsFilter(originId: 'origin:ET'),
        )
        .first;
    expect(only.map((g) => g.key).toSet(), {a, b});

    // Filters combine: roaster (any case) and process.
    await fx.linkBuiltIn(a, CatalogKind.process, 'washed');
    await fx.linkBuiltIn(c, CatalogKind.process, 'washed');
    final narrowed = await repo
        .watchGroups(
          StatsGroup.coffee,
          range,
          filter: const StatsFilter(
            roaster: 'rossi',
            processId: 'process:washed',
            methodId: 'method:v60',
          ),
        )
        .first;
    expect(narrowed.map((g) => g.key).toSet(), {a});

    // Every query takes the same filter.
    const v60Rossi = StatsFilter(methodId: 'method:v60', roaster: 'rossi');
    final totals = await repo.watchTotals(range, filter: v60Rossi).first;
    final buckets = await repo.watchConsumption(range, filter: v60Rossi).first;
    expect(buckets.map((b) => b.brews).reduce((x, y) => x + y), totals.brews);
    final bags = await repo
        .watchBagsBought(range, filter: const StatsFilter(roaster: 'nobody'))
        .first;
    expect(bags.count, 0);
  });

  test('origin group: bag share x origin share; counts stay whole '
      '(RB14-RB16)', () async {
    // A 70/30 Brasile-Etiopia roaster blend and a single-origin Etiopia.
    final house = await fx.coffee(name: 'House');
    await fx.origin(house, percent: 70);
    await fx.origin(house, position: 1);
    final byPosition = {
      for (final o in await db.select(db.coffeeOrigins).get()) o.position: o.id,
    };
    await db
        .into(db.coffeeOriginItems)
        .insert(
          CoffeeOriginItemsCompanion.insert(
            originId: byPosition[0]!,
            itemId: 'origin:BR',
          ),
        );
    await db
        .into(db.coffeeOriginItems)
        .insert(
          CoffeeOriginItemsCompanion.insert(
            originId: byPosition[1]!,
            itemId: 'origin:ET',
          ),
        );
    final single = await fx.coffee(name: 'Single');
    await fx.linkBuiltIn(single, CatalogKind.origin, 'ET');
    final lh = await fx.lot(house);
    final ls = await fx.lot(single);
    final brew = await fx.brew(
      null,
      15,
      brewedAt: jan(2),
      parts: [(lotId: lh, grams: 10), (lotId: ls, grams: 5)],
    );
    await fx.rating(brew, 8);

    final groups = {
      for (final g in await repo.watchGroups(StatsGroup.origin, range).first)
        g.key: g,
    };
    expect(groups.keys.toSet(), {'origin:BR', 'origin:ET'});
    expect(groups['origin:BR']!.grams, closeTo(7, 1e-9));
    expect(groups['origin:ET']!.grams, closeTo(8, 1e-9));
    // One brew counts once in every country it touched.
    expect((groups['origin:BR']!.brews, groups['origin:ET']!.brews), (1, 1));
    expect(groups['origin:ET']!.coffees, 2);
    expect(groups['origin:BR']!.coffees, 1);

    // Filter Origin = Etiopia keeps the brew, and the blend coffee whole.
    final filtered = await repo
        .watchTotals(range, filter: const StatsFilter(originId: 'origin:ET'))
        .first;
    expect(filtered.brews, 1);
  });

  test('a blend counts each coffee its grams, whole brews, share-weighted '
      'average, priced only when every bag is (BL15-BL18)', () async {
    final et = await fx.coffee(name: 'Etiopia');
    final br = await fx.coffee(name: 'Brasile');
    await fx.linkBuiltIn(et, CatalogKind.origin, 'ET');
    await fx.linkBuiltIn(br, CatalogKind.origin, 'BR');
    final a = await fx.lot(et, weight: 1000, price: 20);
    final b = await fx.lot(br, weight: 500);
    final blend = await fx.brew(
      null,
      15,
      brewedAt: jan(2),
      parts: [(lotId: a, grams: 10), (lotId: b, grams: 5)],
    );
    final single = await fx.brew(a, 15, brewedAt: jan(3));
    await fx.rating(blend, 8);
    await fx.rating(single, 6);

    Future<Map<String?, GroupStat>> coffees([
      StatsFilter filter = StatsFilter.none,
    ]) async => {
      for (final g
          in await repo
              .watchGroups(StatsGroup.coffee, range, filter: filter)
              .first)
        g.key: g,
    };

    var t = await repo.watchTotals(range).first;
    final g = await coffees();
    // Grams are each coffee's share; a blend is one brew in each coffee.
    expect((g[et]!.grams, g[br]!.grams), (25, 5));
    expect((g[et]!.brews, g[br]!.brews, t.brews), (2, 1, 2));
    expect((t.grams, t.coffees), (30, 2));
    // Etiopia: (10/15 x 8 + 1 x 6) / (10/15 + 1); totals: shares add to 1.
    expect(g[et]!.averageOverall, closeTo(6.8, 1e-9));
    expect(g[br]!.averageOverall, 8);
    expect(t.averageOverall, closeTo(7.0, 1e-9));
    // The blend has an unpriced bag: it is left out, never half-counted.
    expect(t.pricedBrews, 1);
    expect(t.cost, closeTo(brewCost(15, 20, 1000)!, 1e-9));
    expect((g[et]!.pricedBrews, g[et]!.cost), (1, t.cost));

    // Origin filter: only the matching parts count (BL18).
    final onlyEt = await repo
        .watchTotals(range, filter: const StatsFilter(originId: 'origin:ET'))
        .first;
    expect((onlyEt.brews, onlyEt.grams), (2, 25));
    final filtered = await coffees(const StatsFilter(originId: 'origin:ET'));
    expect(filtered.keys.toSet(), {et});
    final blendOnly = await repo
        .watchTotals(range, filter: const StatsFilter(originId: 'origin:BR'))
        .first;
    expect((blendOnly.brews, blendOnly.grams), (1, 5));

    // Price the second bag: the blend is priced, cost = sum of the parts.
    await (db.update(db.lots)..where((l) => l.id.equals(b))).write(
      const LotsCompanion(price: Value(10)),
    );
    t = await repo.watchTotals(range).first;
    expect(t.pricedBrews, 2);
    expect(
      t.cost,
      closeTo(
        partsCost([
              (grams: 10, price: 20, weightGrams: 1000),
              (grams: 5, price: 10, weightGrams: 500),
            ])! +
            brewCost(15, 20, 1000)!,
        1e-9,
      ),
    );
  });

  test('a water filter narrows brews, not bags bought', () async {
    final c = await fx.coffee();
    final l = await fx.lot(c);
    final w1 = await fx.water(name: 'A');
    final w2 = await fx.water(name: 'B');
    await fx.brew(l, 10, brewedAt: jan(2), waterId: w1);
    await fx.brew(l, 12, brewedAt: jan(3), waterId: w2);
    await fx.brew(l, 14, brewedAt: jan(4));
    final f = const StatsFilter().withWater(w1);
    expect(f.count, 1);
    final t = await repo.watchTotals(range, filter: f).first;
    expect((t.brews, t.grams), (1, 10));
    final all = await repo.watchBagsBought(range).first;
    final bags = await repo.watchBagsBought(range, filter: f).first;
    expect(bags.count, all.count);
    expect(f.withWater(null), StatsFilter.none);
  });

  test('a favourites filter narrows every coffee query', () async {
    final fav = await fx.coffee(name: 'Fav', favorite: true);
    final other = await fx.coffee(name: 'Other');
    final lf = await fx.lot(fav, purchaseDate: jan(2));
    final lo = await fx.lot(other, purchaseDate: jan(2));
    await fx.brew(lf, 10, brewedAt: jan(2));
    await fx.brew(lo, 12, brewedAt: jan(3));
    final f = const StatsFilter().withFavorites(on: true);
    expect(f.count, 1);
    expect(f.withWater('w').favoritesOnly, isTrue);
    final t = await repo.watchTotals(range, filter: f).first;
    expect((t.brews, t.grams), (1, 10));
    final groups = await repo
        .watchGroups(StatsGroup.coffee, range, filter: f)
        .first;
    expect(groups.map((g) => g.key), [fav]);
    final bags = await repo.watchBagsBought(range, filter: f).first;
    expect(bags.count, 1);
    expect(f.withFavorites(on: false), StatsFilter.none);
  });

  test('consumption: every bucket, ascending, zeros included', () async {
    final c = await fx.coffee();
    final l = await fx.lot(c);
    await fx.brew(l, 10, brewedAt: jan(2));
    await fx.brew(l, 5, brewedAt: jan(3));
    final rows = await repo.watchConsumption(range).first;
    expect(rows.map((r) => r.index), [0, 1]);
    expect([rows[0].brews, rows[0].grams], [2, 15]);
    expect([rows[1].brews, rows[1].grams], [0, 0]);
  });

  test('streams update after a new brew and a rating', () async {
    final c = await fx.coffee();
    final l = await fx.lot(c);
    final totals = repo.watchTotals(range);
    final seen = <(int, int)>[];
    final sub = totals.listen((t) => seen.add((t.brews, t.rated)));
    await pumpEventQueue();
    final id = await fx.brew(l, 10, brewedAt: jan(2));
    await pumpEventQueue();
    await fx.rating(id, 8);
    await pumpEventQueue();
    await sub.cancel();
    expect(seen, containsAllInOrder([(0, 0), (1, 0), (1, 1)]));
  });

  group('performance with 10,000 brews', () {
    final big = StatsRange(
      bucket: StatsBucket.month,
      edges: [for (var m = 0; m <= 12; m++) DateTime(2026, 1 + m)],
    );

    test(
      'every brews statement of the repository uses brews_brewed_at',
      () async {
        // A second database next to the group's one is intended here.
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        addTearDown(
          () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
        );
        final log = <({String sql, List<Object?> args})>[];
        final spy = AppDatabase(
          NativeDatabase.memory().interceptWith(_Spy(log)),
        );
        addTearDown(spy.close);
        await seedBulkBrews(spy, 2000);
        log.clear();
        final r = StatsRepository(spy);
        await r.watchFirstBrewAt().first;
        await r.watchTotals(big).first;
        await r.watchYearsWithBrews(2026).first;
        // A kg maintenance item reads the grinder's doses (ADR-0057).
        final grinder = await Fixtures(spy).grinder();
        final maintenance = MaintenanceRepository(spy);
        await maintenance.insert(
          MaintenanceDraft(
            name: 'Clean',
            grinderId: grinder,
            intervalGrams: 5000,
            lastDoneAt: DateTime.utc(2026),
          ),
        );
        await maintenance.watchAll(DateTime.now).first;
        for (final g in StatsGroup.values) {
          await r.watchGroups(g, big).first;
        }
        const all = StatsFilter(
          originId: 'origin:ET',
          methodId: 'method:v60',
          roaster: 'rossi',
          processId: 'process:washed',
          waterId: 'water',
        );
        await r.watchGroups(StatsGroup.origin, big, filter: all).first;
        await r.watchTotals(big, filter: all).first;
        // 1m: the most buckets (30 days) a period gives.
        final days = statsRange(
          StatsPeriod.m1,
          now: DateTime(2026, 6, 15),
          firstDayOfWeek: 1,
        )!;
        await r.watchConsumption(days).first;
        for (final f in [StatsFilter.none, all]) {
          await r.watchConsumption(big, filter: f).first;
          await r.watchBrewTimes(big, filter: f).first;
          await r.watchBagsBought(big, filter: f).first;
        }
        final onBrews = log
            .where(
              (e) => e.sql.contains('brews') && !e.sql.startsWith('EXPLAIN'),
            )
            .toList();
        // first-brew, totals x2, years, doses, 4 groups + filter, consumption x3, times x2.
        expect(onBrews.length, greaterThanOrEqualTo(11));
        for (final e in onBrews) {
          final rows = await spy
              .customSelect(
                'EXPLAIN QUERY PLAN ${e.sql}',
                variables: [for (final a in e.args) _variable(a)],
              )
              .get();
          final plan = rows.map((x) => x.read<String>('detail')).join('\n');
          // The doses of a grinder are read through its own index.
          final index = e.sql.contains('grinder_id IN')
              ? 'brews_grinder'
              : 'brews_brewed_at';
          expect(plan, contains(index), reason: e.sql);
          expect(plan, isNot(contains('SCAN brews')), reason: e.sql);
        }
      },
    );
  });
}

/// Records every SELECT sent to the database.
class _Spy extends QueryInterceptor {
  _Spy(this.log);

  final List<({String sql, List<Object?> args})> log;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor e,
    String statement,
    List<Object?> args,
  ) {
    log.add((sql: statement, args: args));
    return e.runSelect(statement, args);
  }
}

Variable<Object> _variable(Object? a) => switch (a) {
  null => const Variable<Object>(null),
  int() => Variable<int>(a),
  double() => Variable<double>(a),
  String() => Variable<String>(a),
  _ => throw ArgumentError('Unexpected argument $a'),
};
