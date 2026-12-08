import 'package:drift/drift.dart';

import '../../../core/catalog/catalog_kind.dart';
import '../../../core/db/app_database.dart';
import '../../../core/utils/dates.dart';
import 'stats_models.dart';
import 'stats_period.dart';

/// What the average-score card groups by (ST6); the order is the UI order.
///
/// The SQL fragments are data used by the one grouped query.
enum StatsGroup {
  /// Per coffee (via the bags of the brew's parts); brews without a bag have
  /// a null key.
  coffee(key: 'c.id', label: 'c.name', detail: 'c.roaster', opensCoffee: true),

  /// Per brew method. The unary `+` keeps the range on `brews_brewed_at`
  /// (the planner would scan `brews_method` to order the groups).
  method(key: '+b.method_id'),

  /// Per origin value of the coffee.
  origin(key: 'o.item_id', joinsOrigin: true),

  /// Per roaster, ignoring case. SQLite `LOWER()` folds ASCII letters only, so
  /// "É" and "é" stay different roasters.
  roaster(key: 'LOWER(c.roaster)', label: 'MIN(c.roaster)');

  const StatsGroup({
    required this.key,
    this.label,
    this.detail,
    this.joinsOrigin = false,
    this.opensCoffee = false,
  });

  /// SQL of the group key.
  final String key;

  /// SQL of the label, when the row carries it.
  final String? label;

  /// SQL of the second line, when the row carries it.
  final String? detail;

  /// Whether the query needs the coffee-origin link.
  final bool joinsOrigin;

  /// Whether a row's key is a coffee id, so the row can open that coffee.
  final bool opensCoffee;
}

/// The effective share (0-1) of origin `co` of its coffee, in SQL: the set
/// percentage, else the rest split equally; 1 for a coffee without origin.
/// The twin of `originShares` (needs the `os` join of `_groups`).
const String originShareSql =
    '(CASE WHEN co.id IS NULL THEN 1.0 '
    'WHEN co.percent IS NOT NULL THEN co.percent / 100.0 '
    'ELSE (100.0 - os.s) / os.m / 100.0 END)';

/// Live SQL aggregates for the Stats tab (ADR-0025).
///
/// Bucket edges come from Dart on the local calendar and are bound as UTC
/// instants; SQL never converts time zones. This is the only file with stats
/// SQL.
class StatsRepository {
  /// Creates the repository on [db].
  StatsRepository(AppDatabase db) : _db = db;

  final AppDatabase _db;

  Variable<DateTime> _at(DateTime local) => Variable<DateTime>(local.toUtc());

  /// Binds each value as the next numbered parameter after [variables].
  String Function(String) _binder(List<Variable<Object>> variables) => (value) {
    variables.add(Variable<String>(value));
    return '?${variables.length}';
  };

  /// Conditions (each starting with ` AND `) keeping the coffees of alias
  /// [c] that [filter]'s origin, roaster, process and favourite match.
  String _coffeeWhere(
    StatsFilter filter,
    String c,
    String Function(String) bind,
  ) {
    // Origin and process live on the coffee's origins (R20): a coffee
    // matches when any of its origins does (RB16).
    final origins = _db.coffeeOrigins.actualTableName;
    final links = _db.coffeeOriginItems.actualTableName;
    String linked(String id) =>
        ' AND EXISTS (SELECT 1 FROM $origins fo JOIN $links x '
        'ON x.origin_id = fo.id WHERE fo.coffee_id = $c.id '
        'AND x.item_id = ${bind(id)})';
    final sql = StringBuffer();
    final originId = filter.originId;
    if (originId != null) sql.write(linked(originId));
    final roaster = filter.roaster;
    if (roaster != null) sql.write(' AND LOWER($c.roaster) = ${bind(roaster)}');
    final processId = filter.processId;
    if (processId != null) sql.write(linked(processId));
    if (filter.favoritesOnly) sql.write(' AND $c.favorite = 1');
    return sql.toString();
  }

  /// The `EXISTS` / correlated parts' coffee conditions of [filter] on the
  /// parts of brew `b` (alias `fc` for the coffee): a brew matches when one of
  /// its parts does (BL18).
  String _partsOf(StatsFilter filter, String Function(String) bind) {
    final coffee = _coffeeWhere(filter, 'fc', bind);
    return 'FROM ${_db.brewLots.actualTableName} fp '
        'JOIN ${_db.lots.actualTableName} fl ON fl.id = fp.lot_id '
        'JOIN ${_db.coffees.actualTableName} fc ON fc.id = fl.coffee_id '
        'WHERE fp.brew_id = b.id$coffee';
  }

  /// Conditions (each starting with ` AND `) keeping the brews of alias `b`
  /// that [filter] matches. The unary `+` keeps the range on
  /// `brews_brewed_at` (index rule). With [coffee] false the coffee filter is
  /// left out (the caller applies it on the part row, BL18).
  String _brewWhere(
    StatsFilter filter,
    String Function(String) bind, {
    bool coffee = true,
  }) {
    final sql = StringBuffer();
    final methodId = filter.methodId;
    if (methodId != null) sql.write(' AND +b.method_id = ${bind(methodId)}');
    final waterId = filter.waterId;
    if (waterId != null) sql.write(' AND +b.water_id = ${bind(waterId)}');
    if (coffee && filter.hasCoffeeFilter) {
      sql.write(' AND EXISTS (SELECT 1 ${_partsOf(filter, bind)})');
    }
    return sql.toString();
  }

  /// The time of the oldest brew; null while there is none.
  Stream<DateTime?> watchFirstBrewAt() => _db
      .customSelect(
        'SELECT MIN(brewed_at) AS first_at FROM ${_db.brews.actualTableName}',
        readsFrom: {_db.brews},
      )
      .watch()
      .map((rows) => rows.single.readNullable<DateTime>('first_at'));

  /// The calendar years up to [lastYear] with at least one brew, newest
  /// first (BT28): no empty gap years, no filter.
  Stream<List<int>> watchYearsWithBrews(int lastYear) => _db
      .customSelect(
        'SELECT MIN(brewed_at) AS first_at FROM ${_db.brews.actualTableName}',
        readsFrom: {_db.brews},
      )
      .watch()
      .asyncMap((rows) async {
        final first = rows.single.readNullable<DateTime>('first_at');
        if (first == null) return const <int>[];
        final years = <int>[];
        for (var y = lastYear; y >= first.toLocal().year; y--) {
          final row = await _db
              .customSelect(
                'SELECT 1 AS found FROM ${_db.brews.actualTableName} '
                'WHERE brewed_at >= ? AND brewed_at < ? LIMIT 1',
                variables: [_at(DateTime(y)), _at(DateTime(y + 1))],
                readsFrom: {_db.brews},
              )
              .get();
          if (row.isNotEmpty) years.add(y);
        }
        return years;
      });

  /// The whole period as one row (zeros when it has no brew), narrowed by
  /// [filter].
  Stream<GroupStat> watchTotals(
    StatsRange r, {
    StatsFilter filter = StatsFilter.none,
  }) => _groups(r, filter: filter).map((rows) => rows.single);

  /// One row per group, unordered; rank with `rankByAverage`.
  ///
  /// [filter] keeps only the brews it matches (all its fields combine).
  Stream<List<GroupStat>> watchGroups(
    StatsGroup group,
    StatsRange r, {
    StatsFilter filter = StatsFilter.none,
  }) => _groups(r, group: group, filter: filter);

  Stream<List<GroupStat>> _groups(
    StatsRange r, {
    StatsGroup? group,
    StatsFilter filter = StatsFilter.none,
  }) {
    final variables = <Variable<Object>>[_at(r.from), _at(r.to)];
    // A part's grams (a bag-less brew counts its dose), its share of the dose,
    // and whether every bag of the brew has a price and a weight (BL15-BL17).
    final lots = _db.lots.actualTableName;
    final parts = _db.brewLots.actualTableName;
    // The origin group splits a part by the coffee's origins: a country's
    // share is the bag's share times the origin's effective share (RB14).
    final byOrigin = group?.joinsOrigin ?? false;
    final f = byOrigin ? ' * $originShareSql' : '';
    final grams = 'COALESCE(p.grams, b.dose_grams)$f';
    final share = 'COALESCE(p.grams / b.dose_grams, 1.0)$f';
    final priced =
        'p.brew_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM $parts p2 '
        'JOIN $lots l2 ON l2.id = p2.lot_id WHERE p2.brew_id = b.id '
        'AND (l2.price IS NULL OR l2.weight_grams <= 0))';

    final sql = StringBuffer('SELECT ')
      ..write(group == null ? 'NULL' : group.key)
      ..write(' AS k, ${group?.label ?? 'NULL'} AS label, ')
      ..write('${group?.detail ?? 'NULL'} AS detail, ')
      ..write('COUNT(DISTINCT b.id) AS brews, ')
      ..write('COUNT(DISTINCT c.id) AS coffees, ')
      ..write('TOTAL($grams) AS grams, ')
      ..write('COUNT(DISTINCT r.brew_id) AS rated, ')
      ..write(
        'TOTAL($share * r.overall) / NULLIF(TOTAL(CASE WHEN '
        'r.brew_id IS NOT NULL THEN $share END), 0) AS avg_overall, ',
      )
      ..write('COUNT(DISTINCT CASE WHEN $priced THEN b.id END) AS priced, ')
      ..write(
        'TOTAL(CASE WHEN $priced THEN p.grams * l.price / l.weight_grams'
        '$f END) AS cost ',
      )
      ..write('FROM ${_db.brews.actualTableName} b ')
      ..write('LEFT JOIN $parts p ON p.brew_id = b.id ')
      ..write('LEFT JOIN $lots l ON l.id = p.lot_id ')
      ..write(
        'LEFT JOIN ${_db.coffees.actualTableName} c ON c.id = l.coffee_id ',
      )
      ..write(
        'LEFT JOIN ${_db.ratings.actualTableName} r ON r.brew_id = b.id ',
      );
    if (group?.joinsOrigin ?? false) {
      final origins = _db.coffeeOrigins.actualTableName;
      sql.write(
        'LEFT JOIN $origins co ON co.coffee_id = c.id '
        'LEFT JOIN ${_db.coffeeOriginItems.actualTableName} o '
        'ON o.origin_id = co.id AND o.item_id IN (SELECT id FROM '
        '${_db.catalogItems.actualTableName} WHERE kind = '
        "'${CatalogKind.origin.name}') "
        'LEFT JOIN (SELECT coffee_id, TOTAL(percent) AS s, '
        'COUNT(*) - COUNT(percent) AS m FROM $origins GROUP BY coffee_id) '
        'os ON os.coffee_id = c.id ',
      );
    }
    final bind = _binder(variables);
    sql
      ..write('WHERE b.brewed_at >= ?1 AND b.brewed_at < ?2')
      ..write(_brewWhere(filter, bind, coffee: false))
      // The coffee filter keeps the matching parts only (BL18).
      ..write(_coffeeWhere(filter, 'c', bind));
    if (group != null) sql.write(' GROUP BY k');
    return _db
        .customSelect(
          sql.toString(),
          variables: variables,
          readsFrom: {
            _db.brews,
            _db.brewLots,
            _db.lots,
            _db.coffees,
            _db.ratings,
            _db.coffeeOrigins,
            _db.coffeeOriginItems,
            _db.catalogItems,
          },
        )
        .watch()
        .map((rows) => [for (final row in rows) _groupStat(row)]);
  }

  GroupStat _groupStat(QueryRow row) => GroupStat(
    key: row.readNullable<String>('k'),
    label: row.readNullable<String>('label'),
    detail: row.readNullable<String>('detail'),
    brews: row.read<int>('brews'),
    coffees: row.read<int>('coffees'),
    grams: row.read<double>('grams'),
    rated: row.read<int>('rated'),
    averageOverall: row.readNullable<double>('avg_overall'),
    pricedBrews: row.read<int>('priced'),
    cost: row.read<double>('cost'),
  );

  /// Brews and grams per bucket: [StatsRange.length] rows, zeros included,
  /// narrowed by [filter].
  Stream<List<BucketStat>> watchConsumption(
    StatsRange r, {
    StatsFilter filter = StatsFilter.none,
  }) {
    final values = List.filled(r.length, '(?, ?, ?)').join(', ');
    final variables = <Variable<Object>>[
      for (var i = 0; i < r.length; i++) ...[
        Variable<int>(i),
        _at(r.edges[i]),
        _at(r.edges[i + 1]),
      ],
    ];
    final bind = _binder(variables);
    final where = _brewWhere(filter, bind);
    // With a coffee filter a brew counts the grams of its matching parts.
    final dose = filter.hasCoffeeFilter
        ? '(SELECT TOTAL(fp.grams) ${_partsOf(filter, bind)})'
        : 'b.dose_grams';
    final sql =
        'WITH bk(i, s, e) AS (VALUES $values) '
        'SELECT bk.i AS i, COUNT(b.id) AS brews, '
        'TOTAL($dose) AS grams '
        'FROM bk LEFT JOIN ${_db.brews.actualTableName} b '
        'ON b.brewed_at >= bk.s AND b.brewed_at < bk.e'
        '$where '
        'GROUP BY bk.i ORDER BY bk.i';
    return _db
        .customSelect(
          sql,
          variables: variables,
          readsFrom: {
            _db.brews,
            _db.brewLots,
            _db.lots,
            _db.coffees,
            _db.coffeeOrigins,
            _db.coffeeOriginItems,
          },
        )
        .watch()
        .map(
          (rows) => [
            for (final row in rows)
              BucketStat(
                index: row.read<int>('i'),
                brews: row.read<int>('brews'),
                grams: row.read<double>('grams'),
              ),
          ],
        );
  }

  /// Quartiles of the timed brews per method, most timed brews first.
  ///
  /// Nearest-rank: the value at rank `ceil(q * n)`. Narrowed by [filter].
  Stream<List<TimeStat>> watchBrewTimes(
    StatsRange r, {
    StatsFilter filter = StatsFilter.none,
  }) {
    final variables = <Variable<Object>>[_at(r.from), _at(r.to)];
    final sql =
        'SELECT method_id, n, MIN(t) AS lo, '
        'MAX(CASE WHEN rn = (n + 3) / 4 THEN t END) AS p25, '
        'MAX(CASE WHEN rn = (n + 1) / 2 THEN t END) AS med, '
        'MAX(CASE WHEN rn = (3 * n + 3) / 4 THEN t END) AS p75, '
        'MAX(t) AS hi '
        'FROM (SELECT method_id, total_time_ms AS t, '
        'ROW_NUMBER() OVER (PARTITION BY method_id '
        'ORDER BY total_time_ms) AS rn, '
        'COUNT(*) OVER (PARTITION BY method_id) AS n '
        'FROM ${_db.brews.actualTableName} b '
        'WHERE total_time_ms IS NOT NULL '
        'AND brewed_at >= ?1 AND brewed_at < ?2'
        '${_brewWhere(filter, _binder(variables))}) '
        'GROUP BY method_id, n ORDER BY n DESC, method_id';
    return _db
        .customSelect(
          sql,
          variables: variables,
          readsFrom: {
            _db.brews,
            _db.brewLots,
            _db.lots,
            _db.coffees,
            _db.coffeeOrigins,
            _db.coffeeOriginItems,
          },
        )
        .watch()
        .map(
          (rows) => [
            for (final row in rows)
              TimeStat(
                methodId: row.read<String>('method_id'),
                count: row.read<int>('n'),
                minMs: row.read<int>('lo'),
                p25Ms: row.read<int>('p25'),
                medianMs: row.read<int>('med'),
                p75Ms: row.read<int>('p75'),
                maxMs: row.read<int>('hi'),
              ),
          ],
        );
  }

  /// Bags bought in the period: by purchase date, else the day it was added.
  ///
  /// Archived bags count. Purchase dates are date-only (UTC midnight).
  /// [filter]'s origin, roaster, process and favourite apply; a bag has no method and
  /// no water.
  Stream<BagsBought> watchBagsBought(
    StatsRange r, {
    StatsFilter filter = StatsFilter.none,
  }) {
    final variables = <Variable<Object>>[
      Variable<DateTime>(calendarDateUtc(r.from)),
      Variable<DateTime>(calendarDateUtc(r.to)),
      _at(r.from),
      _at(r.to),
    ];
    final coffee = _coffeeWhere(filter, 'c', _binder(variables));
    final sql =
        'SELECT COUNT(*) AS n, COUNT(l.price) AS priced, '
        'TOTAL(l.price) AS total FROM ${_db.lots.actualTableName} l '
        '${coffee.isEmpty ? '' : 'JOIN ${_db.coffees.actualTableName} c '
                  'ON c.id = l.coffee_id '}'
        'WHERE ((l.purchase_date IS NOT NULL AND l.purchase_date >= ?1 '
        'AND l.purchase_date < ?2) '
        'OR (l.purchase_date IS NULL AND l.created_at >= ?3 '
        'AND l.created_at < ?4))$coffee';
    return _db
        .customSelect(
          sql,
          variables: variables,
          readsFrom: {
            _db.lots,
            _db.coffees,
            _db.coffeeOrigins,
            _db.coffeeOriginItems,
          },
        )
        .watch()
        .map((rows) {
          final row = rows.single;
          return BagsBought(
            count: row.read<int>('n'),
            priced: row.read<int>('priced'),
            total: row.read<double>('total'),
          );
        });
  }
}
