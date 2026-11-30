/// Periods the Stats tab can show (ST2); the order is the UI order.
enum StatsPeriod { weeks12, months12, all }

/// The width of one bar of the consumption chart.
enum StatsBucket { week, month, year }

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
  switch (period) {
    case StatsPeriod.weeks12:
      final back = (now.weekday - firstDayOfWeek) % 7;
      final start = DateTime(now.year, now.month, now.day - back);
      return StatsRange(
        bucket: StatsBucket.week,
        edges: [
          for (var k = -11; k <= 1; k++)
            DateTime(start.year, start.month, start.day + 7 * k),
        ],
      );
    case StatsPeriod.months12:
      return StatsRange(
        bucket: StatsBucket.month,
        edges: [
          for (var k = 0; k <= 12; k++) DateTime(now.year, now.month - 11 + k),
        ],
      );
    case StatsPeriod.all:
      if (firstBrewAt == null) return null;
      var first = firstBrewAt.toLocal();
      if (first.isAfter(now)) first = now;
      final months = (now.year - first.year) * 12 + now.month - first.month + 1;
      if (months <= maxMonthBuckets) {
        return StatsRange(
          bucket: StatsBucket.month,
          edges: [
            for (var k = 0; k <= months; k++)
              DateTime(first.year, first.month + k),
          ],
        );
      }
      return StatsRange(
        bucket: StatsBucket.year,
        edges: [for (var y = first.year; y <= now.year + 1; y++) DateTime(y)],
      );
  }
}
