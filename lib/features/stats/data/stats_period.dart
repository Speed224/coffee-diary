/// The width of one bar of the consumption chart.
enum StatsBucket { day, week, month, year }

/// Periods of the stats filters (owner, rc.7); the order is the UI order.
///
/// Each one but [all] is [count] buckets of [bucket], the current one
/// included: days up to a month, weeks for 3 and 6 months, months from 9.
/// Never persisted nor exported (in memory only), so renaming a value needs
/// no migration.
enum StatsPeriod {
  /// Today.
  d1(StatsBucket.day, 1),

  /// The last 3 days.
  d3(StatsBucket.day, 3),

  /// The last 7 days.
  d7(StatsBucket.day, 7),

  /// The last 30 days.
  m1(StatsBucket.day, 30),

  /// The last 13 weeks.
  m3(StatsBucket.week, 13),

  /// The last 26 weeks.
  m6(StatsBucket.week, 26),

  /// The last 9 calendar months.
  m9(StatsBucket.month, 9),

  /// The last 12 calendar months (the default).
  m12(StatsBucket.month, 12),

  /// From the first brew: months, or years past [maxMonthBuckets].
  all(StatsBucket.month, 0);

  const StatsPeriod(this.bucket, this.count);

  /// The period the stats open on.
  static const StatsPeriod initial = m12;

  /// The bucket of the chart (for [all], the bucket up to [maxMonthBuckets]).
  final StatsBucket bucket;

  /// How many buckets, the current one included (0 for [all]).
  final int count;
}

/// What the consumption chart measures.
enum StatsMetric { grams, brews }

/// Most month buckets `all` shows before it switches to years.
const int maxMonthBuckets = 24;

/// Ascending local bucket edges; `edges.length` is the bucket count plus one.
///
/// Every edge is a local midnight. Value equality, so it can key a provider.
class StatsRange {
  /// Creates a range from its [edges].
  const StatsRange({required this.bucket, required this.edges});

  /// The kind of bucket between two edges.
  final StatsBucket bucket;

  /// The local bucket boundaries.
  final List<DateTime> edges;

  /// Start of the first bucket (inclusive).
  DateTime get from => edges.first;

  /// End of the last bucket (exclusive).
  DateTime get to => edges.last;

  /// Number of buckets.
  int get length => edges.length - 1;

  @override
  bool operator ==(Object other) {
    if (other is! StatsRange ||
        other.bucket != bucket ||
        other.edges.length != edges.length) {
      return false;
    }
    for (var i = 0; i < edges.length; i++) {
      if (other.edges[i] != edges[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(bucket, Object.hashAll(edges));
}

/// The start of the [bucket] holding [day] (a local date).
DateTime _bucketStart(StatsBucket bucket, DateTime day, int firstDayOfWeek) =>
    switch (bucket) {
      StatsBucket.day => DateTime(day.year, day.month, day.day),
      StatsBucket.week => DateTime(
        day.year,
        day.month,
        day.day - (day.weekday - firstDayOfWeek) % 7,
      ),
      StatsBucket.month => DateTime(day.year, day.month),
      StatsBucket.year => DateTime(day.year),
    };

/// [start] moved by [k] buckets, through the local calendar constructors
/// (a DST change never moves an edge off midnight).
DateTime _shift(StatsBucket bucket, DateTime start, int k) => switch (bucket) {
  StatsBucket.day => DateTime(start.year, start.month, start.day + k),
  StatsBucket.week => DateTime(start.year, start.month, start.day + 7 * k),
  StatsBucket.month => DateTime(start.year, start.month + k),
  StatsBucket.year => DateTime(start.year + k),
};

/// [count] buckets of [bucket] ending with the one that holds [now].
StatsRange _lastBuckets(
  StatsBucket bucket,
  int count,
  DateTime now,
  int firstDayOfWeek,
) {
  final current = _bucketStart(bucket, now, firstDayOfWeek);
  return StatsRange(
    bucket: bucket,
    edges: [for (var k = 1 - count; k <= 1; k++) _shift(bucket, current, k)],
  );
}

/// The 12 month buckets of the local calendar [year] (the year in review,
/// BT30): 13 edges, every one a local midnight on the 1st.
StatsRange yearRange(int year) => StatsRange(
  bucket: StatsBucket.month,
  edges: [for (var m = 1; m <= 13; m++) DateTime(year, m)],
);

/// The bucket edges of [period] on the local calendar (ST3).
///
/// [firstDayOfWeek] is a `DateTime.weekday` (1 = Monday ... 7 = Sunday).
/// Returns null when [period] is `all` and there is no brew
/// ([firstBrewAt] null). Edges use the local `DateTime(y, m, d)` constructors
/// only, so a DST change never moves an edge off midnight.
StatsRange? statsRange(
  StatsPeriod period, {
  required DateTime now,
  required int firstDayOfWeek,
  DateTime? firstBrewAt,
}) {
  if (period != StatsPeriod.all) {
    return _lastBuckets(period.bucket, period.count, now, firstDayOfWeek);
  }
  if (firstBrewAt == null) return null;
  var first = firstBrewAt.toLocal();
  if (first.isAfter(now)) first = now;
  final months = (now.year - first.year) * 12 + now.month - first.month + 1;
  return months <= maxMonthBuckets
      ? _lastBuckets(StatsBucket.month, months, now, firstDayOfWeek)
      : _lastBuckets(
          StatsBucket.year,
          now.year - first.year + 1,
          now,
          firstDayOfWeek,
        );
}
