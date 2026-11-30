import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/features/stats/data/stats_period.dart';
import 'package:drift/drift.dart' show Value;

import 'fixtures.dart';

/// "Today" of [statsFixture]: Wednesday 2026-11-25, local noon.
final DateTime statsNow = DateTime(2026, 11, 25, 12);

/// One brew [statsFixture] inserted, so tests can compute expectations
/// without the SQL under test.
class SeedBrew {
  /// Creates a record.
  const SeedBrew({
    required this.id,
    required this.at,
    required this.dose,
    required this.method,
    this.lot,
    this.coffee,
    this.overall,
    this.timeMs,
  });

  /// Brew id.
  final String id;

  /// Local brew time.
  final DateTime at;

  /// Dose in grams.
  final double dose;

  /// Method id.
  final String method;

  /// Bag id, null for "no bag".
  final String? lot;

  /// Coffee id, null for "no bag".
  final String? coffee;

  /// Overall score, null when not rated.
  final int? overall;

  /// Total time, null when untimed.
  final int? timeMs;
}

/// The rows [statsFixture] inserted.
class StatsData {
  /// Creates the record.
  StatsData({
    required this.kenya,
    required this.colombia,
    required this.house,
    required this.kenyaLot,
    required this.colombiaLot,
    required this.houseLot,
    required this.customOrigin,
    required this.brews,
  });

  /// Coffee "Kenya AA", roaster "Rossi", origin KE.
  final String kenya;

  /// Coffee "Huila", roaster "rossi" (lower case), origin CO.
  final String colombia;

  /// Coffee "House blend", no roaster, custom origin "Backyard".
  final String house;

  /// Bag of [kenya]: 250 g, price 20.
  final String kenyaLot;

  /// Bag of [colombia]: 500 g, price 30.
  final String colombiaLot;

  /// Bag of [house]: 250 g, no price.
  final String houseLot;

  /// The custom origin item (id and label "Backyard").
  final CatalogItem customOrigin;

  /// Every brew, oldest first.
  final List<SeedBrew> brews;

  /// Brews of the calendar month [month] of 2026.
  Iterable<SeedBrew> inMonth(int month) =>
      brews.where((b) => b.at.year == 2026 && b.at.month == month);
}

/// Realistic multi-month data: Jan-Nov 2026, four brews a month (days 3, 10,
/// 17, 24 at 08:00 local) over three methods, three coffees with mixed prices
/// and origins, partial ratings and partial timing, one in four brews with no
/// bag. Pair it with [statsNow].
Future<StatsData> statsFixture(Fixtures fx) async {
  final kenya = await fx.coffee(name: 'Kenya AA', roaster: 'Rossi');
  final colombia = await fx.coffee(name: 'Huila', roaster: 'rossi');
  final house = await fx.coffee(name: 'House blend');
  await fx.linkBuiltIn(kenya, CatalogKind.origin, 'KE');
  await fx.linkBuiltIn(colombia, CatalogKind.origin, 'CO');
  final origin = CatalogItemsCompanion.insert(
    id: 'origin:custom-backyard',
    kind: CatalogKind.origin,
    label: const Value('Backyard'),
    createdAt: fixtureTime,
    updatedAt: fixtureTime,
  );
  await fx.db.into(fx.db.catalogItems).insert(origin);
  await fx.link(house, 'origin:custom-backyard');
  final kenyaLot = await fx.lot(kenya, weight: 250, price: 20);
  final colombiaLot = await fx.lot(
    colombia,
    weight: 500,
    price: 30,
    purchaseDate: DateTime.utc(2026, 5, 2),
  );
  final houseLot = await fx.lot(house, weight: 250);
  final lots = <(String?, String?)>[
    (kenyaLot, kenya),
    (colombiaLot, colombia),
    (houseLot, house),
    (null, null),
  ];
  const methods = ['method:v60', 'method:espresso', 'method:aeropress'];
  final brews = <SeedBrew>[];
  var i = 0;
  for (var month = 1; month <= 11; month++) {
    for (final day in const [3, 10, 17, 24]) {
      final at = DateTime(2026, month, day, 8);
      final (lot, coffee) = lots[i % 4];
      final dose = 15.0 + i % 4;
      final method = methods[i % 3];
      final time = i.isEven ? 120000 + i * 1000 : null;
      final overall = i % 3 == 0 ? null : 5 + i % 5;
      final id = await fx.brew(
        lot,
        dose,
        methodId: method,
        brewedAt: at.toUtc(),
        totalTimeMs: time,
      );
      if (overall != null) await fx.rating(id, overall);
      brews.add(
        SeedBrew(
          id: id,
          at: at,
          dose: dose,
          method: method,
          lot: lot,
          coffee: coffee,
          overall: overall,
          timeMs: time,
        ),
      );
      i++;
    }
  }
  final item = await (fx.db.select(
    fx.db.catalogItems,
  )..where((t) => t.id.equals('origin:custom-backyard'))).getSingle();
  return StatsData(
    kenya: kenya,
    colombia: colombia,
    house: house,
    kenyaLot: kenyaLot,
    colombiaLot: colombiaLot,
    houseLot: houseLot,
    customOrigin: item,
    brews: brews,
  );
}

/// The `months12` range of [statsNow] (Dec 2025 - Nov 2026).
StatsRange statsFixtureRange() => statsRange(
  StatsPeriod.months12,
  now: statsNow,
  firstDayOfWeek: DateTime.monday,
)!;

/// Built-in origin item id helper for expectations.
String originId(String key) =>
    CatalogRepository.builtInId(CatalogKind.origin, key);
