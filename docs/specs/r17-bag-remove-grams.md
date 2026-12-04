# R17 — Remove grams from a bag (spec)

Owner: **Arturo** · Owner request 2026-12-04 · Branch `feat/bag-remove-grams` (off `main` 49b6786 = rc.20)
· ADR-**0054** · Schema **v18 → v19** · No new dependency, no permission, export format gains one array.

Owner decisions: `docs/OWNER_DECISIONS.md` → "Remove grams from a bag (R17, 2026-12-04)" (binding).
Origin: "devo poter scaricare la quantità di un sacchetto senza fare un caffè".

How each golden rule applies:
- Offline: everything is local.
- Reuse: one remaining-grams formula (`LotStock`), one depletion check (`DepletionService.track`), one follow-up
  (`resolveDepletion`, extended), the existing `EntityAction` menus, `showSafeSheet`, `NumberField`,
  `HandedActionArea` and `CappedList`.
- Lightweight: one table, no package.
- Exportable: a new `lotWithdrawals` array in the same change.
- Localized: EN and IT.
- One-hand: the sheet's action is at the hand side.
- Metric: grams.

## 0. Decisions (RG1–RG14)

"Owner" = binding owner decision (2026-12-04). "CD" = **coordinator decision (to validate)**, proposed here.

| # | Decision | Source |
|---|---|---|
| RG1 | "Remove grams" / "Togli grammi" is in the **bag menu** (`lotActions`: ⋮ and long-press, the same menu), first, before Archive / Unarchive and Delete. It is offered for archived bags too (one rule; an archived bag can still lose grams). | Owner (place) + CD (archived too) |
| RG2 | Stock cards show bags without their own menu (compact rows inside the coffee card; a second long-press target inside the card would break "⋮ and long-press are the same menu"). So the **coffee menu** (`coffeeActions`, used by the Stock card and by the coffee detail's app bar) gets "Remove grams" too, shown only when the coffee has at least one active bag. With one active bag the sheet opens on it; with more, the sheet starts with a bag choice. | CD (how "in Stock" is met) |
| RG3 | The sheet: grams (required, metric, up to 1 decimal, 0.1–100,000 g) and "Reason (optional)" (≤ 100 characters). One labelled button "Remove" / "Togli" at the hand side. Dismissing the sheet (tap outside, swipe, Back) cancels and writes nothing. It is an action, not a choice sheet, so it does not apply on dismiss. | Owner (fields) + CD (button, dismiss) |
| RG4 | **More than what is left is allowed**, with a warning under the field (not an error, the button stays enabled): "More than the 12 g left: the bag will be overdrawn". This is how brews already work: PRODUCT F2 says "warn, allow negative", and `remainingAfterBrew` never clamps. The remaining grams are an estimate (doses typed by hand, bag weights rounded), and the removal records what the user did. Refusing would push the user to edit the bag weight, the correction the owner declined. A bag already at 0 or below accepts removals too. | CD (justified) |
| RG5 | After Remove: the sheet closes and **one** SnackBar "18 g removed" / "Tolti 18 g" shows with **Undo** (auto-dismiss, `snackActionDuration`). Undo deletes that removal. | Owner (undo) + CD (form) |
| RG6 | Depletion: the removal runs inside `DepletionService.track({lotId}, …)`. When it takes the bag from > 0 to ≤ 0, the usual follow-up applies: auto-archive (setting on) or the "Archive this bag?" dialog (setting off). Auto-archived: the single SnackBar reads "18 g removed · bag finished and archived" and its Undo also unarchives the bag. A bag the user archived from the dialog stays archived after Undo (as for a deleted brew, B15). An archived bag or a bag already ≤ 0 raises no depletion event. | CD (ADR-0009 reused) |
| RG7 | Low stock, the "in stock" filter, Stock sorting by grams left, the bag picker in the brew form and the overdrawn state all read `remainingGrams`, so removals count everywhere with no per-screen code. | CD (one formula) |
| RG8 | **History**: the bag screen (tap a bag → "Edit bag") shows a "History" / "Storico" section below the fields, in edit mode only. It lists the bag's brews and removals together, newest first. Rows: brew = method icon, "V60 · 18 g", date and time, tap opens the brew. Removal = remove icon, "Removed 18 g · Gave it away" (no reason: "Removed 18 g"), date and time, with ⋮ / long-press → Delete. At most 5 rows, then "Show N more" (`CappedList`). The section is hidden when empty. No bag history exists today (the Diary has no bag filter); a list of removals alone could not explain the number left, so brews are listed too. | Owner ("a row in the bag's history") + CD (where, what) |
| RG9 | Deleting a removal from the history has no confirm dialog. It gives the grams back and shows "18 g back in the bag" / "18 g tornati nel sacchetto" with **Undo**, which puts the same row back (same id and timestamps). It runs no depletion check, because it only adds grams. Undo restores the earlier state and runs no depletion check either. | Owner (undo) + CD |
| RG10 | **Stats ignore removals.** Brews, Coffee used, the consumption chart, cost per cup and brew times stay brew-only, and Spending (bags bought) is unchanged. A removal is not a cup: counting it would inflate "coffee used" and distort grams per brew and cost per cup. No Stats code changes. | CD (justified) |
| RG11 | No "set remaining" correction, no swipe action, no edit of a removal (delete and add again), no date field (`removedAt` = now). | Owner (first two) + CD |
| RG12 | Export/import: new array `lotWithdrawals` after `lots`; merge by id, newer `updatedAt` wins; schema v19; CSV unchanged; not synced. | Golden rule 4 + ADR-0054 |
| RG13 | The bag form's weight warning counts removals: "Brews and removed grams already took 260 g, more than this weight." The overdrawn hint names removals too. | CD (consistency) |
| RG14 | Deleting a bag deletes its removals (cascade). Only brews block a bag delete; the delete messages are unchanged. | CD (ADR-0054) |

## 1. Data model (ADR-0054)

### 1.1 Table — `lib/core/db/tables/lot_withdrawals_table.dart` (new)

```dart
/// Grams taken out of a bag without a brew (ADR-0054).
@DataClassName('LotWithdrawal')
@TableIndex(name: 'lot_withdrawals_lot', columns: {#lotId})
class LotWithdrawals extends Table with EntityColumns {
  /// The bag; removals are deleted with it.
  TextColumn get lotId =>
      text().references(Lots, #id, onDelete: KeyAction.cascade)();

  /// Grams removed: 0.1–100000, at most 1 decimal.
  RealColumn get grams => real()();

  /// When the grams were removed (UTC); set by the repository.
  DateTimeColumn get removedAt => dateTime()();

  /// Why, free text; trimmed, blank is null, at most 100 characters.
  TextColumn get reason => text().nullable()();
}
```

`AppDatabase`: add `LotWithdrawals` to `tables` (after `Lots`), `latestSchemaVersion = 19`, then
`dart run drift_dev make-migrations` (new `drift_schemas/app_database/drift_schema_v19.json`, regenerated
`app_database.steps.dart`) and:

```dart
from18To19: (m, schema) async {
  // Grams removed without a brew (ADR-0054).
  await m.create(schema.lotWithdrawals);
  await m.create(schema.lotWithdrawalsLot);
},
```

Fresh installs get the table from `createAll`. The schema version line in ARCHITECTURE becomes 19.

### 1.2 The one rule — `lib/core/stock/lot_rules.dart`

```dart
/// Most characters of a removal's reason.
const int maxWithdrawalReasonLength = 100;

/// The one rule for a removal (repository and import): grams finite,
/// 0.1–100000, at most 1 decimal (never rounded); reason trimmed, blank is
/// null, at most [maxWithdrawalReasonLength] characters.
/// Throws [ArgumentError] or [RangeError]; returns the stored values.
({double grams, String? reason}) checkWithdrawal({
  required double grams,
  String? reason,
});
```

Reuse, no second copy: the "at most N decimals" test inside `checkPourGrams` (`core/brew/pour_grams.dart`) moves
to `checkDecimals(double value, int decimals, String name)` in `lib/core/utils/numbers.dart`.
`checkPourGrams` and `checkWithdrawal` both call it.

### 1.3 Stock math — `lib/core/stock/stock_math.dart`

`LotStock` gains:

```dart
/// Sum of the grams removed from this bag without a brew (ADR-0054).
final double withdrawnGrams; // constructor: this.withdrawnGrams = 0

/// Grams that left the bag: brews plus removals.
double get takenGrams => usedGrams + withdrawnGrams;

/// Grams left, rounded to 0.1 g; negative when overdrawn.
double get remainingGrams => roundGrams(lot.weightGrams - takenGrams);
```

This is still the only formula. `remainingAfterBrew`, `stockStatusOf` and `crossedDepletion` are unchanged.

### 1.4 Repository — `lib/core/stock/lots_repository.dart`

- `_stockQuery`: keep the brews join. Add the removals as a **correlated subquery**:
  `subqueryExpression<double>(selectOnly(lotWithdrawals)..addColumns([grams.sum()])..where(lotId.equalsExp(lots.id)))`.
  Read it into `withdrawnGrams` (null → 0). Never a second join, because two joined child tables would multiply
  the sums.
  - The stream must re-emit when `lot_withdrawals` changes (test T2).
  - If drift does not track the subquery's table, use a `customSelect` with `readsFrom: {lots, brews,
    lotWithdrawals}` and the same columns. Record that as a deviation in this spec.
- `remainingGrams(lotId)`: also sums the bag's removals, and builds the value through `LotStock` (no inline
  arithmetic).
- New methods. Only this repository writes `lot_withdrawals`:

```dart
/// Records [grams] removed from bag [lotId] now; returns the stored row.
/// Throws NotFoundException for a missing bag, ArgumentError/RangeError via
/// checkWithdrawal.
Future<LotWithdrawal> removeGrams(String lotId, double grams, {String? reason});

/// Deletes removal [id]; returns the deleted row (for Undo), null if missing.
Future<LotWithdrawal?> deleteWithdrawal(String id);

/// Puts a deleted removal back exactly (same id, grams, reason, times).
/// Plain insert: if the bag is gone it throws (the UI shows commonSaveError).
Future<void> restoreWithdrawal(LotWithdrawal row);

/// The removals of bag [lotId], newest first (removedAt, then createdAt).
Stream<List<LotWithdrawal>> watchWithdrawals(String lotId);
```

- `delete(id)` keeps its brews check only. Removals go with the bag through the FK cascade.

`lib/core/stock/stock_providers.dart`: `lotWithdrawalsProvider =
StreamProvider.family<List<LotWithdrawal>, String>` over `watchWithdrawals`.

## 2. Export and import (golden rule 4)

| File | Change |
|---|---|
| `lib/core/export/export_tables.dart` | `ExportTable<LotWithdrawal>(key: 'lotWithdrawals', …, check: checkLotWithdrawal)` **right after `lots`**; `exportReferences['lotWithdrawals'] = {'lotId': 'lots'}` |
| `lib/core/export/row_checks.dart` | `void checkLotWithdrawal(LotWithdrawal row)` = `checkWithdrawal(grams: row.grams, reason: row.reason)`. The `reason` reaches it already in stored shape: the entry's `columnNormalizers: {'reason': …}` trims it and turns blank into null, as the repository stores it (the same pattern as `recipes.steps`). |
| `lib/core/export/export_migrations.dart` | `18: _same, // v19 added lotWithdrawals (a v18 file has none, ADR-0054)` |
| `test/fixtures/export/v18.json` | Fixture of a v18 export (Tommaso) |

- `data.json` row (fixed key order = column order, one row per line, rows by `id`):
  `{"id":"…","createdAt":"…Z","updatedAt":"…Z","lotId":"…","grams":18.0,"removedAt":"…Z","reason":"Regalato"}`.
  The serializer decides how `18.0` is written; the round-trip test pins it.
- Array order becomes: `catalogItems, coffees, coffeeCatalogItems, lots, lotWithdrawals, grinders, waters,
  brewMethods, recipes, brews, ratings, ratingFlavorTags, syncSources, syncRecords`.
- **Import:**
  - Rows are checked by `checkLotWithdrawal` (failure = `invalidData`).
  - `lotId` must resolve inside the file (`brokenReference`).
  - **Replace** loads the rows. **Merge** upserts by id; a strictly newer `updatedAt` wins and ties keep the
    device (the generic entity path, no new code).
  - A removal deleted on the device comes back when merging a file that has it, like every entity (no
    tombstones).
- `deleteAllRows` (replace import, local reset) covers the table through the registry.
- **CSV unchanged** (one row per brew).
- **Sync:** not a target. Bags are never synced (ADR-0043), and `r8-online-sync.md` needs no change. Run the
  sync guard test that compares `SyncUse`s with `exportReferences`.
- Found-backup summary (R16: coffees, bags, brews) unchanged.

## 3. UX

### 3.1 Entry points

- `lib/features/stock/ui/stock_actions.dart`:
  - `lotActions(context, ref, LotStock stock)` now takes the `LotStock`, because the sheet needs the grams left.
    Its first entry is `EntityAction(icon: Icons.remove_circle_outline, label: l10n.lotRemoveGrams, …)`, then
    archive and delete as today.
  - `coffeeActions(…, List<LotStock> activeBags = const [])` adds the same entry after "Edit" when `activeBags`
    is not empty (RG2).
  - Both call one function: `removeGrams(context, ref, bags: […], initialLotId: …)`. It opens the sheet, writes
    and follows up (§3.3).
- `coffee_detail_screen.dart`: pass `s` (the `LotStock`) to `lotActions` and `active` to `coffeeActions`.
- `stock_screen.dart`: pass `stock.active` to `coffeeActions`. The bag order is the one the card shows.

### 3.2 Sheet — `lib/features/stock/ui/widgets/remove_grams_sheet.dart` (Dario)

`Future<RemoveGramsInput?> showRemoveGramsSheet(BuildContext context, {required List<LotStock> bags,
required String initialLotId})`, where `RemoveGramsInput = ({String lotId, double grams, String? reason})`.
The sheet is pure: no repository, no providers beyond settings/handedness.

Layout through `showSafeSheet` (keyboard-aware, safe bottom margin), drag handle, top to bottom:
1. Title "Remove grams" / "Togli grammi".
2. Bag choice, only when `bags.length > 1`: one `ChoiceChip` per bag (Carta pill), label = roast date (else
   purchase date, else "Bag N") · grams left. The initial bag is selected.
3. `NumberField(label: l10n.lotRemoveGramsField, decimals: 1, min: 0.1, max: 100000, required: true,
   suffixText: 'g')`, autofocus, keyboard action Next.
   - Helper: the chosen bag's `stockRemaining(left, total)` (reused string).
   - When the typed grams exceed the grams left: helper `lotRemoveMoreThanLeft(left)` in the warning colour
     (RG4). It is not a validator error.
4. `TextFormField` "Reason (optional)" / "Motivo (facoltativo)", hint "Gave it away, spilled…",
   `maxLength: maxWithdrawalReasonLength`, sentence capitalisation, keyboard action Done.
5. `HandedActionArea` with one `FilledButton` "Remove" / "Togli": at the hand side, edge-safe (24 dp), never flush
   to the edge.
   - The button stays visible while the keyboard is up. The sheet rides on the keyboard; this is not the form
     page's Save, so the "Save hides with the keyboard" rule does not apply.
   - It acts at once (no first tap spent on ending the edit).
   - Validate, then `pop(input)`.

Dismiss = `null` = nothing written.

### 3.3 Write and follow-up — in `removeGrams(...)` (Sergio)

```dart
final input = await showRemoveGramsSheet(...); if (input == null) return;
late LotWithdrawal row;
final result = await depletion.track({input.lotId},
    () async => row = await repo.removeGrams(input.lotId, input.grams, reason: input.reason));
await resolveDepletion(context, ref, result,
    message: (archived) => archived == 0
        ? l10n.lotGramsRemoved(grams) : l10n.lotGramsRemovedArchived(grams),
    undo: () => repo.deleteWithdrawal(row.id));
```

Here `grams` is `formatFieldDecimal(locale, input.grams)` ("18", "18,5").

`lib/core/stock/depletion_prompt.dart`: `resolveDepletion` gains the optional
`String Function(int archivedCount)? message` and `Future<void> Function()? undo`. **With `undo`:**
- Proposals are asked first, as today.
- Then exactly one SnackBar `message(archived.length)` is shown, always, even when nothing was archived.
- Its Undo runs `undo()` and then unarchives the auto-archived bags.

**Without `undo`:** behaviour is unchanged (the brew paths). Every value is read before the first await, as
today.

### 3.4 History — `lib/features/stock/data/bag_history.dart` + lot form (Sergio; row widget by Dario)

- `BagHistoryEntry` holds either a `BrewEntry` or a `LotWithdrawal`, plus `at` (`brewedAt` / `removedAt`) and
  `grams`.
- `List<BagHistoryEntry> bagHistory(String lotId, List<BrewEntry> diary, List<LotWithdrawal> removals)` is pure.
  It keeps the brews whose `lotId` matches, then sorts newest first: `at` descending, then `createdAt`
  descending.
- `bagHistoryProvider = Provider.autoDispose.family<AsyncValue<List<BagHistoryEntry>>, String>` combines
  `diaryProvider` (reused, no new brew query) and `lotWithdrawalsProvider(lotId)`.
- `lot_form_screen.dart`, edit mode only: after `LotFields`, `SectionHeader(l10n.lotHistory)` +
  `CappedList(itemBuilder: BagHistoryTile(...))`, hidden when the list is empty. These are read-only rows inside
  the `FormPage` children: they do not mark the form dirty.
- `lib/features/stock/ui/widgets/bag_history_tile.dart` (Dario): **one** tile for both kinds. The kind supplies
  the data (leading icon, title, onTap, actions), with no copy per kind.
  - Brew: `MethodIconView`, `methodLabel(l10n, method) · {dose} g`, local date and time, `onTap` →
    `AppRoutes.brew(id)`.
  - Removal: `Icons.remove_circle_outline`, `lotHistoryRemoved(grams)` or `lotHistoryRemovedReason(grams,
    reason)`, local date and time, `RecordActions` + `RecordActionsButton` with one action `commonDelete` (no
    confirm).
- Delete: `final row = await repo.deleteWithdrawal(id)`. If it returns a row, show the SnackBar
  `lotGramsBack(grams)` with Undo → `repo.restoreWithdrawal(row)`. On an exception, show `commonSaveError`.
- `_weightHelper` uses `stock.takenGrams` and the updated `lotWeightBelowUsed` text (RG13).

### 3.5 Strings (`lib/core/l10n/app_en.arb` + `app_it.arb`, with `@` descriptions)

| Key | EN | IT |
|---|---|---|
| `lotRemoveGrams` | Remove grams | Togli grammi |
| `lotRemoveGramsField` | Grams | Grammi |
| `lotRemoveReason` | Reason (optional) | Motivo (facoltativo) |
| `lotRemoveReasonHint` | Gave it away, spilled… | Regalato, rovesciato… |
| `lotRemoveAction` | Remove | Togli |
| `lotRemoveMoreThanLeft` (`{left}` String) | More than the {left} g left: the bag will be overdrawn. | Più dei {left} g rimasti: il sacchetto andrà in negativo. |
| `lotGramsRemoved` (`{grams}` String) | {grams} g removed | Tolti {grams} g |
| `lotGramsRemovedArchived` (`{grams}`) | {grams} g removed · bag finished and archived | Tolti {grams} g · sacchetto finito e archiviato |
| `lotGramsBack` (`{grams}`) | {grams} g back in the bag | {grams} g tornati nel sacchetto |
| `lotHistory` | History | Storico |
| `lotHistoryRemoved` (`{grams}`) | Removed {grams} g | Tolti {grams} g |
| `lotHistoryRemovedReason` (`{grams}`, `{reason}`) | Removed {grams} g · {reason} | Tolti {grams} g · {reason} |
| `lotBagChoice` (`{n}` int) | Bag {n} | Sacchetto {n} |
| `lotWeightBelowUsed` (changed) | Brews and removed grams already took {used} g, more than this weight. | Estrazioni e grammi tolti hanno già preso {used} g, più di questo peso. |
| `stockOverdrawnHint` (changed) | More coffee left this bag than it held. Check its weight, your brews or the grams you removed. | Dal sacchetto è uscito più caffè di quanto ne contenesse. Controlla il peso, le estrazioni o i grammi tolti. |

Reused strings: `stockRemaining`, `commonDelete`, `commonUndo`, `commonSaveError`, `lotArchive`,
`lotDepletedTitle` / `lotDepletedMessage`.

### 3.6 One-hand, design, offline

- Menu entries live in the existing rounded menus (⋮ = long-press, open above the FABs).
- The sheet's button sits at the hand side through `HandedActionArea`, edge-safe. The bag chips and the fields
  are full width.
- The SnackBar dismisses itself.
- No new FAB, no swipe.
- Everything works in airplane mode; there is no network code.

## 4. Acceptance criteria

1. Bag menu (detail, ⋮ and long-press): "Remove grams" first; 18 → Remove; grams left go down by 18 in the
   detail, the Stock card and the brew form's bag picker. The SnackBar "18 g removed" has Undo, and Undo
   restores the number.
2. Stock card coffee menu: with 2 active bags the sheet shows the chips; the chosen bag is the one that changes.
   With no active bag the entry is absent.
3. Validation: empty, `0`, `0.05`, `1,5,5` and `100000.1` are refused inline; "18,5" and "18.5" are accepted; with 12 g
   left, 18 shows the overdrawn warning and Remove still works (−6 g, "Overdrawn" chip).
4. Depletion: 30 g left, remove 30 with auto-archive on → the bag is archived, one SnackBar with the archived
   text, Undo → 30 g and active. With auto-archive off → the "Archive this bag?" dialog, then the SnackBar.
5. History: the bag screen lists brews and removals newest first; a brew row opens the brew. Deleting a removal
   → grams back, the SnackBar "… back in the bag", Undo puts it back with the same id.
6. Stats (all cards) are identical before and after a removal.
7. Export → import (replace) → export: `data.json` is byte-identical with removals. Merge: newer `updatedAt`
   wins, ties keep the device. A v18 file imports with no removals. A removal pointing at a bag missing from the
   file is refused (`brokenReference`); grams 0 or 2 decimals are refused (`invalidData`).
8. Upgrading a v18 database keeps every row and adds the empty table. Deleting a bag (no brews) deletes its
   removals; deleting a coffee deletes its bags' removals.
9. EN and IT texts everywhere; no hard-coded strings; `flutter analyze` is clean; the touched areas' tests pass,
   then the full suite once before review.

## 5. Tasks

### Dario (D1) — sheet, history tile, strings
- `lib/core/l10n/app_en.arb`, `lib/core/l10n/app_it.arb`: keys of §3.5 (new + 2 changed).
- `lib/features/stock/ui/widgets/remove_grams_sheet.dart` (new): `showRemoveGramsSheet`, `RemoveGramsInput`
  (§3.2). Reuse `showSafeSheet`, `NumberField`, `HandedActionArea`, Carta chips; no providers except handedness.
- `lib/features/stock/ui/widgets/bag_history_tile.dart` (new): one tile for both entry kinds (§3.4). Reuse
  `MethodIconView`, `methodLabel`, `RecordActions`.
- `docs/DESIGN.md`: one line for the sheet (action button at the hand side, visible with the keyboard).

### Sergio (S1–S3)
- **S1 data:**
  - `lib/core/db/tables/lot_withdrawals_table.dart` (new).
  - `lib/core/db/app_database.dart`: table, v19, `from18To19`.
  - `drift_schemas/app_database/drift_schema_v19.json` and `lib/core/db/app_database.steps.dart` (via
    make-migrations).
  - `lib/core/utils/numbers.dart` (`checkDecimals`), `lib/core/brew/pour_grams.dart` (use it).
  - `lib/core/stock/lot_rules.dart` (`checkWithdrawal`, `maxWithdrawalReasonLength`).
  - `lib/core/stock/stock_math.dart` (`withdrawnGrams`, `takenGrams`).
  - `lib/core/stock/lots_repository.dart` (subquery, `remainingGrams`, the 4 methods).
  - `lib/core/stock/stock_providers.dart` (`lotWithdrawalsProvider`).
- **S2 export:**
  - `lib/core/export/export_tables.dart` (entry after `lots`, `reason` normalizer, FK map).
  - `lib/core/export/row_checks.dart` (`checkLotWithdrawal`).
  - `lib/core/export/export_migrations.dart` (`18: _same`).
- **S3 UI wiring:**
  - `lib/core/stock/depletion_prompt.dart` (`message` / `undo`).
  - `lib/features/stock/ui/stock_actions.dart` (`lotActions(LotStock)`, `coffeeActions(activeBags)`,
    `removeGrams`).
  - `lib/features/stock/ui/coffee_detail_screen.dart`, `lib/features/stock/ui/stock_screen.dart`.
  - `lib/features/stock/data/bag_history.dart` (new: entry, pure merge, provider).
  - `lib/features/stock/ui/lot_form_screen.dart` (history section, `_weightHelper` with `takenGrams`).
- Order: S1 → S2 → (D1) → S3. Record any contract deviation inline in this spec, marked by task.

### Tommaso (T1–T5) — lean, real behaviour, no language × theme matrix
- **T1 migration:** `test/drift/app_database/migration_v18_v19_test.dart`: v18 data is intact, the table and the
  index exist, and the FK cascades from the bag.
- **T2 stock math and repository:**
  - `test/core/stock/stock_math_test.dart`: `remainingGrams` with removals, 0.1 + 0.2 rounding, negative.
  - `test/core/stock/lots_repository_test.dart`:
    - `removeGrams` validation: 0, 0.05, 2 decimals, NaN, > 100000, reason trimmed / blank → null / 101
      characters, missing bag → `NotFoundException`.
    - `remainingGrams` includes removals.
    - **2 brews × 2 removals give the right sum** (no row multiplication).
    - `watchAll` re-emits on add and on delete.
    - `deleteWithdrawal` returns the row; `restoreWithdrawal` restores id and stamps.
    - A bag and a coffee delete cascade the removals.
  - `test/core/utils/numbers_test.dart`: `checkDecimals`.
- **T3 depletion and undo:**
  - `test/core/stock/depletion_test.dart`: a removal crossing to 0 (auto on / off); an archived bag or one
    already ≤ 0 raises no event.
  - `test/core/stock/depletion_prompt_test.dart`: with `undo`, exactly one SnackBar (archived and not), and Undo
    deletes the removal and unarchives; without `undo`, unchanged.
- **T4 export:**
  - `test/fixtures/export/v18.json`.
  - `test/core/export/round_trip_test.dart`: byte-identical with removals.
  - `test/core/export/export_migrations_test.dart`: v18 → v19.
  - `test/core/export/importer_test.dart`: merge newer wins, tie keeps the device, `brokenReference`,
    `invalidData`.
  - The registry guard tests (all tables, FK map vs PRAGMA, `exportSteps` keys) pass.
- **T5 widgets:**
  - `test/features/stock/remove_grams_sheet_test.dart`: inline errors; the over-remaining warning is not an
    error; chips only with > 1 bag; dismiss returns null; the button is at the hand side for one non-default
    handedness.
  - `test/features/stock/bag_history_test.dart`: pure `bagHistory` ordering and filtering, plus one widget test
    for delete → SnackBar → Undo.
  - One stats test: a removal leaves the brew count and coffee used unchanged (`test/features/stats/…`).
- Run `flutter test test/core/stock test/core/export test/drift test/features/stock` while working; the full
  suite runs once before Rita.

## 6. Out of scope
Editing a removal, a removal date picker, removals in the CSV or Stats, a "set remaining" correction (owner: no),
swipe actions (owner: no), a bag menu on the compact Stock rows.
