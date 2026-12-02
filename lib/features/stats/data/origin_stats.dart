import '../../../core/db/app_database.dart';
import '../../../core/utils/fold.dart';
import 'stats_models.dart';

/// Lower bound of each map shade by brews: 1-2, 3-9, 10-29, 30-99, 100+.
const List<int> mapScaleSteps = [1, 3, 10, 30, 100];

/// 0 = below the first step (no data), 1..5 = the shade of [value] on
/// [steps] (brews by default).
int mapScaleClass(num value, [List<num> steps = mapScaleSteps]) =>
    steps.where((step) => value >= step).length;

/// What colours the origins map and orders its list; each metric has its own
/// fixed legend steps. The order is the UI order.
enum MapMetric {
  /// Brews in the period (default).
  brews(mapScaleSteps),

  /// Coffee used, in grams.
  grams([1, 50, 150, 500, 1500]),

  /// Distinct coffees brewed.
  coffees([1, 2, 3, 5, 10]),

  /// Mean overall score (1 to 10) of the rated brews.
  rating([1, 5, 6.5, 7.5, 8.5], decimals: 1);

  const MapMetric(this.steps, {this.decimals = 0});

  /// Lower bound of each of the five shades.
  final List<num> steps;

  /// Decimals shown in the legend ranges.
  final int decimals;

  /// The value of [row]; null when it has none (no rated brew).
  double? valueOf(GroupStat row) => switch (this) {
    MapMetric.brews => row.brews.toDouble(),
    MapMetric.grams => row.grams,
    MapMetric.coffees => row.coffees.toDouble(),
    MapMetric.rating => row.rated > 0 ? row.averageOverall : null,
  };

  /// 0 = no data, 1..5 = the shade of [row].
  int shadeOf(GroupStat row) {
    final v = valueOf(row);
    return v == null ? 0 : mapScaleClass(v, steps);
  }
}

/// Origin aggregates split for the map page.
class OriginRows {
  /// Creates the split.
  const OriginRows({
    required this.countries,
    required this.custom,
    required this.unknownBrews,
    required this.byIso,
  });

  /// Built-in origins (key = origin item id), by the metric desc, then
  /// brews desc, then label.
  final List<GroupStat> countries;

  /// Origins added by the user, same order; not on the map.
  final List<GroupStat> custom;

  /// Brews of coffees without origin, or without a bag.
  final int unknownBrews;

  /// The country rows per ISO code.
  final Map<String, GroupStat> byIso;

  /// Shade 1..5 per ISO code under [metric]; countries without data are
  /// absent (plain land, not tappable).
  Map<String, int> shades(MapMetric metric) => {
    for (final e in byIso.entries)
      if (metric.shadeOf(e.value) > 0) e.key: metric.shadeOf(e.value),
  };
}

/// Splits origin-group [rows] into countries, custom origins and the unknown
/// row; [originsById] resolves a row key to its catalog item (rows whose item
/// is missing are dropped). Rows are ordered by [metric].
OriginRows splitOrigins(
  List<GroupStat> rows,
  Map<String, CatalogItem> originsById,
  String Function(GroupStat) labelOf, {
  MapMetric metric = MapMetric.brews,
}) {
  final countries = <GroupStat>[];
  final custom = <GroupStat>[];
  final byIso = <String, GroupStat>{};
  var unknown = 0;
  for (final r in rows) {
    final key = r.key;
    if (key == null) {
      unknown += r.brews;
      continue;
    }
    final item = originsById[key];
    if (item == null) continue;
    final iso = item.builtInKey;
    if (iso == null) {
      custom.add(r);
    } else {
      countries.add(r);
      byIso[iso] = r;
    }
  }
  int order(GroupStat a, GroupStat b) {
    final va = metric.valueOf(a) ?? double.negativeInfinity;
    final vb = metric.valueOf(b) ?? double.negativeInfinity;
    var c = vb.compareTo(va);
    if (c == 0) c = b.brews.compareTo(a.brews);
    return c != 0 ? c : compareFolded(labelOf(a), labelOf(b));
  }

  return OriginRows(
    countries: countries..sort(order),
    custom: custom..sort(order),
    unknownBrews: unknown,
    byIso: byIso,
  );
}
