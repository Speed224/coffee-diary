# M2 — Stock (spec)

Owner: **Arturo** · F2 · Branch `feat/m2-stock` · ADR-0002, ADR-0007, **ADR-0008** (catalog),
**ADR-0009** (brews skeleton + depletion), **ADR-0010** (row JSON).

Goal: the user records coffees (with origin, process, roast level, varieties and flavor notes, picked
from localized lists or added on the spot) and their bags ("lots"). The Stock tab shows the grams left
in each bag, with low / finished / negative badges. Bags can be archived manually or when they run
out. Everything is offline and exportable. The M1 kit is extended, never forked.

## 1. Dependencies
**None.** `uuid` is not added: `newId()` is about 15 lines over `Random.secure()`. `intl` (already
present) formats dates and numbers.

## 2. Data — schema v2

### 2.1 Tables — `lib/core/db/tables/`
`entity_columns.dart` holds `mixin EntityColumns on Table`: `id` text PK, `createdAt`, `updatedAt`.
Every table below uses it, except the link table. Timestamps are UTC, and repositories set them through
an injectable `DateTime Function() now`. Optional text is trimmed, and a blank value is stored as `null`.

| File → class (data class) | Columns (besides `EntityColumns`) | Keys / FKs |
|---|---|---|
| `catalog_items_table.dart` → `CatalogItems` (`CatalogItem`) | `kind` textEnum `CatalogKind`, `builtInKey` text?, `label` text? | unique `{kind, builtInKey}` |
| `coffees_table.dart` → `Coffees` (`Coffee`) | `roaster`?, `name`, `region`?, `farm`?, `notes`? (text) | |
| `coffee_catalog_items_table.dart` → `CoffeeCatalogItems` | `coffeeId`, `itemId` (no id or timestamps) | PK both; `coffeeId` → coffees **CASCADE**; `itemId` → catalog_items **RESTRICT**; index `itemId` |
| `lots_table.dart` → `Lots` (`Lot`) | `coffeeId`, `weightGrams` int, `roastDate`?, `purchaseDate`?, `price` real?, `lowStockThresholdGrams` int?, `archived` bool (default false), `notes`? | `coffeeId` → coffees **CASCADE**, indexed |
| `brews_table.dart` → `Brews` (`Brew`) | `lotId`?, `doseGrams` real, `brewedAt` | `lotId` → lots **RESTRICT**, indexed. Skeleton only (ADR-0009); M4 adds columns |

Field rules:
- **Date-only fields** (`roastDate`, `purchaseDate`) store `DateTime.utc(y, m, d)` of the calendar
  date. Format them with `DateFormat(locale)` directly and never call `toLocal()`.
- `price`: a plain number in the user's currency. No currency is stored.
- Validation (in forms and repositories, no SQL CHECKs):
  - `weightGrams` 1–100000.
  - `lowStockThresholdGrams` 0–5000 (`null` = settings default; `0` = no low alert).
  - `price` finite, 0 ≤ price ≤ 1,000,000 (review fix 2026-11-30: non-finite values break JSON export).
  - `name` non-blank.

### 2.2 Database, migration, CI — `lib/core/db/`
- `AppDatabase`:
  - `@DriftDatabase` lists the 5 new tables. `schemaVersion => 2`.
  - `onUpgrade: stepByStep(from1To2: ...)` from the generated, committed `app_database.steps.dart`.
    It creates the tables and indexes from the **v2 `schema` argument**, never from live getters.
  - `beforeOpen`: `PRAGMA foreign_keys = ON`, then `CatalogRepository(this).seedBuiltIns()`.
- Run `dart run drift_dev make-migrations`. Commit `drift_schemas/app_database/drift_schema_v2.json`,
  `lib/core/db/app_database.steps.dart` and `test/drift/app_database/**`. Check that `dart format`
  leaves them unchanged.
- CI (`.github/workflows/ci.yml`), after `build_runner build`, catches a schema that changed without a
  bump or a snapshot. `make-migrations` exits non-zero if an existing snapshot differs, and writes
  untracked files if a snapshot is missing.
  ```yaml
      - run: dart run drift_dev make-migrations
      - name: Drift schema snapshots match the code
        run: |
          git diff --exit-code -- drift_schemas lib/core/db test/drift
          test -z "$(git status --porcelain -- drift_schemas lib/core/db test/drift)"
  ```

### 2.3 Catalog (ADR-0008) — `lib/core/catalog/`
- `catalog_kind.dart`: `enum CatalogKind` with config fields `multiple`, `sortByLabel` and
  `builtInKeys`. The keys are the ARB `select` cases. Order matters only when `sortByLabel` is false.

  | Kind | multiple | sortByLabel | Built-in keys |
  |---|---|---|---|
  | `origin` | false | true | ISO alpha-2: AO AU BI BO BR CD CI CM CN CO CR CU DO EC ET GT HN HT ID IN JM KE LA MG MM MW MX NI NP PA PE PG PH PR RW SV TH TL TW TZ UG US VE VN YE ZM ZW |
  | `process` | false | true | washed natural honey pulpedNatural wetHulled anaerobic carbonicMaceration |
  | `roastLevel` | false | **false** | light mediumLight medium mediumDark dark |
  | `variety` | true | true | bourbon typica caturra catuai mundoNovo pacas villaSarchi pacamara maragogipe gesha sl28 sl34 ruiru11 batian castillo colombia catimor sarchimor ethiopianLandrace java sidra pinkBourbon yellowBourbon laurina marsellesa parainema wushWush robusta liberica |
  | `flavor` | true | true | blackberry blueberry raspberry strawberry cherry blackcurrant grape apple pear peach apricot plum lemon lime orange grapefruit bergamot pineapple mango passionFruit raisin jasmine rose hibiscus blackTea honey caramel brownSugar molasses vanilla chocolate darkChocolate milkChocolate cocoa hazelnut almond peanut cinnamon clove blackPepper tobacco cedar winey |

- `catalog_repository.dart`: `CatalogRepository(AppDatabase, {now})`.
  - `static String builtInId(CatalogKind, String key)` returns `'${kind.name}:$key'`.
  - `seedBuiltIns()`: one batch of `insertOrIgnore`, with timestamps fixed at `DateTime.utc(2026)`.
  - `Stream<List<CatalogItem>> watch(CatalogKind)`.
  - `Future<CatalogItem> createCustom(CatalogKind, String label)`: trims the label and throws
    `ArgumentError` on blank. If a **custom** item of that kind has the same label (case-insensitive),
    it returns that item instead of inserting a duplicate.
- `catalog_providers.dart`: `catalogRepositoryProvider`, and
  `catalogItemsProvider = StreamProvider.family<List<CatalogItem>, CatalogKind>`.
- `catalog_labels.dart` (Dario):
  - `String catalogLabel(AppLocalizations, CatalogItem)`: a built-in label comes from the kind's
    `select` message, falling back to `builtInKey` when it is `''`; a custom item shows `label`.
  - `String catalogKindTitle(AppLocalizations, CatalogKind)`.
  - `List<CatalogItem> sortCatalog(List<CatalogItem>, AppLocalizations)`: by lower-cased label when
    `sortByLabel`; otherwise built-ins in key order, then customs by label.
  - The one exhaustive `switch (kind)` mapping kinds to ARB getters lives here, and nowhere else.
- `catalog_field.dart` (Dario):
  `CatalogField({required CatalogKind kind, required List<String> selectedIds, required ValueChanged<List<String>> onChanged})`.
  - It is a `ConsumerWidget` on `PickerField`, labelled with `catalogKindTitle`. The value is the
    labels joined with ", ".
  - Tapping it opens `showChoiceSheet<CatalogItem?>` (options `[null, ...sorted]`, null = "Not set"),
    or `showMultiChoiceSheet<CatalogItem>` when `kind.multiple`.
  - Both sheets use `searchable: true` and `onCreate: (t) => repo.createCustom(kind, t)`.

### 2.4 Stock core (shared with M4) — `lib/core/stock/`
- `stock_math.dart`:
  - `enum StockStatus { ok, low, finished, overdrawn }`.
  - `double roundGrams(double g)` rounds to 0.1 g.
  - `StockStatus stockStatusOf(double remaining, int threshold)`: `< 0` → overdrawn, `== 0` →
    finished, `< threshold` → low, else ok. "Below" is strict, and threshold 0 means never low.
  - `bool crossedDepletion(double before, double after)` returns `before > 0 && after <= 0`.
  - `class LotStock { Lot lot; double usedGrams; }` has `remainingGrams` (`roundGrams(weight − used)`)
    and `thresholdWith(int defaultGrams)`.
- `lots_repository.dart`: `LotDraft` (immutable form values) and `StockInUseException implements Exception`.
  `LotsRepository(AppDatabase, {now})` has:
  - `Stream<List<LotStock>> watchAll()`: **one** query,
    `lots LEFT JOIN brews … COALESCE(SUM(doseGrams), 0) GROUP BY lots.id`.
  - `Future<double> remainingGrams(String lotId)`.
  - `Future<String> insert(String coffeeId, LotDraft)`, `update(String id, LotDraft)`,
    `setArchived(String id, bool)` (bumps `updatedAt`).
  - `delete(String id)`, which throws `StockInUseException` if any brew references the lot.
- `depletion.dart` (ADR-0009): `DepletionResult { List<String> archived; List<String> proposed; }`.
  `DepletionService(LotsRepository, AppDatabase, {required bool Function() autoArchive})` has
  `Future<DepletionResult> track(Set<String> lotIds, Future<void> Function() change)`:
  - In one transaction, it reads remaining before, runs `change`, then reads remaining after.
  - For each lot that `crossedDepletion` and is not archived: auto on → `setArchived(true)` and add it to
    `archived`; off → add it to `proposed`.
- `depletion_prompt.dart`: `Future<void> resolveDepletion(BuildContext, WidgetRef, DepletionResult)`.
  - For each proposed lot: `showConfirmDialog` (`lotDepletedTitle/Message`, confirm `lotArchive`) →
    archive.
  - For each archived lot: a SnackBar `lotArchivedSnack` with the action `commonUndo` → unarchive.
- `stock_providers.dart`: `lotsRepositoryProvider`, `lotStocksProvider`
  (`StreamProvider<List<LotStock>>`), `activeLotStocksProvider` (not archived; the M4 lot picker
  uses it), and `depletionServiceProvider` (`autoArchive: () => ref.read(settingsProvider).autoArchiveFinishedLots`).

### 2.5 Stock feature data — `lib/features/stock/data/`
- `coffees_repository.dart`:
  - `CoffeeDraft`: roaster, name, region, farm, notes, and `Map<CatalogKind, List<String>> itemIds`.
  - `CoffeeView`: `Coffee coffee`, `Map<CatalogKind, List<CatalogItem>> items`.
  - `CoffeesRepository(AppDatabase, {now})` methods:
    - `Stream<List<CoffeeView>> watchAll()`, built from one join query grouped in Dart.
    - `Stream<CoffeeView?> watch(String id)`.
    - `Future<String> create(CoffeeDraft, {LotDraft? firstLot})` runs in one transaction.
    - `update(String id, CoffeeDraft)` replaces the links and bumps `updatedAt`.
    - `delete(String id)` throws `StockInUseException` if any of the coffee's lots has brews.
      Otherwise its lots and links cascade.
  - Single-valued kinds are asserted to have at most one id.
- `stock_overview.dart` (pure, unit-tested): `enum StockFilter { inStock, all }`,
  `class CoffeeStock { CoffeeView view; List<LotStock> active; List<LotStock> archived; }` and
  `List<CoffeeStock> buildStockOverview({coffees, lots, filter, query, String Function(CatalogItem) labelOf})`.
  - Filter `inStock` keeps coffees with at least one active lot.
  - The query matches roaster, name or origin label (case-insensitive contains).
  - Coffees sort by roaster, then name; coffees with no roaster come last.
  - Active lots sort by `roastDate` ascending (oldest first, i.e. use it first), with nulls last, then
    by `createdAt`.

### 2.6 Settings
`AppSettings.autoArchiveFinishedLots` (`bool`, default **false**, JSON key of the same name). It is added
to the constructor, `fromJson` (with `_boolOf` fallback), `toJson`, `copyWith`, `==` and `hashCode`.
It is a new key, so it needs no migration. The Settings screen gets a `SettingTile<bool>` in the Stock
section (`settingsAutoArchive`).

### 2.7 Export implications (ADR-0010)
`lib/core/export/export_serializer.dart` holds
`const exportSerializer = ValueSerializer.defaults(serializeDateTimeValuesAsString: true)`.
Rows use drift's generated `toJson(serializer: exportSerializer)` / `fromJson`. Nothing is hand-written.
M2 adds the following to `data.json` (`schemaVersion` = DB version = **2**):
- `catalogItems`: `id, kind, builtInKey, label, createdAt, updatedAt` (built-ins included).
- `coffees`: `id, roaster, name, region, farm, notes, createdAt, updatedAt`.
- `coffeeCatalogItems`: `coffeeId, itemId`.
- `lots`: `id, coffeeId, weightGrams, roastDate, purchaseDate, price, lowStockThresholdGrams, archived, notes, createdAt, updatedAt`.
- `brews`: `id, lotId, doseGrams, brewedAt, createdAt, updatedAt` (empty until M4).
- `settings.autoArchiveFinishedLots`.

Merge rule for M6: link rows belong to their coffee. When the imported coffee wins by `updatedAt`, its
links replace the device's links.

## 3. UI

### 3.1 Shared kit — `lib/core/ui/` (Dario)
- `choice_sheet.dart`: one private sheet widget behind two entry points.
  - `showChoiceSheet<T>` gains `bool searchable = false` and `Future<T> Function(String)? onCreate`.
    Its return type stays `({T value})?`.
  - New `showMultiChoiceSheet<T>({context, title, options, selected, labelOf, searchable, onCreate})`
    returns `Future<List<T>?>`, with `null` = dismissed. It uses checkboxes, and its **Done** button
    sits in a `HandedActionArea`.
  - Search filters the options by a case-insensitive `contains` on `labelOf`.
  - When `onCreate != null` and the trimmed query matches no option label (case-insensitive), the sheet
    shows the tile `catalogAddCustom(query)`. Tapping it awaits `onCreate`: in single mode it pops with
    the result, in multi mode it selects the result.
  - `SettingTile` keeps working unchanged.
- `picker_field.dart`:
  `PickerField({required String label, String? value, required VoidCallback onTap, VoidCallback? onClear, String? helperText})`.
  A read-only field with the input look; the base of `DateField` and `CatalogField`.
- `date_field.dart`: `DateField({label, DateTime? value, required ValueChanged<DateTime?> onChanged})`.
  It opens `showDatePicker` (lastDate = today), returns `DateTime.utc(y, m, d)`, and can be cleared.
- `number_field.dart`:
  `NumberField({label, controller, int decimals = 0, num? min, num? max, bool required = false, suffixText, hintText, helperText})`.
  - A `TextFormField` with a numeric keyboard.
  - It validates with `parseDecimal` and shows `validationRequired`, `validationNumber` or
    `validationRange(min, max)`.
  - One widget covers grams, threshold and price.
- `confirm_dialog.dart`:
  `Future<bool> showConfirmDialog({context, title, message, confirmLabel, bool destructive = false})`.
  It returns false on dismiss. The cancel label is `MaterialLocalizations.cancelButtonLabel`.
- `status_chip.dart`: `enum StatusTone { positive, warning, danger, neutral }`,
  `StatusChip({required String label, required StatusTone tone})`. The tone is mapped to theme roles.
  Add an `AppColors.warning` pair for light and dark if no role fits; red stays reserved.
- `tokens.dart`: `Sizes.fabClearance` (bottom list padding, so the FAB never covers the last row).
  `theme.dart`: checkbox selected color = `secondary`; check `SegmentedButton` and `SearchBar` in dark
  mode.
- `lib/core/utils/` (Sergio, S1):
  - `ids.dart`: `String newId()` (UUID v4).
  - `dates.dart`: `calendarDateUtc(DateTime local)`, `daysSince(DateTime dateUtc, {DateTime? now})`.
  - `numbers.dart`: `double? parseDecimal(String)`. It trims the input, accepts `,` or `.` as the single
    decimal separator, and does no grouping.

### 3.2 Routes and shell — `lib/app/`
- `AppShell`: replace `_Destination.showNewBrew` with `_ShellAction? action` (`icon`,
  `label(AppLocalizations)`, `onPressed(BuildContext)`). The action per tab:
  - Diary: `brewNew`, which still shows the coming-soon SnackBar.
  - Stock: `stockAddCoffee`, which runs `context.push(AppRoutes.coffeeNew)`.
  - Settings: no action.

  One FAB, placed at `handedness.fabLocation`.
- `AppRoutes` gets the routes below. They are **top-level** routes outside the shell, so they open full
  screen on the root navigator with no tab bar and no shell FAB. Declare `/coffees/new` before
  `/coffees/:coffeeId`.

  | Route | Helper |
  |---|---|
  | `coffeeNew = '/coffees/new'` | |
  | `/coffees/:coffeeId` | `coffee(id)` |
  | `/coffees/:coffeeId/edit` | `coffeeEdit(id)` |
  | `/coffees/:coffeeId/lots/new` | `lotNew(coffeeId)` |
  | `/lots/:lotId/edit` | `lotEdit(id)` |

### 3.3 Screens — `lib/features/stock/ui/`
Every file stays ≤ 300 lines, so widgets are split out into `widgets/`.
- `stock_screen.dart` (`ConsumerStatefulWidget`):
  - The AppBar, then a `SearchBar` (`stockSearchHint`) and a `SegmentedButton<StockFilter>`
    (`stockFilterInStock` / `stockFilterAll`). The filter and query are local state.
  - A list of `CoffeeStockCard`s from `buildStockOverview`, with bottom padding `Sizes.fabClearance`.
  - Empty states:
    - No coffees at all: `stockEmpty*`.
    - The filter hides everything: `stockNothingInStock*`.
    - The search matches nothing: `commonNoResults`.
- `widgets/coffee_stock_card.dart`: a `Card` that opens the detail screen when tapped.
  - Title: the name. Subtitle: roaster · origin label.
  - One `LotTile(compact: true)` per active lot, or `stockCoffeeNoBags` when there are none.
- `widgets/lot_tile.dart`: `LotTile({required LotStock stock, required int threshold, bool compact = false, VoidCallback? onTap, Widget? trailing})`.
  - Shows `stockRemaining(remaining, weight)` ("180 of 250 g left") with a `LinearProgressIndicator`
    (clamped 0–1, `tertiary`).
  - Shows the roast date + `stockDaysOffRoast(days)`, or the purchase date when there is no roast date.
  - Shows a `StatusChip`: low → warning, finished → neutral, overdrawn → danger, archived → neutral.
  - Grams are shown rounded to an integer with `unitGrams` (decimal grams come in M4).
- `coffee_detail_screen.dart`:
  - The AppBar menu has `coffeeEdit` and `coffeeDelete`.
  - The header shows roaster, name, origin (+ region, farm), process, roast level and varieties.
    Flavor notes are green `Chip`s. Then the notes.
  - Sections: `SectionHeader(coffeeBags)` lists the active `LotTile`s (tap → `lotEdit`; the trailing
    menu has archive, delete). `coffeeArchivedBags` lists the archived ones (the menu has unarchive,
    delete).
  - An overdrawn lot shows `stockOverdrawnHint`.
  - Primary action: FAB `coffeeAddBag` at the handed location.
  - Delete:
    - `showConfirmDialog(destructive)` with `coffeeDeleteMessage(bagCount)`.
    - `StockInUseException` → SnackBar `stockInUseError`.
    - Any other `Exception` → `commonSaveError`.
- `coffee_form_screen.dart` (`coffeeId == null` creates a coffee):
  - Fields: `TextFormField`s for roaster and name (required). `CatalogField`s for origin, process,
    roast level, varieties and flavor. Region and farm text fields, and a multiline notes field.
  - When creating, a `SectionHeader(coffeeFirstBag)` + `LotFields` follow; an empty weight means no lot
    (`coffeeFirstBagHint`).
  - Save is a `FilledButton` inside `HandedActionArea` (`bottomNavigationBar`).
  - On create, `pushReplacement(coffee(id))`; on edit, `pop`.
  - A `PopScope` asks `commonDiscardTitle` when the form is dirty.
- `widgets/lot_fields.dart`: the `LotFieldsController` (text controllers + dates, `LotDraft? toDraft()`)
  and the `LotFields` widget. It is used by **both** forms:
  - Weight: `NumberField`, suffix g, 1–100000.
  - Roast date and purchase date (default: today): `DateField`s.
  - Price: `NumberField`, 2 decimals, min 0, max 1,000,000.
  - Low-stock threshold: optional, 0–5000. Its hint is `fieldLowStockHint(settings default)`.
  - Notes.
- `lot_form_screen.dart` (new: `coffeeId`; edit: `lotId`):
  - On edit, if the weight is below the used grams, it shows the inline helper `lotWeightBelowUsed(used)`.
    Saving is still allowed.
  - Save runs through
    `depletionService.track({lotId}, () => repo.update(...))` → `resolveDepletion` → `pop`.
- Settings screen: add the auto-archive `SettingTile<bool>`.

### 3.4 Strings (EN template + IT), Dario
Every key has a description. The bags are called "bag(s)" in the UI; the code says "lot".
- **Catalog:**
  - One `select` message per kind, placeholder `key`, `other{}`: `catalogOrigin`, `catalogProcess`,
    `catalogRoastLevel`, `catalogVariety`, `catalogFlavor`.
  - `catalogKind` (a `select` over the kind names).
  - `catalogAddCustom` (`Add “{label}”`) and `catalogSearchHint`.
- **Stock:**
  - Actions, filter, search: `stockAddCoffee`, `stockFilterInStock`, `stockFilterAll`, `stockSearchHint`.
  - Empty and info texts: `stockNothingInStockTitle|Message`, `stockCoffeeNoBags`, `stockOverdrawnHint`,
    `stockInUseError`.
  - Remaining and roast age: `stockRemaining` (`{remaining} of {total} g left`, int), `stockDaysOffRoast`
    (plural, `=0{Roasted today}`).
  - Status labels: `stockStatusLow|Finished|Overdrawn|Archived`.
  - Review `stockEmptyTitle|Message`, which now mean "no coffees yet".
- **Coffee:** `coffeeNew`, `coffeeEditTitle`, `coffeeEdit`, `coffeeDelete`, `coffeeDeleteTitle`,
  `coffeeDeleteMessage` (plural on the bag count), `coffeeBags`, `coffeeArchivedBags`, `coffeeAddBag`,
  `coffeeFirstBag`, `coffeeFirstBagHint`, `coffeeNoBagsTitle|Message`.
- **Fields:** `fieldRoaster`, `fieldName`, `fieldRegion`, `fieldFarm`, `fieldNotes`, `fieldWeight`,
  `fieldRoastDate`, `fieldPurchaseDate`, `fieldPrice`, `fieldLowStock`, `fieldLowStockHint`
  (`Default: {grams} g`), `unitGramsSuffix`.
- **Lot:**
  - Screens and menu: `lotNew`, `lotEditTitle`, `lotArchive`, `lotUnarchive`, `lotDelete`,
    `lotDeleteTitle`, `lotDeleteMessage`.
  - Depletion: `lotDepletedTitle`, `lotDepletedMessage`, `lotArchivedSnack`, `lotWeightBelowUsed`.
- **Common:** `commonSave`, `commonDelete`, `commonUndo`, `commonNotNow`, `commonNotSet`,
  `commonNoResults`, `commonDiscardTitle`, `commonDiscard`, `commonKeepEditing`, `commonSaveError`.
- **Validation:** `validationRequired`, `validationNumber`, `validationRange` (`{min}`–`{max}`).
- **Settings:** `settingsAutoArchive`.

The country, variety and flavor names are proper translations. Italian examples: "Etiopia", "Costa
d'Avorio", "Lampone".

## 4. Tasks (order: S1 → D1 → S2; Tommaso starts the unit tests after S1)

**S1 — Sergio: data layer.** Covers §2 (except `catalog_labels.dart`, `catalog_field.dart` and
`depletion_prompt.dart`) and `lib/core/utils/`. AC:
- `build_runner`, `make-migrations` and the CI step are clean.
- v2 snapshot + steps + generated migration tests are committed.
- No query reads remaining grams in a different way than `LotsRepository.watchAll/remainingGrams`.
- `AppSettings` round-trips the new key.

**D1 — Dario: kit + strings.** Covers §3.1 (except `utils`), `catalog_labels.dart`,
`catalog_field.dart`, ARB EN+IT (§3.4), and the DESIGN.md component kit. The Stock tab's primary action
becomes "Add coffee". AC:
- The sheet, field and chip widgets contain no stock- or catalog-specific code (except
  `catalog_*.dart`).
- No hex values or spacing outside tokens/theme; dark mode checked.
- Every built-in key has a non-empty label in EN and IT.

**S2 — Sergio: screens.** Covers §3.2, §3.3 and the depletion prompt. AC:
- Primary actions are only the handed FAB or a child of `HandedActionArea`.
- No hard-coded strings or colors.
- No `on Object` catches. Errors are `on StockInUseException` / `on Exception` with localized
  SnackBars.
- No per-kind `if`/`switch` outside `catalog_kind.dart` and `catalog_labels.dart`.
- Never work around a kit defect locally: report it to Dario.

**T1 — Tommaso: tests.** Reuse `createTestDb`, `pumpCoffeeDiary` and `appLocalizationsDelegates`.
- Unit tests:
  - `core/utils`:
    - `newId` matches the v4 regex, and 1000 ids are unique.
    - `calendarDateUtc` does not shift the day for UTC+14 or UTC−12 inputs.
    - `parseDecimal('12,5'|'12.5'|'1.2,3'|''|'x')`.
  - `core/stock/stock_math_test`: the status boundaries (remaining = threshold is ok, threshold 0, −0.1,
    0); `roundGrams(0.1 + 0.2)`; the `crossedDepletion` truth table.
  - `core/catalog/catalog_repository_test`:
    - Seeding twice gives the same count; ids are deterministic.
    - `createCustom` trims, rejects blank and dedupes case-insensitively.
    - `watch(kind)` returns only that kind.
  - `core/catalog/catalog_labels_test`:
    - Every built-in key is non-empty in **both** locales, via `lookupAppLocalizations`.
    - An unknown key falls back to the key.
    - Roast-level order is kept; the other kinds sort by label.
  - `core/stock/lots_repository_test`:
    - Remaining with no brews, with brews, and negative; a brew insert makes the stream emit.
    - Archive and unarchive bump `updatedAt`.
    - Deleting a lot with brews throws `StockInUseException`.
  - `core/stock/depletion_test`:
    - A crossing lot is archived when auto is on and proposed when off.
    - No result when the lot does not cross, is already ≤ 0 before the change, or is already archived.
    - The change and the auto-archive are atomic: a throwing `change` archives nothing.
  - `features/stock/coffees_repository_test`:
    - `create` with links + first lot.
    - `update` replaces the links.
    - `delete` cascades lots and links, and is blocked when there are brews.
    - Blank text is stored as `null`.
  - `features/stock/stock_overview_test`: filter, search (roaster, name, localized origin), and both
    sort orders.
  - `core/export/export_serializer_test`: rows of every M2 table go through `toJson` → `fromJson` and
    come back equal. The keys equal the §2.7 lists, and dates are ISO strings ending in `Z`.
  - `core/settings/app_settings_test`: the new key's default and its fallback.
  - `core/db/app_database_test`: schema version 2, and the 5 tables exist.
- Migration test, `test/drift/app_database/migration_test.dart` (generated, then extended):
  - v1 → v2 passes `migrateAndValidate`.
  - A v1 `settings` row survives the migration.
  - Built-ins are present after the upgrade.
- Widget tests:
  - `core/ui/choice_sheet_test`:
    - Search filters the list.
    - The add tile is hidden on an exact match (case-insensitive) and returns the created value.
    - The multi sheet returns its selection on Done, and `null` on dismiss.
  - `number_field`, `date_field`, `confirm_dialog`.
- Stock flow tests:
  - Add a coffee end to end: name, built-in origin, a custom process created in the sheet, weight 250,
    save. The coffee is listed with "250 of 250 g left".
  - Inserted brews show the low, finished and overdrawn badges.
  - Archive moves a lot to "Archived bags", and filter "All" shows the coffee.
  - The delete confirm works, and so does the blocked-delete message.
  - Lot edit with a crossing weight: the prompt appears (auto off), and the SnackBar + Undo appears
    (auto on).
  - The FAB reads "Add coffee" on Stock, follows handedness, and is absent on the full-screen routes.
  - In IT, the stock screen and forms render with Italian catalog labels (e.g. "Etiopia").
  - The settings auto-archive tile persists.

## 5. Definition of done
- CI is green, including the new drift-schema step. `flutter analyze` reports 0 issues.
- EN and IT are complete. ARCHITECTURE (data model, layout, export) and DESIGN are updated.
  CHANGELOG has the M2 entry.
- The migration test is committed. There is no new dependency.
- Rita's checklist passes. The owner tests on a device before merge.

**Deferred** (not M2):
- M4: when a brew save auto-archives several lots, show ONE SnackBar with a count and a single Undo (review L4).
- ~~M6: imported dates before the DateField's `firstDate` must not assert — clamp or relax `firstDate` (review L6).~~
  **Resolved in M6** (m6 §5.1): `firstDate` = the earlier of `DateTime(2000)` and the current value; data is never clamped.
- Later: error state for stock/detail/form streams instead of a blank screen (review L5).
- Coffee photo (M7).
- Renaming and deleting custom catalog values (M3 generic scaffold).
- Mapping custom origins to an ISO code (deferred, ADR-0028).
- Roaster autocomplete.
- Currency.
- Decimal grams display (M4).
- Low-stock notifications (badges only).
