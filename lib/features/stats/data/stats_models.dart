import '../../../core/utils/fold.dart';

/// One aggregate row: the whole period (key null, one row) or one group.
class GroupStat {
  /// Creates a row.
  const GroupStat({
    required this.key,
    required this.label,
    required this.detail,
    required this.brews,
    required this.coffees,
    required this.grams,
    required this.rated,
    required this.averageOverall,
    required this.pricedBrews,
    required this.cost,
  });

  /// Coffee id, method id, origin item id or lower-case roaster; null means
  /// no bag / not set (and, for the totals row, the whole period).
  final String? key;

  /// Coffee name or roaster as typed; null for method and origin groups.
  final String? label;

  /// Coffee groups: the roaster.
  final String? detail;

  /// Brews in the group.
  final int brews;

  /// Distinct coffees brewed (the M10 map shows it per origin).
  final int coffees;

  /// Coffee used, in grams.
  final double grams;

  /// Brews that have a rating.
  final int rated;

  /// Mean overall score of the rated brews; null when none is rated.
  final double? averageOverall;

  /// Brews whose bag has a price.
  final int pricedBrews;

  /// Cost over the priced brews only.
  final double cost;
}

/// Cost per cup of a period (R9): the brews whose bags all have a price, each
/// costing the sum of its parts' `brewCost` (grams × price per kg / 1000).
class CupCost {
  /// Creates the figures.
  const CupCost({
    required this.average,
    required this.total,
    required this.unpriced,
  });

  /// The figures of a totals row (same filters and period).
  factory CupCost.of(GroupStat totals) => CupCost(
    average: totals.pricedBrews == 0 ? null : totals.cost / totals.pricedBrews,
    total: totals.cost,
    unpriced: totals.brews - totals.pricedBrews,
  );

  /// Mean cost of one priced brew; null when no brew has a price.
  final double? average;

  /// Spent on the coffee of the priced brews.
  final double total;

  /// Brews left out: no bag, or a bag of it without price or weight.
  final int unpriced;
}

/// Brews and grams of one chart bucket.
class BucketStat {
  /// Creates a bucket row.
  const BucketStat({
    required this.index,
    required this.brews,
    required this.grams,
  });

  /// Position in the range, from 0.
  final int index;

  /// Brews in the bucket.
  final int brews;

  /// Coffee used, in grams.
  final double grams;
}

/// Brew-time distribution of one method (nearest-rank quartiles).
class TimeStat {
  /// Creates a distribution.
  const TimeStat({
    required this.methodId,
    required this.count,
    required this.minMs,
    required this.p25Ms,
    required this.medianMs,
    required this.p75Ms,
    required this.maxMs,
  });

  /// The method.
  final String methodId;

  /// Timed brews.
  final int count;

  /// Shortest time in milliseconds.
  final int minMs;

  /// First quartile.
  final int p25Ms;

  /// Median.
  final int medianMs;

  /// Third quartile.
  final int p75Ms;

  /// Longest time.
  final int maxMs;
}

/// Bags bought in the period.
class BagsBought {
  /// Creates the figures.
  const BagsBought({
    required this.count,
    required this.priced,
    required this.total,
  });

  /// All bags bought.
  final int count;

  /// Bags with a price.
  final int priced;

  /// Sum of the prices.
  final double total;
}

/// Rated groups only, best average first.
///
/// Ties: more rated brews first, then [labelOf] A-Z ignoring case.
List<GroupStat> rankByAverage(
  List<GroupStat> rows,
  String Function(GroupStat) labelOf,
) {
  final rated = [
    for (final r in rows)
      if (r.rated > 0 && r.averageOverall != null) r,
  ];
  rated.sort((a, b) {
    final byAverage = b.averageOverall!.compareTo(a.averageOverall!);
    if (byAverage != 0) return byAverage;
    final byRated = b.rated.compareTo(a.rated);
    if (byRated != 0) return byRated;
    return compareFolded(labelOf(a), labelOf(b));
  });
  return rated;
}

/// Narrows the grouped stats queries; a null field does not filter.
/// Filters combine (AND).
class StatsFilter {
  /// Creates a filter.
  const StatsFilter({
    this.originId,
    this.methodId,
    this.roaster,
    this.processId,
    this.waterId,
    this.favoritesOnly = false,
  });

  /// No filter.
  static const none = StatsFilter();

  /// Only coffees with this origin item.
  final String? originId;

  /// Only brews made with this method.
  final String? methodId;

  /// Only coffees of this roaster, lower case (a `StatsGroup.roaster` key).
  final String? roaster;

  /// Only coffees with this process item.
  final String? processId;

  /// Only brews made with this water.
  final String? waterId;

  /// Only favourite coffees.
  final bool favoritesOnly;

  /// Whether the filter narrows the coffees (origin, roaster, process,
  /// favourites): a brew then counts its matching parts only (BL18).
  bool get hasCoffeeFilter =>
      originId != null || roaster != null || processId != null || favoritesOnly;

  /// How many fields filter.
  int get count =>
      [originId, methodId, roaster, processId, waterId].nonNulls.length +
      (favoritesOnly ? 1 : 0);

  /// This filter narrowed to the origin [id].
  StatsFilter withOrigin(String id) => StatsFilter(
    originId: id,
    methodId: methodId,
    roaster: roaster,
    processId: processId,
    waterId: waterId,
    favoritesOnly: favoritesOnly,
  );

  /// This filter with the water [id] (null = any water).
  StatsFilter withWater(String? id) => StatsFilter(
    originId: originId,
    methodId: methodId,
    roaster: roaster,
    processId: processId,
    waterId: id,
    favoritesOnly: favoritesOnly,
  );

  /// This filter with only favourite coffees on or off.
  StatsFilter withFavorites({required bool on}) => StatsFilter(
    originId: originId,
    methodId: methodId,
    roaster: roaster,
    processId: processId,
    waterId: waterId,
    favoritesOnly: on,
  );

  @override
  bool operator ==(Object other) =>
      other is StatsFilter &&
      other.originId == originId &&
      other.methodId == methodId &&
      other.roaster == roaster &&
      other.processId == processId &&
      other.waterId == waterId &&
      other.favoritesOnly == favoritesOnly;

  @override
  int get hashCode => Object.hash(
    originId,
    methodId,
    roaster,
    processId,
    waterId,
    favoritesOnly,
  );
}
