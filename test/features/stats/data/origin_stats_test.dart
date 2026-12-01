import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/features/stats/data/origin_stats.dart';
import 'package:coffee_diary/features/stats/data/stats_models.dart';
import 'package:flutter_test/flutter_test.dart';

GroupStat row(String? key, int brews, {int coffees = 1}) => GroupStat(
  key: key,
  label: null,
  detail: null,
  brews: brews,
  coffees: coffees,
  grams: 0,
  rated: 0,
  averageOverall: null,
  pricedBrews: 0,
  cost: 0,
);

CatalogItem item(String id, {String? iso, String? label}) => CatalogItem(
  id: id,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  kind: CatalogKind.origin,
  builtInKey: iso,
  label: label,
);

void main() {
  test('mapScaleClass steps', () {
    const table = {
      0: 0,
      1: 1,
      2: 1,
      3: 2,
      9: 2,
      10: 3,
      29: 3,
      30: 4,
      99: 4,
      100: 5,
      1000: 5, //
    };
    table.forEach((brews, shade) => expect(mapScaleClass(brews), shade));
  });

  test('splitOrigins separates countries, custom and unknown', () {
    final items = {
      'origin:ET': item('origin:ET', iso: 'ET'),
      'origin:CO': item('origin:CO', iso: 'CO'),
      'origin:KE': item('origin:KE', iso: 'KE'),
      'u1': item('u1', label: 'Mine'),
    };
    final rows = [
      row('origin:KE', 5),
      row('origin:ET', 12, coffees: 3),
      row('origin:CO', 5),
      row('u1', 2),
      row('gone', 9),
      row(null, 4),
    ];
    final out = splitOrigins(rows, items, (r) => r.key!);
    expect(out.countries.map((r) => r.key), [
      'origin:ET',
      'origin:CO',
      'origin:KE',
    ]);
    expect(out.countries.first.coffees, 3);
    expect(out.custom.map((r) => r.key), ['u1']);
    expect(out.unknownBrews, 4);
    expect(out.shades(MapMetric.brews), {'ET': 3, 'CO': 2, 'KE': 2});
  });
}
