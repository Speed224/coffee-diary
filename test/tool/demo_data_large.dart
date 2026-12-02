// The "large" demo profile (DEMO_PROFILE=large): two years of realistic,
// deterministic data to try Stats and the Origins map on a phone.
//
// Plan first (in memory), insert after: bags are archived only if they really
// end at 0 g, and no brew happens before its bag was bought.
import 'dart:math';

import 'package:coffee_diary/core/brew/pour_interval.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/sync/sync_ids.dart';

import '../helpers/fixtures.dart';

/// Waters of the default source (synced first, ADR-0043) the demo brews use
/// (both profiles).
final demoWaters = [
  for (final id in ['levissima', 'panna', 'san-bernardo'])
    syncLocalId(defaultSourceId, 'waters', id),
];

/// Counts the profile is built to hit (asserted by the test).
const largeBrews = 900;
const largeCoffees = 40;
const largeCustomOrigins = 3;
const largeMonths = 24;

/// What the seed produced, to assert without re-reading the database.
class LargeSummary {
  LargeSummary({
    required this.bags,
    required this.builtInOrigins,
    required this.brewedOrigins,
    required this.methods,
    required this.rated,
    required this.unstocked,
  });
  final int bags;
  final Set<String> builtInOrigins;

  /// Origins of the coffees that were really brewed.
  final Set<String> brewedOrigins;
  final Set<String> methods;
  final int rated;

  /// Brews with no bag (must be 0: a bag is always open).
  final int unstocked;
}

/// Built-in origins, big producers first, then the small countries (dots).
const _origins = [
  ('BR', 'Brazil'),
  ('CO', 'Colombia'),
  ('ET', 'Ethiopia'),
  ('KE', 'Kenya'),
  ('GT', 'Guatemala'),
  ('HN', 'Honduras'),
  ('PE', 'Peru'),
  ('CR', 'Costa Rica'),
  ('ID', 'Sumatra'),
  ('MX', 'Mexico'),
  ('NI', 'Nicaragua'),
  ('SV', 'El Salvador'),
  ('PA', 'Panama'),
  ('RW', 'Rwanda'),
  ('BI', 'Burundi'),
  ('JM', 'Jamaica'),
  ('YE', 'Yemen'),
  ('TL', 'Timor-Leste'),
  ('MW', 'Malawi'),
  ('UG', 'Uganda'),
  ('TZ', 'Tanzania'),
  ('IN', 'India'),
  ('VN', 'Vietnam'),
  ('BO', 'Bolivia'),
  ('EC', 'Ecuador'),
  ('DO', 'Dominican Rep.'),
  ('PG', 'Papua New Guinea'),
  ('CD', 'DR Congo'),
  ('ZM', 'Zambia'),
  ('HT', 'Haiti'),
];
const _customOrigins = ['Hawaii', 'Bali', 'Galapagos'];
const _processes = [
  'washed', 'natural', 'honey', 'anaerobic', 'pulpedNatural', 'wetHulled', //
];
const _varieties = [
  'bourbon', 'gesha', 'sl28', 'caturra', 'typica', 'sidra', 'catuai', //
  'pacamara', 'sl34', 'castillo',
];
const _roastLevels = ['light', 'mediumLight', 'medium', 'mediumLight', 'dark'];
const _roasters = [
  'Terra Alta', 'Fornace', 'Nord Roasters', 'Casa Moka', 'Torrefazione Sud',
  'Bean Lab', 'Cima', 'Officina del Caffe', //
];

/// Flavor tags that fit a process, to make the flavor stats meaningful.
const _flavorPools = {
  'washed': ['lemon', 'bergamot', 'peach', 'jasmine', 'apple', 'honey'],
  'natural': ['blueberry', 'strawberry', 'mango', 'winey', 'cherry', 'cocoa'],
  'honey': ['caramel', 'orange', 'brownSugar', 'peach', 'plum', 'honey'],
  'anaerobic': ['passionFruit', 'winey', 'grape', 'cinnamon', 'cherry'],
  'pulpedNatural': ['chocolate', 'hazelnut', 'caramel', 'orange', 'plum'],
  'wetHulled': ['tobacco', 'darkChocolate', 'cedar', 'spices', 'molasses'],
};

/// A brew method's recipe ranges. [grinder] indexes the grinder list.
class _Spec {
  const _Spec(
    this.key,
    this.weight, {
    required this.dose,
    required this.ratio,
    required this.secs,
    required this.clicks,
    required this.grinder,
    this.temp,
    this.beverage = false,
    this.pours = false,
    this.bloom = false,
  });
  final String key;
  final double weight;
  final (int, int) dose;
  final double ratio; // water (or beverage) grams per gram of coffee
  final (int, int) secs;
  final (int, int) clicks;
  final int grinder;
  final (int, int)? temp;
  final bool beverage;
  final bool pours;
  final bool bloom;
}

const _specs = [
  _Spec(
    'v60',
    0.30,
    dose: (14, 18),
    ratio: 16.5,
    secs: (150, 230),
    clicks: (20, 26),
    grinder: 0,
    temp: (92, 96),
    pours: true,
    bloom: true, //
  ),
  _Spec(
    'espresso',
    0.22,
    dose: (17, 19),
    ratio: 2.1,
    secs: (24, 32),
    clicks: (4, 8),
    grinder: 1,
    temp: (92, 95),
    beverage: true, //
  ),
  _Spec(
    'aeropress',
    0.11,
    dose: (15, 17),
    ratio: 14,
    secs: (90, 150),
    clicks: (14, 20),
    grinder: 2,
    temp: (85, 92),
    bloom: true, //
  ),
  _Spec(
    'chemex',
    0.08,
    dose: (28, 32),
    ratio: 16.5,
    secs: (220, 300),
    clicks: (24, 30),
    grinder: 0,
    temp: (93, 96),
    pours: true,
    bloom: true, //
  ),
  _Spec(
    'frenchPress',
    0.07,
    dose: (28, 32),
    ratio: 15.5,
    secs: (225, 255),
    clicks: (22, 27),
    grinder: 1,
    temp: (94, 96), //
  ),
  _Spec(
    'moka',
    0.09,
    dose: (16, 18),
    ratio: 8.5,
    secs: (180, 300),
    clicks: (9, 13),
    grinder: 1, //
  ),
  _Spec(
    'siphon',
    0.02,
    dose: (18, 22),
    ratio: 15,
    secs: (100, 140),
    clicks: (18, 24),
    grinder: 0,
    temp: (88, 92), //
  ),
  _Spec(
    'hoop',
    0.02,
    dose: (14, 16),
    ratio: 16,
    secs: (120, 200),
    clicks: (18, 24),
    grinder: 0,
    temp: (90, 94), //
  ),
  // Cold brew weight depends on the season (see _weightOf).
  _Spec(
    'coldBrew',
    0.0,
    dose: (38, 42),
    ratio: 10,
    secs: (43200, 57600),
    clicks: (22, 28),
    grinder: 1, //
  ),
];

double _weightOf(_Spec s, DateTime day) {
  if (s.key != 'coldBrew') return s.weight;
  return day.month >= 6 && day.month <= 8 ? 0.07 : 0.004;
}

class _PlannedBrew {
  _PlannedBrew(this.at, this.spec, this.dose, this.lot);
  final DateTime at;
  final _Spec spec;
  double dose;
  final int lot;
  bool useRecipe = false;
}

Future<LargeSummary> seedLarge(AppDatabase db, DateTime end) async {
  final rnd = Random(2026);
  final fx = Fixtures(db);
  final catalog = CatalogRepository(db);
  final start = DateTime.utc(end.year, end.month - largeMonths, end.day);
  final days = end.difference(start).inDays;

  // Coffees: 30 distinct built-in origins, 3 custom ones, 7 repeats.
  final customs = [
    for (final c in _customOrigins)
      await catalog.createCustom(CatalogKind.origin, c),
  ];
  final coffees = <String>[];
  final coffeeOrigin = <String?>[]; // built-in key, null for custom
  final coffeeBias = <double>[]; // quality of the coffee, -1.5..+1.5
  final coffeeProcess = <String>[];
  for (var i = 0; i < largeCoffees; i++) {
    final custom = i >= 30 && i < 33;
    final origin = custom ? null : _origins[i < 30 ? i : i - 33].$1;
    final name = custom
        ? '${_customOrigins[i - 30]} estate'
        : '${_origins[i < 30 ? i : i - 33].$2} ${i < 30 ? 'lot' : 'reserve'}';
    final id = await fx.coffee(
      name: name,
      roaster: _roasters[i % _roasters.length],
      createdAt: start.add(Duration(days: (i * 13) - 2)),
    );
    coffees.add(id);
    coffeeOrigin.add(origin);
    coffeeBias.add(rnd.nextDouble() * 3 - 1.5);
    final process = _processes[(i * 5 + 1) % _processes.length];
    coffeeProcess.add(process);
    if (custom) {
      await fx.link(id, customs[i - 30].id);
    } else {
      await fx.linkBuiltIn(id, CatalogKind.origin, origin!);
    }
    await fx.linkBuiltIn(id, CatalogKind.process, process);
    await fx.linkBuiltIn(id, CatalogKind.variety, _varieties[i % 10]);
    if (i % 3 == 0) {
      await fx.linkBuiltIn(id, CatalogKind.variety, _varieties[(i + 4) % 10]);
    }
    await fx.linkBuiltIn(id, CatalogKind.roastLevel, _roastLevels[i % 5]);
  }

  // Bags: a new one every 10 days, bought a day before the first use.
  final bagCount = days ~/ 10 + 1;
  const sizes = [250, 340, 250, 500, 340, 250, 340];
  final bagWeight = [for (var j = 0; j < bagCount; j++) sizes[j % 7]];
  final bagCoffee = [for (var j = 0; j < bagCount; j++) j % largeCoffees];
  final purchase = [
    for (var j = 0; j < bagCount; j++)
      DateTime.utc(
        start.year,
        start.month,
        start.day,
        12,
      ).add(Duration(days: j * 10 - 1)),
  ];

  // Brews per day: weekly rhythm, winter peak, some days off.
  final weights = <double>[];
  for (var d = 0; d <= days; d++) {
    final day = start.add(Duration(days: d));
    final week = switch (day.weekday) {
      DateTime.saturday => 1.4,
      DateTime.sunday => 1.55,
      DateTime.friday => 1.1,
      _ => 1.0,
    };
    final doy = day.difference(DateTime.utc(day.year)).inDays;
    final season = 1 + 0.2 * cos(2 * pi * (doy - 15) / 365);
    final off = rnd.nextDouble() < 0.07 ? 0.0 : 1.0;
    weights.add(week * season * off * (0.6 + 0.8 * rnd.nextDouble()));
  }
  final scale = largeBrews / weights.fold<double>(0, (a, b) => a + b);
  final perDay = <int>[];
  var carry = 0.5;
  for (final w in weights) {
    carry += w * scale;
    final n = carry.floor();
    perDay.add(n);
    carry -= n;
  }
  // Rounding leaves a brew or two short: put them on the busiest days.
  var missing = largeBrews - perDay.fold<int>(0, (a, b) => a + b);
  for (var d = days; missing > 0; d--) {
    if (weights[d] > 0) {
      perDay[d]++;
      missing--;
    }
  }
  while (missing < 0) {
    final d = perDay.indexOf(perDay.reduce(max));
    perDay[d]--;
    missing++;
  }

  // Plan every brew in time order and take its dose from an open bag.
  final remaining = [for (final w in bagWeight) w.toDouble()];
  final plan = <_PlannedBrew>[];
  for (var d = 0; d <= days; d++) {
    final day = start.add(Duration(days: d));
    final total = _specs.fold<double>(0, (a, s) => a + _weightOf(s, day));
    final minutes = [
      for (var n = 0; n < perDay[d]; n++)
        // Morning cups on weekdays, a later start at weekends, some afternoon.
        (rnd.nextDouble() < 0.2
                ? 14 * 60 + rnd.nextInt(180)
                : (day.weekday >= 6 ? 8 * 60 : 6 * 60 + 30) +
                      rnd.nextInt(day.weekday >= 6 ? 180 : 150)) %
            (24 * 60),
    ]..sort();
    for (final m in minutes) {
      final at = day.add(Duration(minutes: m));
      if (at.isAfter(end)) continue;
      var pick = rnd.nextDouble() * total;
      var spec = _specs.first;
      for (final s in _specs) {
        pick -= _weightOf(s, day);
        spec = s;
        if (pick <= 0) break;
      }
      var dose = (spec.dose.$1 + rnd.nextInt(spec.dose.$2 - spec.dose.$1 + 1))
          .toDouble();
      final open = [
        for (var j = 0; j < bagCount; j++)
          if (!purchase[j].isAfter(at) && remaining[j] > 0) j,
      ];
      if (open.isEmpty) {
        plan.add(_PlannedBrew(at, spec, dose, -1));
        continue;
      }
      // Mostly the oldest open bag, sometimes the next one.
      final j = open.length > 1 && rnd.nextDouble() < 0.25 ? open[1] : open[0];
      if (remaining[j] - dose < 8) dose = remaining[j];
      remaining[j] -= dose;
      plan.add(_PlannedBrew(at, spec, dose, j));
    }
  }

  // Bags: archived only when really used up.
  final lots = <String>[];
  for (var j = 0; j < bagCount; j++) {
    lots.add(
      await fx.lot(
        coffees[bagCoffee[j]],
        weight: bagWeight[j],
        archived: remaining[j] <= 0,
        threshold: 40,
        roastDate: purchase[j].subtract(const Duration(days: 3)),
        price:
            (bagWeight[j] / 250 * (11 + rnd.nextInt(13) / 2) * 2).round() / 2,
        purchaseDate: purchase[j],
        createdAt: purchase[j],
      ),
    );
  }

  // Grinders with click scales (the last one is retired and unused).
  final grinders = [
    await fx.grinder(
      name: 'Hand grinder',
      clickMin: 0,
      clickMax: 40,
      clickStep: 1,
    ),
    await fx.grinder(
      name: 'Electric grinder',
      clickMin: 1,
      clickMax: 30,
      clickStep: 0.5,
    ),
    await fx.grinder(
      name: 'Travel grinder',
      clickMin: 0,
      clickMax: 50,
      clickStep: 1,
    ),
    await fx.grinder(name: 'Old grinder', archived: true),
  ];

  // One saved recipe per method; about 4 brews in 10 follow it.
  final recipes = <String, String>{};
  final recipeOf = <String, ({double dose, double out, int? temp, int clk})>{};
  for (final s in _specs) {
    final dose = ((s.dose.$1 + s.dose.$2) / 2).roundToDouble();
    final out = (dose * s.ratio).roundToDouble();
    final temp = s.temp == null ? null : (s.temp!.$1 + s.temp!.$2) ~/ 2;
    final clk = (s.clicks.$1 + s.clicks.$2) ~/ 2;
    recipeOf[s.key] = (dose: dose, out: out, temp: temp, clk: clk);
    recipes[s.key] = await fx.recipe(
      'method:${s.key}',
      name: 'House ${s.key}',
      dose: dose,
      water: s.beverage ? null : out,
      beverage: s.beverage ? out : null,
      tempC: temp,
      grinderId: grinders[s.grinder],
      grindClicks: clk.toDouble(),
    );
  }

  // Insert the brews and their ratings (about 70% rated).
  var rated = 0;
  var unstocked = 0;
  final brewedOrigins = <String>{};
  final methods = <String>{};
  for (final (n, p) in plan.indexed) {
    final s = p.spec;
    final r = recipeOf[s.key]!;
    final follow = rnd.nextDouble() < 0.4;
    final dose = p.dose;
    final out = dose * s.ratio;
    final secs = s.secs.$1 + rnd.nextInt(s.secs.$2 - s.secs.$1 + 1);
    final total = secs * 1000;
    final temp = s.temp == null
        ? null
        : follow
        ? r.temp
        : s.temp!.$1 + rnd.nextInt(s.temp!.$2 - s.temp!.$1 + 1);
    final stepped = s.grinder == 1; // the electric scale moves by halves
    final clicks = follow
        ? r.clk.toDouble()
        : s.clicks.$1 +
              (stepped
                  ? rnd.nextInt((s.clicks.$2 - s.clicks.$1) * 2 + 1) / 2
                  : rnd.nextInt(s.clicks.$2 - s.clicks.$1 + 1).toDouble());
    final bloom = s.bloom ? 30000 + rnd.nextInt(12) * 1000 : null;
    final id = await fx.brew(
      p.lot >= 0 ? lots[p.lot] : null,
      dose,
      methodId: 'method:${s.key}',
      recipeId: follow ? recipes[s.key] : null,
      grinderId: grinders[s.grinder],
      waterId: n % 3 == 0 ? null : demoWaters[n % demoWaters.length],
      water: s.beverage ? null : out.roundToDouble(),
      beverage: s.beverage ? out.roundToDouble() : null,
      tempC: temp,
      grindClicks: clicks,
      totalTimeMs: total,
      bloomEndMs: bloom,
      bloomPourEndMs: bloom == null ? null : bloom ~/ 3,
      pours: s.pours
          ? [
              for (final (f, g) in [(0.1, 0.35), (0.45, 0.7)])
                PourInterval(
                  (bloom! + (total - bloom) * f).round(),
                  (bloom + (total - bloom) * g).round(),
                ),
            ]
          : const [],
      notes: rnd.nextDouble() < 0.06 ? 'Demo note $n' : null,
      brewedAt: p.at,
      createdAt: p.at,
    );
    methods.add(s.key);
    if (p.lot < 0) {
      unstocked++;
    } else {
      final c = bagCoffee[p.lot];
      brewedOrigins.add(coffeeOrigin[c] ?? 'custom:$c');
    }

    if (rnd.nextDouble() >= 0.7 || p.lot < 0) continue;
    rated++;
    final c = bagCoffee[p.lot];
    int score(double mean, double spread) =>
        (mean + (rnd.nextDouble() + rnd.nextDouble() - 1) * spread)
            .round()
            .clamp(1, 10);
    // Coffee quality, a little method effect and noise; some attributes
    // are left out as a real user would.
    final base = 6.6 + coffeeBias[c] + (s.key == 'v60' ? 0.3 : 0);
    final pool = _flavorPools[coffeeProcess[c]]!;
    await fx.rating(
      id,
      score(base, 2.2),
      aroma: rnd.nextDouble() < 0.85 ? score(base, 2.5) : null,
      acidity: rnd.nextDouble() < 0.8 ? score(base - 0.3, 2.8) : null,
      body: rnd.nextDouble() < 0.8 ? score(base, 2.5) : null,
      sweetness: rnd.nextDouble() < 0.6 ? score(base, 2.5) : null,
      aftertaste: rnd.nextDouble() < 0.5 ? score(base, 2.5) : null,
      flavors: {
        for (var k = 0; k < 1 + rnd.nextInt(3); k++)
          pool[rnd.nextInt(pool.length)],
      }.toList(),
      createdAt: p.at.add(const Duration(minutes: 20)),
    );
  }

  return LargeSummary(
    bags: bagCount,
    builtInOrigins: {for (final o in coffeeOrigin) ?o},
    brewedOrigins: brewedOrigins,
    methods: methods,
    rated: rated,
    unstocked: unstocked,
  );
}
