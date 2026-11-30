import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/features/stats/data/stats_models.dart';
import 'package:coffee_diary/features/stats/data/stats_period.dart';
import 'package:coffee_diary/features/stats/data/stats_repository.dart';
import 'package:drift/drift.dart'
    show
        ApplyInterceptor,
        QueryExecutor,
        QueryInterceptor,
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

  test('totals of an empty period are one zero row', () async {
    final t = await repo.watchTotals(range).first;
    expect(t.brews, 0);
    expect(t.grams, 0);
    expect(t.averageOverall, isNull);
    expect(t.cost, 0);
    expect(await repo.watchFirstBrewAt().first, isNull);
  });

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
        .watchGroups(StatsGroup.coffee, range, originId: 'origin:ET')
        .first;
    expect(only.map((g) => g.key).toSet(), {a, b});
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

  test('brew times: nearest-rank quartiles', () async {
    for (final n in [1, 2, 3, 4, 5, 8]) {
      final id = 'm$n';
      await db.customStatement(
        'INSERT INTO brew_methods (id, name, icon, fields, ratio_basis, '
        'archived, created_at, updated_at) '
        "SELECT '$id', 'M$n', icon, fields, ratio_basis, archived, "
        "created_at, updated_at FROM brew_methods WHERE id = 'method:v60'",
      );
      for (var i = 1; i <= n; i++) {
        await fx.brew(null, 10, methodId: id, brewedAt: jan(2), totalTimeMs: i);
      }
      await fx.brew(null, 10, methodId: id, brewedAt: jan(2)); // untimed
    }
    final rows = await repo.watchBrewTimes(range).first;
    expect(rows.map((r) => r.count), [8, 5, 4, 3, 2, 1]);
    int rank(int n, double q) => (q * n).ceil();
    for (final r in rows) {
      final n = r.count;
      expect(r.minMs, 1);
      expect(r.p25Ms, rank(n, 0.25));
      expect(r.medianMs, rank(n, 0.5));
      expect(r.p75Ms, rank(n, 0.75));
      expect(r.maxMs, n);
    }
  });

  test(
    'bags bought: purchase date, else created date; archived count',
    () async {
      final c = await fx.coffee();
      await fx.lot(c, price: 12, purchaseDate: DateTime.utc(2026, 1, 15));
      await fx.lot(c, archived: true, purchaseDate: DateTime.utc(2026, 2, 1));
      await fx.lot(c, purchaseDate: DateTime.utc(2025, 12, 31));
      await fx.lot(c, price: 8, createdAt: jan(20));
      await fx.lot(c, price: 100, createdAt: DateTime.utc(2025, 12, 31, 12));
      final b = await repo.watchBagsBought(range).first;
      expect(b.count, 3);
      expect(b.priced, 2);
      expect(b.total, 20);
    },
  );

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

    Future<void> seed() => seedBulkBrews(db, 10000);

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
        for (final g in StatsGroup.values) {
          await r.watchGroups(g, big).first;
        }
        await r
            .watchGroups(StatsGroup.origin, big, originId: 'origin:ET')
            .first;
        await r.watchConsumption(big).first;
        await r.watchBrewTimes(big).first;
        await r.watchBagsBought(big).first;
        final onBrews = log
            .where(
              (e) => e.sql.contains('brews') && !e.sql.startsWith('EXPLAIN'),
            )
            .toList();
        // first-brew, totals, 4 groups + origin filter, consumption, times.
        expect(onBrews.length, greaterThanOrEqualTo(8));
        for (final e in onBrews) {
          final rows = await spy
              .customSelect(
                'EXPLAIN QUERY PLAN ${e.sql}',
                variables: [for (final a in e.args) _variable(a)],
              )
              .get();
          final plan = rows.map((x) => x.read<String>('detail')).join('\n');
          expect(plan, contains('brews_brewed_at'), reason: e.sql);
        }
      },
    );

    test('every query is fast', () async {
      await seed();
      final watch = Stopwatch()..start();
      Future<void> timed(String name, Future<Object?> f) async {
        watch
          ..reset()
          ..start();
        await f;
        expect(watch.elapsedMilliseconds, lessThan(1000), reason: name);
      }

      await timed('totals', repo.watchTotals(big).first);
      for (final g in StatsGroup.values) {
        await timed('$g', repo.watchGroups(g, big).first);
      }
      await timed('consumption', repo.watchConsumption(big).first);
      await timed('times', repo.watchBrewTimes(big).first);
      await timed('bags', repo.watchBagsBought(big).first);
      final t = await repo.watchTotals(big).first;
      expect(t.brews, greaterThan(5000));
    });
  });

  test('rankByAverage orders and drops unrated', () {
    GroupStat g(String k, int rated, double? avg) => GroupStat(
      key: k,
      label: k,
      detail: null,
      brews: rated,
      coffees: 1,
      grams: 0,
      rated: rated,
      averageOverall: avg,
      pricedBrews: 0,
      cost: 0,
    );
    final out = rankByAverage([
      g('b', 2, 8),
      g('a', 2, 8),
      g('c', 5, 8),
      g('d', 1, 9),
      g('e', 0, null),
    ], (s) => s.label!);
    expect(out.map((s) => s.key), ['d', 'c', 'a', 'b']);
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
