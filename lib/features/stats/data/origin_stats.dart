import '../../../core/db/app_database.dart';
import 'stats_models.dart';

/// Lower bound of each map shade: 1-2, 3-9, 10-29, 30-99, 100+ brews.
const List<int> mapScaleSteps = [1, 3, 10, 30, 100];

/// 0 = no brews, 1..5 = the shade of [brews].
int mapScaleClass(int brews) =>
    mapScaleSteps.where((step) => brews >= step).length;

/// Origin aggregates split for the map page.
class OriginRows {
  /// Creates the split.
  const OriginRows({
    required this.countries,
    required this.custom,
    required this.unknownBrews,
    required this.brewsByIso,
  });

  /// Built-in origins (key = origin item id), brews desc then label.
  final List<GroupStat> countries;

  /// Origins added by the user, same order; not on the map.
  final List<GroupStat> custom;

  /// Brews of coffees without origin, or without a bag.
  final int unknownBrews;

  /// Brews per ISO code, for the painter.
  final Map<String, int> brewsByIso;
}

/// Splits origin-group [rows] into countries, custom origins and the unknown
/// row; [originsById] resolves a row key to its catalog item (rows whose item
/// is missing are dropped).
OriginRows splitOrigins(
  List<GroupStat> rows,
  Map<String, CatalogItem> originsById,
  String Function(GroupStat) labelOf,
) {
  final countries = <GroupStat>[];
  final custom = <GroupStat>[];
  final byIso = <String, int>{};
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
      byIso[iso] = r.brews;
    }
  }
  int byBrews(GroupStat a, GroupStat b) {
    final c = b.brews.compareTo(a.brews);
    return c != 0
        ? c
        : labelOf(a).toLowerCase().compareTo(labelOf(b).toLowerCase());
  }

  return OriginRows(
    countries: countries..sort(byBrews),
    custom: custom..sort(byBrews),
    unknownBrews: unknown,
    brewsByIso: byIso,
  );
}
