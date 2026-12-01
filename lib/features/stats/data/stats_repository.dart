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
  /// Per coffee (via the bag); brews without a bag have a null key.
  coffee(key: 'c.id', label: 'c.name', detail: 'c.roaster', opensCoffee: true),

  /// Per brew method.
  method(key: 'b.method_id'),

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

  /// The time of the oldest brew; null while there is none.
  Stream<DateTime?> watchFirstBrewAt() => _db
      .customSelect(
        'SELECT MIN(brewed_at) AS first_at FROM ${_db.brews.actualTableName}',
        readsFrom: {_db.brews},
      )
      .watch()
      .map((rows) => rows.single.readNullable<DateTime>('first_at'));

  /// The whole period as one row (zeros when it has no brew).
  Stream<GroupStat> watchTotals(StatsRange r) =>
      _groups(r).map((rows) => rows.single);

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
    final originId = filter.originId;
    final joinOrigin = originId != null || (group?.joinsOrigin ?? false);
    final variables = <Variable<Object>>[_at(r.from), _at(r.to)];
    String bind(String value) {
      variables.add(Variable<String>(value));
      return '?${variables.length}';
    }

    final sql = StringBuffer('SELECT ')
      ..write(group == null ? 'NULL' : group.key)
      ..write(' AS k, ${group?.label ?? 'NULL'} AS label, ')
      ..write('${group?.detail ?? 'NULL'} AS detail, ')
      ..write('COUNT(*) AS brews, COUNT(DISTINCT c.id) AS coffees, ')
      ..write('TOTAL(b.dose_grams) AS grams, ')
      ..write('COUNT(r.brew_id) AS rated, AVG(r.overall) AS avg_overall, ')
      ..write(
        'COUNT(CASE WHEN l.weight_grams > 0 THEN l.price END) AS priced, ',
      )
      ..write('TOTAL(b.dose_grams * l.price / l.weight_grams) AS cost ')
      ..write('FROM ${_db.brews.actualTableName} b ')
      ..write('LEFT JOIN ${_db.lots.actualTableName} l ON l.id = b.lot_id ')
      ..write(
        'LEFT JOIN ${_db.coffees.actualTableName} c ON c.id = l.coffee_id ',
      )
      ..write(
        'LEFT JOIN ${_db.ratings.actualTableName} r ON r.brew_id = b.id ',
      );
    if (joinOrigin) {
      sql.write(
        'LEFT JOIN ${_db.coffeeCatalogItems.actualTableName} o '
        'ON o.coffee_id = c.id AND o.item_id IN (SELECT id FROM '
        '${_db.catalogItems.actualTableName} WHERE kind = '
        "'${CatalogKind.origin.name}') ",
      );
    }
    sql.write('WHERE b.brewed_at >= ?1 AND b.brewed_at < ?2');
    if (originId != null) sql.write(' AND o.item_id = ${bind(originId)}');
    // The unary + keeps the range on brews_brewed_at (index rule).
    final methodId = filter.methodId;
    if (methodId != null) sql.write(' AND +b.method_id = ${bind(methodId)}');
    final roaster = filter.roaster;
    if (roaster != null) sql.write(' AND LOWER(c.roaster) = ${bind(roaster)}');
    final processId = filter.processId;
    if (processId != null) {
      sql.write(
        ' AND EXISTS (SELECT 1 FROM '
        '${_db.coffeeCatalogItems.actualTableName} p WHERE p.coffee_id = c.id '
        'AND p.item_id = ${bind(processId)})',
      );
    }
    if (group != null) sql.write(' GROUP BY k');
    return _db
        .customSelect(
          sql.toString(),
          variables: variables,
          readsFrom: {
            _db.brews,
            _db.lots,
            _db.coffees,
            _db.ratings,
            _db.coffeeCatalogItems,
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

  /// Brews and grams per bucket: [StatsRange.length] rows, zeros included.
  Stream<List<BucketStat>> watchConsumption(StatsRange r) {
    final values = List.filled(r.length, '(?, ?, ?)').join(', ');
    final sql =
        'WITH bk(i, s, e) AS (VALUES $values) '
        'SELECT bk.i AS i, COUNT(b.id) AS brews, '
        'TOTAL(b.dose_grams) AS grams '
        'FROM bk LEFT JOIN ${_db.brews.actualTableName} b '
        'ON b.brewed_at >= bk.s AND b.brewed_at < bk.e '
        'GROUP BY bk.i ORDER BY bk.i';
    return _db
        .customSelect(
          sql,
          variables: [
            for (var i = 0; i < r.length; i++) ...[
              Variable<int>(i),
              _at(r.edges[i]),
              _at(r.edges[i + 1]),
            ],
          ],
          readsFrom: {_db.brews},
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
  /// Nearest-rank: the value at rank `ceil(q * n)`.
  Stream<List<TimeStat>> watchBrewTimes(StatsRange r) {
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
        'FROM ${_db.brews.actualTableName} '
        'WHERE total_time_ms IS NOT NULL '
        'AND brewed_at >= ?1 AND brewed_at < ?2) '
        'GROUP BY method_id, n ORDER BY n DESC, method_id';
    return _db
        .customSelect(
          sql,
          variables: [_at(r.from), _at(r.to)],
          readsFrom: {_db.brews},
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
  Stream<BagsBought> watchBagsBought(StatsRange r) {
    final sql =
        'SELECT COUNT(*) AS n, COUNT(price) AS priced, '
        'TOTAL(price) AS total FROM ${_db.lots.actualTableName} '
        'WHERE (purchase_date IS NOT NULL AND purchase_date >= ?1 '
        'AND purchase_date < ?2) '
        'OR (purchase_date IS NULL AND created_at >= ?3 AND created_at < ?4)';
    return _db
        .customSelect(
          sql,
          variables: [
            Variable<DateTime>(calendarDateUtc(r.from)),
            Variable<DateTime>(calendarDateUtc(r.to)),
            _at(r.from),
            _at(r.to),
          ],
          readsFrom: {_db.lots},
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
