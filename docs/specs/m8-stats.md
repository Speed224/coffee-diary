# M8 — Statistics (spec)

Owner: **Arturo** · F8 · Branch `feat/m8-stats` (off `main` after M7 is merged) · ADR-0007 (text dates),
ADR-0008 (catalog), ADR-0010 (row JSON), ADR-0013 (brew timing), ADR-0015 (ratings), ADR-0020 (export steps),
**ADR-0025** (SQL aggregates over local buckets, `brews_brewed_at` index), **ADR-0026** (own painters).

Assumes M3–M7 landed as in their specs: schema **v6**; `brews` with `methodId`, `lotId?`, `doseGrams`,
`totalTimeMs?`, `brewedAt`; `ratings` keyed by `brewId` with `overall` 1–10; one origin link per coffee in
`coffee_catalog_items` (kind `origin`); `lots.price?`/`weightGrams`/`purchaseDate?`; M3's
`methodLabel`, `methodIconData`, `brewMethodsProvider`; M4's `formatBrewDuration` (`core/utils/durations.dart`)
and `brewNoLot`; M6's `exportSteps` and export fixtures (M7 added `exportSteps[5]`); test helpers
`pumpCoffeeDiary`, `usePhoneView`, `test/helpers/fixtures.dart`.

Goal: a **Stats** tab answers "how much do I brew, what do I like, how long do my brews take, what does it
cost" for a chosen period — fully offline, live, readable with one hand, in both languages, in light and
dark, with screen-reader access. No new dependency; nothing new is stored except one index.

## 0. Product decisions (owner delegated until the first final version)
Each item is a **Coordinator decision — validate at final test**.

| # | Decision |
|---|---|
| ST1 | **Stats is a 4th tab**: Diary · Stock · **Stats** · Settings. No FAB on it (nothing to add). Not inside Diary: that would need inner top tabs or an app-bar action, both out of thumb reach, and would mix a list with a FAB and read-only charts. |
| ST2 | **Floating filters button** (rc.7 owner feedback: a small icon-only FAB on the handed side above the nav bar, grey with no filter on, primary container with a count badge when the period differs from 12m or a method/roaster/process filter is on; tooltip "12m · Filters") opening `StatsFiltersSheet`, which also filters by method, roaster and process (supersedes the full-width "period · Filters" bar). Period, one row of chips: **1d · 3d · 7d · 1m** (one bar per day; 1m = 30 days) · **3m · 6m** (per week: 13 / 26 weeks) · **9m · 12m** (per calendar month; 12m default) · **All** (per month; per year when the history is longer than 24 months). The choice is shared with the origins map (M10) and is not remembered after the app is closed. |
| ST3 | **Calendar:** periods follow the phone's local calendar; weeks start on the language's first day of the week (Monday in Italian, Sunday in US English). The current week/month is included even though it is not over. |
| ST4 | **Summary tiles** at the top: Brews · Coffee used · Average score ("12 rated") · Cost (only when at least one brew in the period used a bag with a price). |
| ST5 | **Consumption card:** bar chart, switch **Grams / Brews** (default Grams). Tapping a bar shows its value under the title ("Week of 3 Nov: 120 g · 8 brews"); the latest bar is selected at first. |
| ST6 | **Average score card** — "best rated" is this card: groups **Coffee** (default) · **Method** · **Origin** · **Roaster**, best average first (ties: more ratings first, then name). Each row: name, a bar out of 10, the average with one decimal, "N rated". Top 5, then "Show all (N)". Only rated brews count. Brews without a bag → "No bag"; coffee without origin/roaster → "Not set". A coffee row opens the coffee. Roasters are grouped ignoring upper/lower case (ASCII only: SQLite `LOWER()` does not fold accented letters). |
| ST7 | **Brew time card:** one row per method with timed brews in the period (most timed brews first): median (big), "middle half 2:10–3:20", "N brews", and a small bar showing min–max with the middle half and the median. Each row has its own scale (an espresso and a cold brew can't share one axis). |
| ST8 | **Spending card:** "Coffee brewed" = sum of dose × bag price ÷ bag weight over brews with a priced bag, with "0.62 per brew" and "31 of 40 brews have a priced bag" when not all do; "Bags bought" = count and total price of bags bought in the period (purchase date, else the day the bag was added). **No currency symbol** (prices are plain numbers, F2). No prices at all → one hint "Add a price to your bags to see costs." |
| ST9 | **Empty states:** no brews at all → empty state "No statistics yet / Log a brew to see your statistics." (no filters bar). A period with no brews → "No brews in this period" with the filters bar still there. A card without data (no ratings, no timed brews) shows a one-line hint instead of its content. |
| ST10 | **Units:** under 1,000 g in grams ("850 g", "18.5 g"); from 1,000 g in kilograms with one decimal ("1.2 kg"). Scores with one decimal. Times as `m:ss` / `h:mm:ss`. Numbers and dates in the app language's format. |
| ST11 | **Live:** saving, editing or deleting a brew, rating or bag updates the tab without leaving it. |
| ST12 | **Not in M8:** diary filters/search move to after M10 (M4 §6, M5 §6); custom date ranges; comparisons between periods; per-attribute averages. |

## 1. Dependencies
**None** (ADR-0026). `intl` (present) formats numbers and dates. No permission, no asset.

## 2. Data (Sergio)

### 2.1 Schema v7 — `lib/core/db/` (ADR-0025)
- `tables/brews_table.dart`: add `@TableIndex(name: 'brews_brewed_at', columns: {#brewedAt})`.
- `app_database.dart`: `schemaVersion => 7`; `from6To7: (m, schema) async => m.create(schema.brewsBrewedAt)`.
- Run `dart run drift_dev make-migrations`; commit `drift_schema_v7.json`, the steps file and
  `test/drift/app_database/**`. CI drift step passes unchanged.
- `lib/core/export/export_migrations.dart`: `exportSteps[6] = _same` + a v6 fixture test. `data.json`
  `schemaVersion` = 7. **No new array, no new field**; the period choice is not persisted (ST2).

### 2.2 Clock — `lib/core/utils/clock.dart`
`final nowProvider = Provider<DateTime Function()>((ref) => DateTime.now);` — overridden in tests. M4–M7 inject
`now` into repositories/services instead and add no app-wide provider; never import M4's `BrewClock`
(`features/brew/ui/timer/`, timer-specific).

### 2.3 Periods — `lib/features/stats/data/stats_period.dart` (pure Dart)
```dart
enum StatsPeriod { d1, d3, d7, m1, m3, m6, m9, m12, all } // (bucket, count); ARB select statsPeriod; UI order
enum StatsBucket { day, week, month, year }
enum StatsMetric { grams, brews }             // ARB select statsMetric
/// Ascending local bucket edges; edges.length = buckets + 1. Value equality (used as a provider key).
class StatsRange {
  const StatsRange({required this.bucket, required this.edges});
  final StatsBucket bucket;
  final List<DateTime> edges;
  DateTime get from => edges.first;
  DateTime get to => edges.last;              // exclusive
  int get length => edges.length - 1;
}
/// [firstDayOfWeek] is a `DateTime.weekday` (1 = Monday … 7 = Sunday). Null when [period] is `all` and
/// there is no brew.
StatsRange? statsRange(StatsPeriod period, {required DateTime now, required int firstDayOfWeek, DateTime? firstBrewAt});
const int maxMonthBuckets = 24;
```
- Every edge is built with the local `DateTime(y, m, d)` / `DateTime(y, m)` / `DateTime(y)` constructors
  (DST safe: every edge is local midnight). Never `add(Duration(days: 7))`.
- Every period but `all` is `count` buckets of `bucket`, the current one included (rc.7): the start of the
  current bucket (day: local midnight; week: minus `(now.weekday − firstDayOfWeek) mod 7` days; month: the 1st)
  shifted by k buckets for k = 1 − count … 1 (`_lastBuckets`, one function for every period and `all`).
  d1/d3/d7/m1 = 1/3/7/30 days, m3/m6 = 13/26 weeks, m9/m12 = 9/12 months. Not persisted nor exported, so the
  rename from `weeks12`/`months12` needs no mapping.
- `all`: `first = min(firstBrewAt.toLocal(), now)`; months from `DateTime(first.year, first.month)` to
  `DateTime(now.year, now.month + 1)`; if that is more than `maxMonthBuckets` buckets → years
  `DateTime(first.year + k)` … `DateTime(now.year + 1)`.
- UI maps `MaterialLocalizations.firstDayOfWeekIndex` (0 = Sunday) to a weekday: `i == 0 ? 7 : i`.

### 2.4 Models — `lib/features/stats/data/stats_models.dart` (pure Dart)
```dart
/// One aggregate row: the whole period (key null, one row) or one group.
class GroupStat {
  final String? key;        // coffee id | method id | origin item id | lower-case roaster; null = no bag / not set
  final String? label;      // coffee name | roaster as typed; null for method and origin (labelled from their rows)
  final String? detail;     // coffee: roaster
  final int brews; final int coffees;        // coffees = distinct coffees brewed (M10 map rows)
  final double grams;
  final int rated; final double? averageOverall;
  final int pricedBrews; final double cost;   // cost over priced brews only
}
class BucketStat { final int index; final int brews; final double grams; }
class TimeStat { final String methodId; final int count; final int minMs, p25Ms, medianMs, p75Ms, maxMs; }
class BagsBought { final int count; final int priced; final double total; }
/// Rated groups only, best average first; ties: more rated first, then [labelOf] A–Z (case-insensitive).
List<GroupStat> rankByAverage(List<GroupStat> rows, String Function(GroupStat) labelOf);
```
All `const` constructors with named required params; `==`/`hashCode` not needed.

### 2.5 Repository — `lib/features/stats/data/stats_repository.dart` (ADR-0025)
```dart
enum StatsGroup { coffee, method, origin, roaster } // ARB select statsGroup; UI order
class StatsRepository {
  StatsRepository(AppDatabase db);
  Stream<DateTime?> watchFirstBrewAt();                          // MIN(brewed_at)
  Stream<GroupStat> watchTotals(StatsRange r);                   // always exactly one row
  Stream<List<GroupStat>> watchGroups(StatsGroup g, StatsRange r, {String? originId});
  Stream<List<BucketStat>> watchConsumption(StatsRange r);      // r.length rows, index ascending, zeros included
  Stream<List<TimeStat>> watchBrewTimes(StatsRange r);
  Stream<BagsBought> watchBagsBought(StatsRange r);
}
```
- Only this file holds stats SQL. All via `customSelect(sql, variables:, readsFrom:).watch()`; bounds are
  `Variable<DateTime>(edge.toUtc())`, never formatted strings; no `strftime`/`'localtime'` anywhere.
- **One private grouped builder** `_groups({String? keySql, String? labelSql, String? detailSql, String? originId})`
  used by `watchTotals` (no key → no `GROUP BY`, so an empty period still returns one zero row) and
  `watchGroups`. The fragments live on `StatsGroup` as `const` fields (data, not branches):

  | Group | key | label | detail |
  |---|---|---|---|
  | coffee | `c.id` | `c.name` | `c.roaster` |
  | method | `b.method_id` | — | — |
  | origin | `o.item_id` | — | — |
  | roaster | `LOWER(c.roaster)` | `MIN(c.roaster)` | — |

  ```sql
  SELECT {key} AS k, {label} AS label, {detail} AS detail,
         COUNT(*) AS brews, COUNT(DISTINCT c.id) AS coffees, TOTAL(b.dose_grams) AS grams,
         COUNT(r.brew_id) AS rated, AVG(r.overall) AS avg_overall,
         COUNT(l.price) AS priced, TOTAL(b.dose_grams * l.price / l.weight_grams) AS cost
  FROM brews b
  LEFT JOIN lots l ON l.id = b.lot_id
  LEFT JOIN coffees c ON c.id = l.coffee_id
  LEFT JOIN ratings r ON r.brew_id = b.id
  LEFT JOIN coffee_catalog_items o ON o.coffee_id = c.id
        AND o.item_id IN (SELECT id FROM catalog_items WHERE kind = 'origin')
  WHERE b.brewed_at >= ?1 AND b.brewed_at < ?2 [AND o.item_id = ?3]
  [GROUP BY k]
  ```
  `readsFrom`: brews, lots, coffees, ratings, coffeeCatalogItems, catalogItems.
- `watchConsumption`: `WITH bk(i, s, e) AS (VALUES (?, ?, ?), …) SELECT bk.i, COUNT(b.id), TOTAL(b.dose_grams)
  FROM bk LEFT JOIN brews b ON b.brewed_at >= bk.s AND b.brewed_at < bk.e GROUP BY bk.i ORDER BY bk.i`
  (≤ 53 rows → ≤ 159 variables).
- `watchBrewTimes`: nearest-rank quartiles with window functions (ADR-0025):
  ```sql
  SELECT method_id, n, MIN(t), MAX(CASE WHEN rn = (n + 3) / 4 THEN t END),
         MAX(CASE WHEN rn = (n + 1) / 2 THEN t END), MAX(CASE WHEN rn = (3 * n + 3) / 4 THEN t END), MAX(t)
  FROM (SELECT method_id, total_time_ms AS t,
               ROW_NUMBER() OVER (PARTITION BY method_id ORDER BY total_time_ms) AS rn,
               COUNT(*) OVER (PARTITION BY method_id) AS n
        FROM brews WHERE total_time_ms IS NOT NULL AND brewed_at >= ?1 AND brewed_at < ?2)
  GROUP BY method_id, n
  ```
- `watchBagsBought`: `COUNT(*)`, `COUNT(price)`, `TOTAL(price)` from `lots` where
  `(purchase_date IS NOT NULL AND purchase_date >= ?1 AND purchase_date < ?2) OR (purchase_date IS NULL AND
  created_at >= ?3 AND created_at < ?4)`; ?1/?2 are the date-only `DateTime.utc(y, m, d)` of the local edges
  (date-only rule), ?3/?4 the UTC instants. Archived bags count.
- **Performance AC (ADR-0025):** `EXPLAIN QUERY PLAN` of `_groups` and `watchConsumption` mentions
  `brews_brewed_at`; with a 10,000-brew fixture every query returns in < 1 s on CI (loose bound against
  accidental O(n²); real budget checked on device, §7).

### 2.6 Providers — `lib/features/stats/ui/stats_providers.dart`
```dart
final statsRepositoryProvider = Provider((ref) => StatsRepository(ref.watch(appDatabaseProvider)));
final statsPeriodProvider = NotifierProvider<StatsPeriodController, StatsPeriod>(StatsPeriodController.new); // default StatsPeriod.initial (m12), in memory
final firstBrewAtProvider = StreamProvider<DateTime?>(…watchFirstBrewAt());
/// Key = firstDayOfWeek. AsyncValue because `all` waits for the first brew time.
final statsRangeProvider = Provider.autoDispose.family<AsyncValue<StatsRange?>, int>(…); // reads nowProvider once per build
final statsTotalsProvider = StreamProvider.autoDispose.family<GroupStat, StatsRange>(…);
final consumptionProvider = StreamProvider.autoDispose.family<List<BucketStat>, StatsRange>(…);
final groupStatsProvider = StreamProvider.autoDispose.family<List<GroupStat>, ({StatsGroup group, StatsRange range, String? originId})>(…);
final brewTimesProvider = StreamProvider.autoDispose.family<List<TimeStat>, StatsRange>(…);
final bagsBoughtProvider = StreamProvider.autoDispose.family<BagsBought, StatsRange>(…);
```
`StatsScreen` invalidates `statsRangeProvider` on `AppLifecycleState.resumed` (a day may have passed).

## 3. UI

### 3.1 Kit — `lib/features/stats/ui/charts/` (Dario; ADR-0026)
- `chart_style.dart`: `ChartStyle.of(BuildContext)` — the only place charts and the M10 map read colors and
  text styles: `bar` = `secondary`, `barSelected` = `tertiary`, `track` = `surfaceContainerHighest`,
  `grid` = `outlineVariant`, `label` = `labelSmall` in `onSurfaceVariant` with tabular figures, `textScaler`.
  No hex values; light and dark follow the theme. **D1:** also `tick` = `onSurface` (`RangeBar` median) and
  `measure(text)` → a `TextPainter` with the label style and `textScaler`.
- `bar_chart.dart`: `BarChart({required List<double> values, required List<String> axisLabels, required List<String> semanticLabels, required int? selected, required ValueChanged<int> onSelect, required String Function(double) formatValue, double height = 160})`.
  - Pure helpers (top-level, tested): `double niceCeil(double v)` (1, 2, 2.5, 5 × 10ⁿ; 0 → 1),
    `int labelStride(double slotWidth, double maxLabelWidth)` (smallest s with `s × slot ≥ label + Spacing.xs`),
    `List<Rect> barRects(Size plot, List<double> values, double max)` (bar = 60 % of its slot, min height 0).
  - Paints: 3 gridlines (0, ½, max = `niceCeil(maxValue)`) with `formatValue` labels on the start side; bars
    (rounded top `Radii.field / 3`); axis labels at indices where `(n − 1 − i) % stride == 0` (latest always
    labelled). `onTapUp` → nearest bar → `onSelect`.
  - `semanticsBuilder`: one node per bar (rect = its slot, `label` = `semanticLabels[i]`, `selected`,
    `onTap` → `onSelect(i)`). **D1: no table fallback** — the selected bar's value is shown as text by the
    card (ST5), and every bar is reachable through its own node.
- `range_bar.dart`: `RangeBar({required int min, required int p25, required int median, required int p75, required int max, double height = 12})`
  — track min→max (`track`), box p25→p75 (`bar`), median tick (`onSurface`, 2 dp); scale = its own min–max
  (`min == max` → full box + centered tick). Wrapped in `ExcludeSemantics`.

### 3.2 Feature widgets — `lib/features/stats/ui/widgets/` (Dario layout, Sergio wiring)
- **D1 (superseded):** the original `PeriodBar<T>` / `StatsPeriodBar` are gone. `stats_filters.dart` holds
  `StatsFiltersButton({withMetric})` (floating `FilterButton`, rc.7) and `StatsFiltersSheet({withMetric})` (period as a
  scrolling `ChipsField` row; method, roaster, process via `ChoicePickerField`; Clear resets the period too; "Colour by" with `withMetric`, map only), bound to `statsPeriodProvider` and
  `statsFilterProvider`. The origins map (M10) reuses both.
- `stats_card.dart`: `StatsCard({required String title, String? subtitle, Widget? header, required Widget child, String? emptyHint})`
  — Card (16 dp), title `titleMedium` with `Semantics(header: true)`, optional subtitle (`bodySmall`,
  `onSurfaceVariant`), optional `header` (chips), then `child`, or `emptyHint` text when given.
- `summary_tiles.dart`: `SummaryTiles({required List<SummaryTile> tiles})`, `SummaryTile({required String label,
  required String value, String? detail})`. **D1:** rows of two (not a `Wrap`): each row has equal-height tiles,
  a lone last tile takes one column; value `headlineSmall` tabular (scales down instead of wrapping) +
  caption + optional detail ("12 rated"); each tile is one merged semantics node "Brews: 42" (`statsTileSemantics`).
- `ranking_row.dart` (**D1**, kit): `RankingRow({required String label, String? detail, required double fraction,
  required String value, String? caption, VoidCallback? onTap})` — name (+ detail) over an 8 dp bar (`bar` on
  `track`, filled to `fraction`, clamped 0–1), value + caption at the end, ≥ 48 dp, tappable only with `onTap`.
  `AverageCard` rows are `RankingRow`s (`fraction = avg / 10`, `caption = statsRatedCount`); M10 may reuse it.
- `stats_format.dart` (`lib/features/stats/ui/`, pure except `AppLocalizations`):
  `formatMass(l10n, grams)` (ST10, `unitGramsDecimal` / `unitKilogramsDecimal`; rounded to 0.1 g first, so
  999.96 g → `1.0 kg`), `formatScore(locale, v)` (`NumberFormat('0.0', locale)`), `formatAmount(locale, v)`
  (`NumberFormat.decimalPatternDigits(locale:, decimalDigits: 2)`), **D1:** `formatCount(locale, int)`
  (`decimalPattern`). **D1 → S2:** the label helpers below need the S1 enums, so Sergio adds them to the same
  file in S2: `bucketAxisLabel(locale, bucket, start)` (week `DateFormat.MMMd`, month `DateFormat.MMM`, year `DateFormat.y`),
  `bucketLabel(l10n, locale, bucket, start)` (week `statsWeekOf(DateFormat.MMMd)`, month `DateFormat.yMMMM`,
  year `DateFormat.y`), `groupLabel(l10n, group, stat, {methods, origins})` (coffee/roaster `label`;
  method → `methodLabel` of the row from `brewMethodsProvider`, hidden included; origin → `catalogLabel`
  from `catalogItemsProvider(CatalogKind.origin)`; null key → `brewNoLot` for coffee, else `commonNotSet`).
  Every number goes through `intl` with the current locale; no `toString()` on numbers in UI.
- Cards (each ≤ 150 lines): `consumption_card.dart` (ST5; header `ChipsField<StatsMetric>` single),
  `average_card.dart` (ST6; header `ChipsField<StatsGroup>` single; rows = `RankingRow` (D1): label +
  detail, bar `avg / 10`, value, `statsRatedCount`; coffee rows tap → `AppRoutes.coffee(id)`; "Show all"/"Show less" `TextButton`), `brew_time_card.dart`
  (ST7; `methodIconData` leading; median `titleLarge` tabular; `RangeBar`; row semantics
  `statsTimeRowSemantics`), `spending_card.dart` (ST8).

### 3.3 Screen — `lib/features/stats/ui/stats_screen.dart` (Sergio)
`StatsScreen()`: `Scaffold(appBar: AppBar(title: statsTitle), body: …, floatingActionButton: StatsFiltersButton(),
floatingActionButtonLocation: handedness.fabLocation)`; the list ends with `Sizes.smallFabClearance`.
- `firstBrewAtProvider` null → `EmptyState(icon: Icons.insights_outlined, statsEmptyTitle, statsEmptyMessage)`
  and no filters button. Loading → centered progress; error → `commonLoadError`.
- Otherwise a `ListView` (padding `Spacing.m`, gaps `Spacing.m`): `SummaryTiles` → `ConsumptionCard` →
  [M10 inserts `OriginsCard` here] → `AverageCard` → `BrewTimeCard` → `SpendingCard`. Totals with 0 brews →
  only `statsPeriodEmpty` text (ST9).
- Card-local UI state (metric, group, selected bar, expanded) lives in each card's `State`; no provider.

### 3.4 Shell and routes — `lib/app/`
- `app_shell.dart`: insert the destination `navStats` (`Icons.insights_outlined` / `Icons.insights`, no
  action) between Stock and Settings.
- `router.dart`: `AppRoutes.stats = '/stats'`; a shell branch with `StatsScreen` in the same position.
  Check no code addresses branches by index (`goBranch` from the bar only).

## 4. Strings (EN template + IT), Dario
Every key has a description; numbers are typed placeholders with `decimalPattern` formats; IT uses
"estrazione" for brew.
- **Nav/screen:** `navStats` (Stats / Statistiche), `statsTitle` (Statistics / Statistiche),
  `statsPeriod` (select d1…m12/all: 1d 3d 7d 1m 3m 6m 9m 12m All / 1g 3g 7g 1m 3m 6m 9m 12m Tutto),
  `statsEmptyTitle` (No statistics yet / Ancora nessuna statistica), `statsEmptyMessage` (Log a brew to see
  your statistics. / Registra un’estrazione per vedere le statistiche.), `statsPeriodEmpty` (No brews in this
  period / Nessuna estrazione in questo periodo).
- **Tiles:** `statsTileBrews` (Brews / Estrazioni), `statsTileCoffeeUsed` (Coffee used / Caffè usato),
  `statsTileAverage` (Average score / Voto medio), `statsRatedCount` (plural: {count} rated / {count}
  valutate), `statsTileCost` (Cost / Costo), `statsTileSemantics` ({label}: {value}).
- **Consumption:** `statsConsumption` (Consumption / Consumi), `statsShow` (Show / Mostra), `statsMetric`
  (select grams/brews: Grams / Grammi, Brews / Estrazioni), `statsWeekOf` (Week of {date} / Settimana del
  {date}), `statsBarValue` ({period}: {grams} · {brews} — `brews` via `statsBrewCount`), `statsBrewCount`
  (plural: 1 brew / {count} brews; 1 estrazione / {count} estrazioni).
- **Average:** `statsAverageTitle` (Average score / Voto medio), `statsGroupBy` (By / Per), `statsGroup`
  (select coffee/method/origin/roaster: Coffee / Caffè, Method / Metodo, Origin / Origine, Roaster /
  Torrefazione), `statsShowAll` (Show all ({count}) / Mostra tutti ({count})), `statsShowLess` (Show less /
  Mostra meno), `statsNoRatings` (No rated brews in this period. / Nessuna estrazione valutata in questo
  periodo.). Reuse `brewNoLot`, `commonNotSet`.
- **Brew time:** `statsBrewTimeTitle` (Brew time / Tempo di estrazione), `statsMedian` (median / mediana),
  `statsMiddleHalf` (middle half {from}–{to} / metà centrale {from}–{to}), `statsTimeRowSemantics` ({method}:
  median {median}, middle half {from} to {to}, {count} brews), `statsNoTimes` (No timed brews in this
  period. / Nessuna estrazione cronometrata in questo periodo.).
- **Spending:** `statsSpendingTitle` (Spending / Spesa), `statsCostBrewed` (Coffee brewed / Caffè
  estratto), `statsCostPerBrew` ({amount} per brew / {amount} a estrazione), `statsPricedShare` ({priced} of
  {total} brews have a priced bag / {priced} estrazioni su {total} hanno un sacchetto con prezzo),
  `statsBagsBought` (Bags bought / Sacchetti acquistati), `statsBagCount` (plural: 1 bag / {count} bags; 1
  sacchetto / {count} sacchetti), `statsNoPrices` (Add a price to your bags to see costs. / Aggiungi un
  prezzo ai sacchetti per vedere i costi.).
- **Units:** `unitKilogramsDecimal` ({kg} kg, double, `decimalPatternDigits` with 1 decimal).

## 5. Deferred (not M8)
ST12 items; per-attribute averages; flavor-tag frequencies; "brew again" from stats; persisted period.

## 6. Tasks (order: S1 → D1 ∥ T1 → S2 → T2)
- **S1 Sergio — data.** §2.1–2.6: index + v7 + `exportSteps[6]`; `clock.dart`; `stats_period.dart`,
  `stats_models.dart`, `stats_repository.dart`, `stats_providers.dart`. AC: unit tests of T1 green; no
  Flutter import in `data/` except drift; `flutter analyze` clean.
- **D1 Dario — kit + strings.** §3.1, the layout parts of §3.2, `stats_format.dart`, §4 strings EN + IT,
  DESIGN.md (tab, filters bar, chart roles, semantics). AC: `BarChart`/`RangeBar`/`StatsCard`/`StatsFiltersBar`/
  `SummaryTiles`/`RankingRow` widget tests in light + dark; no hex in `features/stats/`. **Done (808b72f)**;
  deviations recorded inline above (marked D1).
- **T1 Tommaso — data tests** (start after S1): `test/features/stats/data/`
  - `stats_period_test`: weeks with Monday and Sunday starts (now on the first day, mid-week, last day);
    12 months across a year end; `all` → months for ≤ 24, years for 25+; no brew → null; every edge is local
    midnight (hour 0) — covers DST without changing the TZ; `firstBrewAt` after `now` clamps.
  - `stats_repository_test` (in-memory DB, `fixtures.dart` extended with `statsFixture()`: 3 coffees /
    2 origins (one custom) + 1 without origin / 2 roasters differing in case / priced and unpriced bags / a
    bag-less brew / rated and unrated / timed and untimed / brews exactly at `from` (in) and at `to` (out)):
    totals (incl. empty period → one zero row), every `StatsGroup` incl. null keys, `coffees` counted
    distinct (two brews of one coffee → 1), `originId` filter,
    consumption zeros and order, quartiles for n = 1, 2, 3, 4, 5, 8 against a Dart nearest-rank reference,
    cost only over priced brews, bags bought by purchase date vs created date, stream emits after a new
    brew and after a rating; `EXPLAIN QUERY PLAN` uses `brews_brewed_at`; 10,000-brew batch fixture < 1 s.
  - `rank_by_average_test`, `stats_format_test` (EN/IT: `850 g`, `1,2 kg` in IT, kg threshold, score `8,4`).
  - migration test v6 → v7 (generated) and `exportSteps` keys `1..6`; round trip unchanged.
- **S2 Sergio — screen.** §3.2 wiring (incl. the period bar, later `StatsFiltersBar`, and `bucketAxisLabel`/`bucketLabel`/
  `groupLabel` in `stats_format.dart`, unit-tested EN/IT), §3.3, §3.4. AC: the screen file ≤ 300 lines; cards ≤ 150 lines; no
  stats SQL outside the repository; no `switch` on `StatsGroup` outside `StatsGroup`/`groupLabel`.
- **T2 Tommaso — widget tests** (`test/features/stats/ui/`, `usePhoneView` 360×640, EN and IT):
  empty state; period empty; switching period updates the chart (semantics count 12 / 12 / n); bar
  semantics labels and tap-to-select; metric switch; group chips; "Show all"; coffee row → coffee detail;
  spending hint without prices; no overflow at text scale 1.3; shell shows 4 destinations and no FAB on Stats.
- **Rita** reviews against CONVENTIONS; **Carlo** CHANGELOG/ROADMAP.

## 7. Definition of done
- CI green; `flutter analyze` 0 issues; `dart format` clean; drift step passes with v7; no new dependency.
- Round trip byte-identical (v7); `exportSteps` keys `1..6`.
- The doc updates in §9 are applied on the branch; CHANGELOG has the M8 entry; ROADMAP shows M8 done.
- **Device check by the coordinator** before merge (results in the PR; ST1–ST12 listed for validation by the
  owner at the final test, M11 §9 G, K): with an imported 2,000+-brew test backup made by `test/helpers/stats_bulk.dart`
  (`seedBulkBrews`) and `test/tool/stats_backup_test.dart` (`STATS_BACKUP_OUT=... STATS_BACKUP_BREWS=2500`), the tab opens in < 1 s and switching period feels instant (profile build on the Android
  emulator; a real mid-range phone at the final test); TalkBack/VoiceOver read tiles, bars and rows; dark
  mode; Italian (weeks start Monday, `1,2 kg`); text size large; one hand reaches the filters bar.

## 8. What M10 (origins map) gets from M8
`StatsRepository.watchGroups(StatsGroup.origin | coffee, range, originId:)` with `GroupStat.coffees`,
`statsPeriodProvider` and
`StatsFiltersButton` (was `StatsFiltersBar`, `StatsPeriodBar`), `StatsCard`, `RankingRow`, `ChartStyle`, `stats_format.dart`, the `/stats` branch (map page = a top-level
route `/stats/origins`), and the insertion point after `ConsumptionCard`.

## 9. Doc updates to apply (on the M8 branch)
Status (2026-11-30, `feat/m8`): ARCHITECTURE, DESIGN (kit by Dario in D1, non-kit notes by Arturo), TESTING and
PRODUCT (ST1–ST12 pending) applied. Open: CONVENTIONS (Rita), ROADMAP/CHANGELOG (Carlo). AGENTS.md needs no
change (speed rules unaffected; no new agent, file or golden rule).
- **ARCHITECTURE.md** (Arturo/Sergio)
  - Layout: `features/stats/  # statistics: period/range + SQL aggregates (data/), tab, cards, charts (ui/charts/) (ADR-0025, ADR-0026)`;
    `core/utils/` also holds `clock.dart` (`nowProvider`).
  - Data model: schema version **7**; `brews` row adds "index `brews_brewed_at` (M8, ADR-0025)".
  - Rules: add "Statistics are derived, never stored: SQL aggregates in `StatsRepository` over bucket edges
    computed in Dart on the local calendar and bound as UTC `DateTime` variables; no `strftime`/`localtime`
    in SQL (ADR-0025)"; "Charts are own `CustomPainter`s with per-bar semantics; colors only from
    `ChartStyle` (ADR-0026)".
  - Export: example `schemaVersion: 7`; "M8 adds no field (index only; `exportSteps[6]` identity)".
- **DESIGN.md** (Dario, in D1): bottom navigation Diary · Stock · Stats · Settings, Stats has no FAB;
  filters bar at the bottom of the Stats tab (and the map page); chart color roles (`secondary`
  bars, `tertiary` selection, `surfaceContainerHighest` track); kg from 1,000 g; `StatsCard`.
- **CONVENTIONS.md** (Rita): Data — "Time ranges in SQL: compute local edges in Dart, bind UTC
  `Variable<DateTime>`; never `localtime` in SQL"; "Custom SQL only in repositories, tested on the
  in-memory DB; range queries get an index and a query-plan test".
- **TESTING.md** (Tommaso): stats fixture (`statsFixture()`, 10k-brew generator); painters are tested via
  semantics and pure layout helpers (no goldens); query-plan test.
- m4-brew.md §6, m5-rating.md §6 (diary filters after M10) and m6-export.md §2.6 (`exportSteps[6]`): already
  applied in the 2026-11-30 consistency pass.
- **PRODUCT.md** (owner approval): after the final test, record validated S-decisions under F8.
- **ROADMAP.md / CHANGELOG.md** (Carlo): M8 status and entry; open question "persist the stats period?" (ST2).
