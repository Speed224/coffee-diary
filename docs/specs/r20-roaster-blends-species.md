# R20 (part 2) — Roaster blends and coffee species (spec)

Owner: **Arturo** · Owner round 2026-12-08 (mockup "Miscela A · origini con %", species owner bullets; commits
1988e08, 074b017) · Branch `feat/r20-blend-ratio` · ADR-**0060** (coffee origins and species) · Same schema bump
as part 1: **one v21 → v22 migration and one `exportSteps[21]`** cover brew blends (ADR-0059) and coffee origins
(R20 is unreleased, so v22 can still change). No new dependency, permission or setting.

Part 1 (brew blends, live ratio): [r20-blend-ratio.md](r20-blend-ratio.md). Its `SplitBar`, `blendPercents` and
stats share rules are reused here. Owner decisions: `docs/OWNER_DECISIONS.md` → "Blends and the live ratio (R20)",
bullets "Two kinds of blend", "Roaster blend", "Species".

Golden rules:
- **Reuse:** one origin block widget for every origin row, built from the coffee form's existing catalog field,
  region field and `AltitudeFields` (moved, not copied); `SplitBar` + `blendPercents` from part 1; species is a
  **catalog kind** (custom values, labels, sync, label reading, catalog screens come with it). Which catalog
  kinds live on an origin is **data on `CatalogKind`**, not code branches.
- **Exportable:** `coffeeOrigins` and `coffeeOriginItems` arrays in v22, imported in the same change (§2).
- **Localized** (§5), **one-hand** (§6), **metric** (m, %).

## 0. Decisions (RB1–RB20)

"Owner" = binding owner decision. "CD" = coordinator/architect decision (to validate).

### Model
| # | Decision | Source |
|---|---|---|
| RB1 | A coffee has **0..5 origins** in order. 1 origin = single origin, 2+ = blend (**derived**, no switch, nothing stored). 0 = nothing known about the origin. | Owner (derived) + CD (0, max 5 = the `SplitBar` palette) |
| RB2 | An origin holds: **species**, **country**, **region**, **varieties**, **process**, **altitude** and an optional **percentage**. Roast level, flavour notes, farm, roaster, name, notes, photo, label colour stay on the coffee. | Owner (fields) + CD (farm stays on the coffee: not in the owner's list, rarely known for a blend) |
| RB3 | **Species is a new catalog kind** `species` (single per origin) with built-ins **Arabica, Robusta, Liberica, Excelsa** (Excelsa its own value, as sold and labelled); users can add custom ones like any catalog value. | Owner (values) + CD (catalog kind) |
| RB4 | **Existing coffees** get one origin row with their country, process, varieties, region and altitude, and **no species** ("not set"). Nothing is guessed: a coffee whose variety is the built-in "Robusta" or "Liberica" keeps that variety and still has no species. | CD (coordinator: no guessing) |
| RB5 | **Percentages:** whole numbers 1–100, optional, only with 2+ origins (a single origin has none). All set → they must add up to 100. Some set → their sum must be below 100 and the rest is split equally among the others. None set → equal shares. The **effective shares** come from one function (`originShares`) everywhere. | Owner (optional, equal) + CD (rules) |
| RB6 | An origin row with no value at all is not saved (the form's empty first block means 0 origins). | CD |

### Coffee screens
| # | Decision | Source |
|---|---|---|
| RB7 | **Coffee form:** the origin fields become an **"Origini"** section of origin blocks. Each block: Specie, Paese, Regione, Varietà, Processo, Altitudine, and "Percentuale" (only with 2+ blocks). The form always shows at least one block, so a single-origin coffee looks like today plus **Specie**. | Owner (mockup A) + CD (order) |
| RB8 | **"Aggiungi un'origine"** under the last block (inline secondary, `HandedAlign`), hidden at 5. Remove a block: a ✕ icon button in the block's header line "Origine 2" (tooltip "Togli origine"), only with 2+ blocks. Going back to 1 block clears its percentage. | Owner (add) + CD (remove, header) |
| RB9 | With 2+ origins the section starts with the **`SplitBar`** (one segment per origin by effective share, legend "Brasile 70 %"; label = country, else region, else "Origine N") and, under it, the **species mix** line. | Owner |
| RB10 | **Species mix** = effective shares summed per species, whole % by largest remainder: "Arabica 70 % · Robusta 30 %". Origins without species form one "Specie non indicata" part; the line shows only when at least one origin has a species. A single origin shows just its species ("Arabica"). | Owner (mix) + CD (unknown part) |
| RB11 | **Coffee detail:** single origin = today's rows + "Specie". Blend = bar + legend + species mix, then one group per origin ("Origine 1 · 70 %", then its species, country, region, process, varieties, altitude). | CD |
| RB12 | **Stock card** subtitle: roaster + the countries of every origin (deduplicated, in origin order), as today for one. Stock filters Origin/Process match a coffee when **any** origin matches. No species filter in R20. | CD |
| RB13 | **Bag rows** in the brew form (`LotChoiceRow`, R18) are **unchanged**: they show no origin. | CD |

### Brews, stats, map
| # | Decision | Source |
|---|---|---|
| RB14 | **Shares multiply:** a country's share of a brew = the bag's share of the brew (part 1, BL15) × the origin's effective share in that coffee. Example: 10 g of a 70/30 Brasile–Etiopia blend + 5 g of a single-origin Etiopia → Brasile 7 g, Etiopia 3 + 5 = 8 g. | Owner (shares) |
| RB15 | **Stats and the map** follow part 1's BL17 rule: grams and the score weight are shares (RB14), counts stay whole: a brew counts once in every country it touched; a coffee counts once per country it has. The map's **Grams** and **Rating** metrics therefore follow the shares; **Brews** and **Coffees** count whole. An origin without a country goes to the existing "unknown" bucket with its share. | Owner (shares on the map) + CD (whole counts, as BL17) |
| RB16 | Stats filters **Origin** and **Process** keep a coffee (and its brews, with the bag's whole share) when any of its origins matches; the per-country split is the origin group's and the map's job. | CD |
| RB17 | The **share card** of a coffee: single origin = today, with the species before the process ("Arabica · Lavato · Media"); blend = line 1 "🇧🇷 Brasile 70 % · 🇪🇹 Etiopia 30 %", line 2 the species mix, line 3 roast level. A brew card's per-coffee line (BL23) uses the first origin's flag. The generated label art uses the first origin's country. | CD |
| RB18 | **Coffee links / QR** (format v1, ADR-0050, JS twin) are **unchanged**: they carry the **first** origin (country, region, altitude, process, varieties) and no species; a blend is shared as its first origin. A v2 with origins is out of scope (it needs the web page too). | CD |
| RB19 | **Label reading** (OCR review) gains a Species chip row (the lexicon already holds every catalog label, so "Arabica", "100% Arabica", "Robusta" are found); the review fills the **first** origin block. Percentages on labels are not read. | CD |
| RB20 | **CSV:** new column `species` after `origin` (union, like origin); origin/process/variety = the union over origins (and bags); `altitudeMin`/`Max` = lowest min / highest max over origins (and bags). No region column (none today). | CD |

## 1. Data model — schema v22 (ADR-0060)

### 1.1 Tables
`lib/core/db/tables/coffee_origins_table.dart` (new):

```dart
/// One origin of a coffee (R20, ADR-0060): 1 = single origin, 2-5 = blend.
/// It belongs to its coffee (no timestamps): it follows the coffee in merge.
@DataClassName('CoffeeOrigin')
@TableIndex(name: 'coffee_origins_coffee', columns: {#coffeeId})
class CoffeeOrigins extends Table {
  /// Uuid; `<coffeeId>:origin` for rows made by the v22 migration.
  TextColumn get id => text()();
  TextColumn get coffeeId =>
      text().references(Coffees, #id, onDelete: KeyAction.cascade)();
  /// 0-based order.
  IntColumn get position => integer()();
  /// Whole percent 1-100; null = equal share of the rest (RB5).
  IntColumn get percent => integer().nullable()();
  /// Region inside the country (moved from coffees).
  TextColumn get region => text().nullable()();
  /// Growing altitude in m a.s.l. (moved from coffees, ADR-0042 rules).
  IntColumn get altitudeMinM => integer().nullable()();
  IntColumn get altitudeMaxM => integer().nullable()();
  @override
  Set<Column> get primaryKey => {id};
}
```

`lib/core/db/tables/coffee_origin_items_table.dart` (new): `CoffeeOriginItems(originId → coffee_origins cascade,
itemId → catalog_items restrict)`, PK `(originId, itemId)`, index `coffee_origin_items_item (itemId)` — the twin of
`coffee_catalog_items` one level down (species, country, process, varieties).

`coffees`: remove `region`, `altitudeMinM`, `altitudeMaxM`. `coffee_catalog_items` keeps only coffee-level kinds
(roast level, flavour).

`CatalogKind` (`lib/core/catalog/catalog_kind.dart`): new value **`species`** (`multiple: false`, `sortByLabel:
false`, `builtInKeys: ['arabica', 'robusta', 'liberica', 'excelsa']`), appended **last** (stored by name; UI order is
data). New field `perOrigin` (bool): `true` for `species, origin, process, variety`; `false` for `roastLevel,
flavor`. New list `originKinds = [species, origin, process, variety]` = the origin block's order. Built-in species are
seeded by `seedBuiltIns` like every kind (ids `species:<key>`).

### 1.2 Migration — inside the existing `from21To22` (after the brew part)

```dart
// R20 part 2 (ADR-0060): coffee origins. Deterministic ids, nothing guessed.
await m.create(schema.coffeeOrigins);
await m.create(schema.coffeeOriginsCoffee);
await m.create(schema.coffeeOriginItems);
await m.create(schema.coffeeOriginItemsItem);
const moved = "('origin', 'process', 'variety')";
await m.database.customStatement(
  "INSERT INTO coffee_origins (id, coffee_id, position, percent, region, "
  "altitude_min_m, altitude_max_m) SELECT c.id || ':origin', c.id, 0, NULL, "
  'c.region, c.altitude_min_m, c.altitude_max_m FROM coffees c '
  'WHERE c.region IS NOT NULL OR c.altitude_min_m IS NOT NULL OR EXISTS '
  '(SELECT 1 FROM coffee_catalog_items x JOIN catalog_items i ON i.id = x.item_id '
  'WHERE x.coffee_id = c.id AND i.kind IN $moved)');
await m.database.customStatement(
  "INSERT INTO coffee_origin_items (origin_id, item_id) SELECT x.coffee_id || "
  "':origin', x.item_id FROM coffee_catalog_items x JOIN catalog_items i ON "
  'i.id = x.item_id WHERE i.kind IN $moved');
await m.database.customStatement(
  'DELETE FROM coffee_catalog_items WHERE item_id IN '
  '(SELECT id FROM catalog_items WHERE kind IN $moved)');
await m.alterTable(TableMigration(schema.coffees)); // drops region, altitude
```

`coffees` has no index on the dropped columns. Coffee `updatedAt` is unchanged. `make-migrations` regenerates
`drift_schema_v22.json` and the steps (the v22 snapshot from part 1 is replaced; v22 is unreleased).

### 1.3 Rules — `lib/core/stock/coffee_origins.dart` (new, pure; the only place)

```dart
const int maxCoffeeOrigins = 5;

/// Checks the percentages of a coffee's origins (RB5); ArgumentError/RangeError.
void checkOriginPercents(List<int?> percents);

/// The effective share (0-1, summing to 1) of each origin (RB5): set ones as
/// given, the rest split equally; all equal when none is set; [] for none.
List<double> originShares(List<int?> percents);

/// The species mix (RB10): whole % per species id in first-appearance order,
/// null id = not set; empty when no origin has a species.
List<({String? speciesId, int percent})> speciesMix(
    List<({String? speciesId, int? percent})> origins);
```

`checkAltitude` runs per origin; region is trimmed (blank → null) as before.

### 1.4 Repository — `features/stock/data/coffees_repository.dart`

- `CoffeeDraft`: remove `region`, `altitude`; `itemIds` holds only coffee-level kinds; new
  `origins: List<CoffeeOriginDraft>` with `CoffeeOriginDraft({int? percent, String? region, Altitude? altitude,
  Map<CatalogKind, List<String>> itemIds})` (only `perOrigin` kinds, single-valued except variety).
- `create`/`update`: drop blank origins (RB6), `checkOriginPercents` (a single origin's percent → null),
  replace the coffee's origin rows (delete by `coffeeId`, insert with new uuids and `position` = index) and their
  items, all in the coffee's transaction; the coffee's `updatedAt` is bumped (as today).
- `CoffeeView`: new `origins: List<CoffeeOriginView>` (`CoffeeOrigin origin`, `Map<CatalogKind, List<CatalogItem>>
  items`), `isBlend` (≥ 2), and **`items` stays the union** of coffee-level and every origin's values (origin
  order, deduplicated), so filters, search, the Stock subtitle, label art and CSV keep reading `items[kind]`.
  `_viewsQuery` folds the extra rows in Dart (one stream).
- `CatalogRepository._links`: one more `_LinkTable` (`coffeeOriginItems`, owner `originId`) whose replace bumps the
  **coffee** reached through `coffee_origins.coffeeId` (new optional `bumpVia` on `_LinkTable`). Usage, delete
  guard and replace then cover origin values. `itemsByOwner(CatalogLink.coffees)` returns the union per coffee.

## 2. Export and import — v22 (with part 1's ADR-0059 changes)

Import stays strict: a file whose coffee has one origin carrying a percentage is `invalidData`; only the form and the repository drop the percentage of a lone filled origin.

| File | Change |
|---|---|
| `export_tables.dart` | After `coffees`, before `coffeeCatalogItems`: `coffeeOrigins` (`ExportLink(parentKey: 'coffees', parentColumn: 'coffeeId', itemColumn: null)`, check `checkCoffeeOriginRow`, normalizer `region` trim) and `coffeeOriginItems` (`ExportLink(parentKey: 'coffeeOrigins', parentColumn: 'originId', onlyKinds: {species, origin, process, variety})`). `coffeeCatalogItems` gets `onlyKinds: {roastLevel, flavor}`. `ExportLink.onlyKind` → `onlyKinds` (`Set<CatalogKind>?`); `itemColumn` nullable (no item = no catalog rule). References: `coffeeOrigins: {coffeeId → coffees}`, `coffeeOriginItems: {originId → coffeeOrigins, itemId → catalogItems}`. |
| `importer.dart` | `_merge` link branch also records the keys of the rows it inserted as `winners[table.key]`, so a link of a link follows (origin items follow their origin, which follows its coffee). Deleting a winning coffee's origins cascades to their items. |
| `import_checks.dart` | `_checkLinks`: single-valued kinds per parent (existing `checkSingleValued`) now also per origin. New `_checkCoffeeOrigins`: per coffee positions 0..n-1, ≤ 5, `checkOriginPercents`. |
| `row_checks.dart` | `checkCoffeeOriginRow`: position 0..4, percent null or 1–100, `checkAltitude`. `checkCoffee` loses the altitude check. |
| `export_migrations.dart` | `_v21To22` also: per coffee row with region, altitude or a linked origin/process/variety item (kind looked up in the file's `catalogItems`), add `{id: '<coffeeId>:origin', coffeeId, position: 0, percent: null, region, altitudeMinM, altitudeMaxM}` to `coffeeOrigins`; move those links from `coffeeCatalogItems` to `coffeeOriginItems` (`originId` = that id); remove `region`, `altitudeMinM`, `altitudeMaxM` from every coffee. Same ids as the DB step, so a file and a migrated device agree. |
| `brews_csv.dart`, `data_transfer.dart` | RB20 (`species` column; `csvColumn` case `species`). |
| `core/sync/sync_targets.dart` | The catalog targets are generated per `CatalogKind`, so `species` gets one automatically; `uses` gains `SyncUse('coffeeOriginItems', 'itemId')` (guard test vs `exportReferences`). `data/README.md`: the catalog target list includes `species`. |
| `test/fixtures/export/v21.json` | Must contain a coffee with origin, process, two varieties, region and altitude, and one with none (Tommaso extends it if needed). |

- `data.json` arrays: `catalogItems, coffees, coffeeOrigins, coffeeOriginItems, coffeeCatalogItems, lots,
  lotWithdrawals, grinders, maintenanceItems, waters, brewMethods, recipes, brews, brewLots, ratings,
  ratingFlavorTags, syncSources, syncRecords`.
- Key order: `coffeeOrigins: id, coffeeId, position, percent, region, altitudeMinM, altitudeMaxM`;
  `coffeeOriginItems: originId, itemId`; coffees lose the three keys. Rows by primary key.
- **Merge:** origins and their items follow the coffee (file coffee strictly newer → its origins replace the
  device's). **Not exported (derived):** shares, species mix, "blend".
- Coffee link codec, found-backup summary: unchanged.

## 3. Features and UI

### 3.1 Kit and coffee form (Dario + Sergio)
- `features/stock/ui/widgets/coffee_origin_fields.dart` (new, Dario): `CoffeeOriginFields({required
  CoffeeOriginController controller, required int index, required bool showPercent, VoidCallback? onRemove})` =
  header "Origine N" (+ ✕ when `onRemove`), then `for (kind in originKinds) CatalogField(kind)` with Regione after
  the country and `AltitudeFields` after the varieties (the existing widgets, **moved** out of
  `coffee_form_screen.dart`), then `NumberField(Percentuale, 0 decimals, 1–100, suffix %)` when `showPercent`, its
  helper = the effective share when empty ("≈ 35 %").
- `coffee_form_screen.dart` (Sergio): the coffee-level catalog loop runs over `!kind.perOrigin` kinds; an
  "Origini" section with `SplitBar` + species mix line (RB9–RB10, only with 2+ origins), the blocks, and "Aggiungi
  un'origine" (RB8). One `CoffeeOriginController` per block (texts, catalog ids, altitude) in a list; a percent
  error (RB5) shows once under the bar: `coffeeOriginPercentsOver` / `coffeeOriginPercentsNot100`.
- Label reading (`features/scan/`): `ScanField.species(CatalogKind.species)`; the review's origin chips fill block 1.

### 3.2 Readers
| File | Change |
|---|---|
| `features/stock/ui/widgets/coffee_header.dart` | RB11 (single: + Specie row; blend: `SplitBar`, mix, per-origin groups). |
| `features/stock/ui/widgets/coffee_stock_card.dart`, `stock_overview.dart`, `stock_view_sheets.dart` | Read the union `items` (RB12): no logic change beyond deduplication. |
| `features/stats/data/stats_repository.dart` | §3.3. |
| `features/share/data/share_card_mapper.dart`, `coffee_link_mapper.dart`, `core/stock/coffee_label.dart` | RB17, RB18 (first origin). |
| `features/stock/data/coffee_link_import.dart` | Builds one `CoffeeOriginDraft` from the link's origin fields. |
| `core/export/brews_csv.dart` | RB20. |
| `core/catalog/catalog_repository.dart`, `core/sync/sync_targets.dart` | §1.4, §2. |
| `lib/core/l10n/*` | `catalogKind` select + `species` case; the species built-in label select. |

### 3.3 Stats (the only stats SQL)
- `_groups` with `StatsGroup.origin`: replace the coffee-level origin join with
  `LEFT JOIN coffee_origins co ON co.coffee_id = c.id LEFT JOIN coffee_origin_items o ON o.origin_id = co.id AND
  o.item_id IN (SELECT id FROM catalog_items WHERE kind = 'origin') LEFT JOIN (SELECT coffee_id, TOTAL(percent) AS
  s, COUNT(*) - COUNT(percent) AS m, COUNT(*) AS n FROM coffee_origins GROUP BY coffee_id) os ON os.coffee_id = c.id`,
  origin share `f = CASE WHEN co.id IS NULL THEN 1.0 WHEN co.percent IS NOT NULL THEN co.percent / 100.0 ELSE
  (100.0 - os.s) / os.m / 100.0 END` (the SQL twin of `originShares`, tested against it). In that group only, grams =
  `TOTAL(g * f)` and the score weight = `w * f` (RB14–RB15); counts stay `COUNT(DISTINCT …)`.
- `_coffeeWhere`: origin and process become `EXISTS (SELECT 1 FROM coffee_origins fo JOIN coffee_origin_items x ON
  x.origin_id = fo.id WHERE fo.coffee_id = <c>.id AND x.item_id = ?)` (RB16). Bags bought follow.
- Origins map, year review, average card: no code change (they read the origin rows).

## 4. Acceptance criteria
1. After the migration every coffee with origin data has one origin `<id>:origin` holding its country, process,
   varieties, region and altitude; no species; roast level and flavours stay on the coffee; `coffees` has no
   region/altitude columns; `PRAGMA foreign_key_check` empty; `updatedAt` unchanged. A v21 file imports to the same.
2. A single-origin coffee's form and detail look as before plus "Specie"; Arabica, Robusta, Liberica, Excelsa offered,
   a custom species can be added.
3. Two origins Brasile (Arabica, 70) + Etiopia (Robusta, empty): bar 70/30, legend "Brasile 70 %", "Etiopia 30 %",
   mix "Arabica 70 % · Robusta 30 %". 70 + 40 → error "over 100"; 70 + 30 + empty → error; three empty → 34/33/33.
4. Removing an origin down to one clears its percent; the detail shows the single-origin layout.
5. Brew 10 g of that blend + 5 g of single-origin Etiopia: Stats origin group Brasile 7 g, Etiopia 8 g; both
   countries show 1 brew; the map's Grams metric matches; filter Origin = Etiopia keeps the brew.
6. Stock filter Origin = Etiopia shows the blend coffee; its card subtitle lists both countries.
7. CSV: `species` column; a blend coffee's origins/varieties are the union.
8. Merge: a newer file coffee replaces the device's origins and their items; an older one leaves them. Round trip
   byte-identical.
9. Label reading "100% Arabica" proposes Species Arabica for block 1.

## 5. Strings (EN / IT) — Dario
| Key | EN | IT |
|---|---|---|
| `catalogKind` case `species` | Species | Specie |
| species built-ins `arabica`, `robusta`, `liberica`, `excelsa` | Arabica · Robusta · Liberica · Excelsa | Arabica · Robusta · Liberica · Excelsa |
| `coffeeOrigins` | Origins | Origini |
| `coffeeOriginTitle` (`n` int) | Origin {n} | Origine {n} |
| `coffeeOriginAdd` | Add an origin | Aggiungi un'origine |
| `coffeeOriginRemove` | Remove origin | Togli origine |
| `coffeeOriginPercent` | Percentage | Percentuale |
| `coffeeOriginShareHint` (`percent` int) | ≈ {percent} % | ≈ {percent} % |
| `coffeeOriginPercentsOver` | The percentages add up to more than 100 % | Le percentuali superano il 100 % |
| `coffeeOriginPercentsNot100` | With every percentage set, they must add up to 100 % | Se le indichi tutte, le percentuali devono fare 100 % |
| `coffeeSpeciesUnknown` | Species not set | Specie non indicata |
| `coffeeOriginsSemantics` (`parts` String) | Origins: {parts} | Origini: {parts} |
| `csvColumn` case `species` | Species | Specie |

The legend reuses part 1's `brewBlendShare` ("{name} {percent} %"); the mix line joins those with " · ".

## 6. Handedness and edge cases
- No new primary action. "Aggiungi un'origine" = `HandedAlign` inline secondary; the ✕ is a 48 dp icon button in
  the block header on the hand's side (`HandedAlign`).
- Coffee with 0 origins: form shows one empty block, detail and card show no origin, stats "unknown".
- Import of a v22 file with a species value of a kind used elsewhere → `invalidData` (`onlyKinds`).
- A custom species merged into another (catalog replace) bumps the coffees that used it (merge follows).
- Brew detail/diary: unchanged by origins (a brew lists its bags, not their origins).

## 7. Tasks (lean: about 8 new tests; update the ones that break)
- **S5 data + export** (Sergio): `CatalogKind.species`/`perOrigin`/`originKinds`, two tables, the migration lines
  in `from21To22`, `coffee_origins.dart`, repository + `CoffeeView`, `CatalogRepository` link, registry, importer
  winners, checks, `_v21To22`, CSV, sync use. **Do not touch part 1's brew code beyond the shared step.**
- **D2 kit + strings** (Dario): `CoffeeOriginFields` (moved fields), species ARB selects, §5 strings, DESIGN lines.
- **S6 UI + readers** (Sergio): coffee form section, detail, share card, coffee link import, scan species, stats SQL.
- **T5** (Tommaso): migration v21 → v22 coffee part (AC1, in the existing migration test file); `v21.json` import
  creates the origin (extend the existing v21 test); merge follows the coffee (AC8, one test); `originShares` /
  `checkOriginPercents` / `speciesMix` (one table test); stats origin share with a blend bag of a blend coffee
  (AC5, one test next to part 1's blend scenario); coffee form widget: add origin, percent error, bar + mix (one
  test).
- Wrap-up as part 1 (§7 step 5): one full suite, analyze, Rita's single round.

## 8. Decisions to validate (summary)
RB1 (max 5, 0 allowed), **RB2 (farm stays on the coffee)**, RB3 (species as a catalog kind, customs allowed), **RB4
(existing coffees get no species, no guessing from the Robusta/Liberica variety)**, RB5 (percent rules), RB8, RB10
(unknown part), RB11–RB13, **RB15 (map: grams and rating by share, brews and coffees whole)**, RB16 (filters keep the
whole coffee), RB17, **RB18 (coffee links carry the first origin only)**, RB19, RB20.

## 9. Out of scope
Coffee link v2 with several origins, a species filter in Stock/Stats, species mix of a brew, reading percentages
from labels, per-origin farm, a "blend" name or tag stored on the coffee.
