import 'dart:io';

import '../brew/brew_labels.dart';
import '../brew/brew_timing.dart';
import '../brew/brews_repository.dart';
import '../brew/cup_taste.dart';
import '../catalog/catalog_kind.dart';
import '../catalog/catalog_labels.dart';
import '../db/app_database.dart';
import '../equipment/method_labels.dart';
import '../l10n/l10n.dart';
import '../rating/rating.dart';
import '../rating/ratings_repository.dart';
import 'csv.dart';

/// A brew with the catalog values its CSV row needs.
class BrewCsvRow {
  /// Creates a row.
  const BrewCsvRow({
    required this.entry,
    this.coffeeItems = const [],
    this.origins = const [],
    this.flavors = const [],
  });

  /// The brew with its method, bags, coffees, grinder, recipe and rating.
  final BrewEntry entry;

  /// The catalog values linked to the coffees of the brew (union, by id).
  final List<CatalogItem> coffeeItems;

  /// The origins of the brew's coffees (altitudes, RB20).
  final List<CoffeeOrigin> origins;

  /// The flavor tags of the rating.
  final List<CatalogItem> flavors;

  /// The rating with its tags, or null when the brew is not rated.
  RatingEntry? get rating {
    final r = entry.rating;
    return r == null ? null : RatingEntry(rating: r, flavors: flavors);
  }
}

/// One CSV column: its key (the header comes from `l10n.csvColumn(key)`) and
/// how to read the cell. [numeric] cells are already formatted with
/// `csvNumber` and skip the formula-safe text rule.
class CsvColumn {
  /// Creates a column.
  const CsvColumn(this.key, this.cell, {this.numeric = false});

  /// The column key.
  final String key;

  /// The cell text of a row, or null for an empty cell.
  final String? Function(BrewCsvRow row, AppLocalizations l10n) cell;

  /// Whether the cell is a number.
  final bool numeric;
}

const String _multi = '; ';

String? _joined(Iterable<String> parts) {
  final list = parts.toList();
  return list.isEmpty ? null : list.join(_multi);
}

String? _kind(BrewCsvRow r, AppLocalizations l10n, CatalogKind kind) =>
    _joined([
      for (final i in sortCatalog([
        for (final i in r.coffeeItems)
          if (i.kind == kind) i,
      ], l10n))
        catalogLabel(l10n, i),
    ]);

/// A text per part joined `; ` (blank values left out); null when none.
String? _perPart(BrewCsvRow r, String? Function(BrewPart p) text) => _joined([
  for (final p in r.entry.parts)
    if (text(p) case final String t when t.trim().isNotEmpty) t,
]);

/// The lowest (or highest) altitude over the origins of the brew's coffees.
int? _extreme(
  BrewCsvRow r,
  int? Function(CoffeeOrigin o) value, {
  required bool min,
}) {
  final values = [
    for (final o in r.origins)
      if (value(o) case final int v) v,
  ];
  if (values.isEmpty) return null;
  return values.reduce((a, b) => (min ? a < b : a > b) ? a : b);
}

String? _grams(double? v) => v == null ? null : csvNumber(v);

/// A pour as `0:45–1:05 · 100 g` (grams only when entered, ADR-0047).
String _pour(PourInterval p, AppLocalizations l10n) => switch (p.grams) {
  final g? =>
    '${formatPourInterval(p)} · ${csvNumber(g)} ${l10n.unitGramsSuffix}',
  null => formatPourInterval(p),
};

String? _metres(int? v) => v == null ? null : csvNumber(v, decimals: 0);

String? _seconds(int? ms) =>
    ms == null ? null : csvNumber(ms ~/ 1000, decimals: 0);

String? _score(BrewCsvRow r, RatingAttribute a) {
  final s = r.rating?.scores[a];
  return s == null ? null : csvNumber(s, decimals: 0);
}

/// The columns of the brews CSV, in order (E4).
final List<CsvColumn> brewCsvColumns = [
  CsvColumn('brewedAt', (r, l) => csvDateTime(r.entry.brew.brewedAt)),
  CsvColumn('coffee', (r, l) => _perPart(r, (p) => p.coffee.name)),
  CsvColumn('roaster', (r, l) => _perPart(r, (p) => p.coffee.roaster)),
  CsvColumn('coffeeGrams', (r, l) => _perPart(r, (p) => csvNumber(p.grams))),
  CsvColumn('origin', (r, l) => _kind(r, l, CatalogKind.origin)),
  CsvColumn('species', (r, l) => _kind(r, l, CatalogKind.species)),
  CsvColumn('process', (r, l) => _kind(r, l, CatalogKind.process)),
  CsvColumn('roastLevel', (r, l) => _kind(r, l, CatalogKind.roastLevel)),
  CsvColumn('variety', (r, l) => _kind(r, l, CatalogKind.variety)),
  CsvColumn(
    'altitudeMin',
    (r, l) => _metres(_extreme(r, (o) => o.altitudeMinM, min: true)),
    numeric: true,
  ),
  CsvColumn(
    'altitudeMax',
    (r, l) => _metres(_extreme(r, (o) => o.altitudeMaxM, min: false)),
    numeric: true,
  ),
  CsvColumn(
    'roastDate',
    (r, l) => _perPart(r, (p) {
      final d = p.lot.roastDate;
      return d == null ? null : csvDate(d);
    }),
  ),
  CsvColumn('method', (r, l) => methodLabel(l, r.entry.method)),
  CsvColumn('recipe', (r, l) => r.entry.recipe?.name),
  CsvColumn('grinder', (r, l) => r.entry.grinder?.name),
  CsvColumn('grindSetting', (r, l) => r.entry.brew.grindSetting),
  CsvColumn('grindClicks', (r, l) {
    final c = r.entry.brew.grindClicks;
    return c == null ? null : csvNumber(c, decimals: 2);
  }, numeric: true),
  CsvColumn('grindRpm', (r, l) {
    final rpm = r.entry.brew.grindRpm;
    return rpm == null ? null : csvNumber(rpm, decimals: 0);
  }, numeric: true),
  CsvColumn('brewWater', (r, l) => r.entry.water?.name),
  CsvColumn('dose', (r, l) => _grams(r.entry.brew.doseGrams), numeric: true),
  CsvColumn('water', (r, l) => _grams(r.entry.brew.waterGrams), numeric: true),
  CsvColumn(
    'yield',
    (r, l) => _grams(r.entry.brew.beverageGrams),
    numeric: true,
  ),
  CsvColumn('tdsPercent', (r, l) {
    final tds = r.entry.brew.tdsPercent;
    return tds == null ? null : csvNumber(tds, decimals: 2);
  }, numeric: true),
  CsvColumn('extractionYield', (r, l) {
    final ey = brewEntryExtraction(r.entry);
    return ey == null ? null : csvNumber(ey, decimals: 1);
  }, numeric: true),
  CsvColumn('ratio', (r, l) {
    final ratio = brewEntryRatio(r.entry);
    return ratio == null ? null : csvNumber(ratio);
  }, numeric: true),
  CsvColumn('temperature', (r, l) {
    final t = r.entry.brew.waterTempC;
    return t == null ? null : csvNumber(t, decimals: 0);
  }, numeric: true),
  CsvColumn(
    'totalTime',
    (r, l) => _seconds(r.entry.brew.totalTimeMs),
    numeric: true,
  ),
  CsvColumn(
    'bloomPourEnd',
    (r, l) => _seconds(r.entry.brew.bloomPourEndMs),
    numeric: true,
  ),
  CsvColumn(
    'bloomPourGrams',
    (r, l) => _grams(r.entry.brew.bloomPourGrams),
    numeric: true,
  ),
  CsvColumn(
    'bloomEnd',
    (r, l) => _seconds(r.entry.brew.bloomEndMs),
    numeric: true,
  ),
  CsvColumn(
    'pours',
    (r, l) => _joined([for (final p in r.entry.brew.pours) _pour(p, l)]),
  ),
  CsvColumn(
    'drawdown',
    (r, l) => _seconds(r.entry.brew.timing.drawdownMs),
    numeric: true,
  ),
  CsvColumn('brewNotes', (r, l) => r.entry.brew.notes),
  CsvColumn('quickTaste', (r, l) {
    final taste = parseCupTaste(r.entry.brew.quickTaste);
    return taste == null ? null : l.quickTasteLabel(taste.name);
  }),
  CsvColumn('overall', (r, l) {
    final rating = r.entry.rating;
    return rating == null ? null : csvNumber(rating.overall, decimals: 0);
  }, numeric: true),
  for (final a in RatingAttribute.values)
    CsvColumn(a.name, (r, l) => _score(r, a), numeric: true),
  CsvColumn(
    'flavors',
    (r, l) => _joined([
      for (final i in sortCatalog(r.flavors, l)) catalogLabel(l, i),
    ]),
  ),
  CsvColumn('ratingNotes', (r, l) => r.entry.rating?.notes),
  CsvColumn('brewId', (r, l) => r.entry.brew.id),
];

/// Writes the BOM, the header and one record per row to [sink], flushing as
/// it goes (no whole-file string). Rows are written in the order given.
Future<void> writeBrewsCsv(
  IOSink sink,
  List<BrewCsvRow> rows,
  AppLocalizations l10n,
) async {
  sink.write(csvBom);
  sink.write(
    encodeCsvRow([
      for (final c in brewCsvColumns) csvText(l10n.csvColumn(c.key)),
    ]),
  );
  var written = 0;
  for (final row in rows) {
    sink.write(
      encodeCsvRow([
        for (final c in brewCsvColumns)
          c.numeric ? c.cell(row, l10n) : csvText(c.cell(row, l10n)),
      ]),
    );
    if (++written % 200 == 0) await sink.flush();
  }
  await sink.flush();
}
