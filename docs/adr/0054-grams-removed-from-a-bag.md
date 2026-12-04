# ADR-0054: Grams removed from a bag without a brew: a `lot_withdrawals` table (schema v19)

- Status: Accepted · 2026-12-04 (to be implemented in R17, schema **v19**; spec `docs/specs/r17-bag-remove-grams.md`)
- Supersedes in part: ADR-0009 "Context", the usage source `lot.weightGrams − Σ brews.doseGrams`. The usage
  is now brews **and** removals. The transition-based depletion check of ADR-0009 is unchanged and also runs
  around a removal.
- Builds on ADR-0002 (remaining stock is derived, never stored), ADR-0009 (`DepletionService.track`,
  `resolveDepletion`), ADR-0010/0020 (export and import, merge by id).

## Context
Owner, 2026-12-04: "devo poter scaricare la quantità di un sacchetto senza fare un caffè". Grams leave a bag
without a brew: given away, spilled, used for a test, thrown out. The owner chose a "Remove grams" action in the
bag's menu, with grams and an optional reason. It leaves a row in the bag's history, can be undone and is
exported. He did not want a "set remaining" correction.

Today the remaining grams are derived in one place (`LotStock.remainingGrams`, read through `LotsRepository`)
from the bag weight and the doses of the brews that use the bag.

## Options
- **A. A fake brew** (a `brews` row with only `doseGrams`, or a "removal" brew method). Rejected.
  - Brews need a method (`methodId` NOT NULL, `checkBrewValues`, method fields). A fake method is either a
    built-in that appears in method lists, pickers and sync rules, or a column that every brew query must filter.
  - It breaks every brew-based reader: the Diary, the rating reminders (an unrated "brew"), Stats (brew count,
    coffee used, cost per cup, brew times), the CSV (one row per brew), the share card and the "last used"
    defaults. Each needs a filter, and one missing filter is a wrong number. That is a code branch per reader,
    which golden rule 2 forbids.
- **B. Lower the bag weight** (edit `lots.weightGrams`). Rejected.
  - It loses the purchase fact. Price per kg and cost per cup are `price / weight` (PRODUCT OF8, ST8), so
    every past brew's cost would change.
  - It leaves no history row and gives no undo after a later edit. Two removals cannot be told apart.
  - It is the "set remaining" correction the owner declined.
  - `weightGrams` is an integer, so removals of 0.1 g could not be recorded.
- **C. A separate table `lot_withdrawals`, one row per removal (chosen).**
  - Pro: brews keep meaning "a cup made". Stats, the Diary, reminders, the CSV and the share card are untouched
    because they read brews only. The bag keeps its purchase facts. Each removal is a dated, exportable,
    deletable row (history and undo). It follows the existing entity, export and merge conventions with no new
    pattern.
  - Con: one more table, one migration, one more export array. The stock query sums a second table.
- **C′. A JSON list column on `lots`** (like `brews.pours`). Rejected. A removal is an event with its own life:
  delete one, undo it, merge two devices that each removed grams. A list on the bag row would make the bag's
  `updatedAt` the merge unit, so one device's removals would overwrite the other's.

## Decision
1. **Table `lot_withdrawals`** (`EntityColumns`: `id` uuid, `createdAt`, `updatedAt` UTC):
   - `lotId` TEXT → `lots(id)` **ON DELETE CASCADE**. Removals are part of the bag's history: deleting the bag,
     or its coffee, deletes them. Brews still block a bag delete (`StockInUseException`); removals do not.
   - `grams` REAL. Range 0.1–100,000 g, at most 1 decimal, finite. Too many decimals is rejected, never rounded.
   - `removedAt` DATETIME (UTC). When the grams were removed. It is set to now by the repository and is not
     editable in R17. It is kept apart from `createdAt` so that a later "edit the date" needs no schema change
     (the same reason `brews.brewedAt` exists).
   - `reason` TEXT nullable. Trimmed, blank stored as null, at most 100 characters.
   - Index `lot_withdrawals_lot` on `lotId`.
   - Data class `LotWithdrawal`, export key `lotWithdrawals`.
2. **One rule, one formula.**
   - `checkWithdrawal` in `core/stock/lot_rules.dart` is the only rule. The repository and the import check use
     it.
   - `LotStock` gains `withdrawnGrams` (default 0) and `takenGrams = usedGrams + withdrawnGrams`.
   - `remainingGrams = roundGrams(weight − takenGrams)` stays the only formula. `LotsRepository` reads both sums:
     brews through the existing join, removals through a correlated subquery, so rows are never multiplied.
   - Negative is still allowed (PRODUCT F2, "warn, allow negative").
3. **Writes only in `LotsRepository`:** `removeGrams`, `deleteWithdrawal` (returns the row for Undo),
   `restoreWithdrawal` (same id and timestamps), `watchWithdrawals`. The UI wraps `removeGrams` in
   `DepletionService.track`. `resolveDepletion` gains an optional message and undo, so a change that has its own
   Undo shows **one** SnackBar.
4. **Export and import:**
   - New array `lotWithdrawals` right after `lots` (parents first).
   - `exportReferences['lotWithdrawals'] = {'lotId': 'lots'}`. The row check is `checkLotWithdrawal`.
   - Merge works as for every entity: upsert by id, strictly newer `updatedAt` wins, ties keep the device.
   - `schemaVersion` 19. `exportSteps[18]` is the identity, because a v18 file has no removals. Fixture
     `v18.json`.
   - CSV unchanged (one row per brew).
   - Not a sync target (bags are never synced, ADR-0043).
5. **Not consumption.** Removals never count in Stats: brews, coffee used, cost per cup, brew times. Spending
   (bags bought) is unchanged.

## Consequences
- Every reader of remaining grams gets removals for free: the Stock list and filters, low-stock, the bag picker,
  `remainingAfterBrew`, depletion on a weight edit, and the bag form's weight warning (which now uses
  `takenGrams`).
- Merge cannot delete. A removal deleted on one device comes back when a file that still holds it is merged.
  Brews and every other entity behave the same way today (no tombstones).
- Registry guard tests catch a missing export entry or FK map line. The drift migration test covers v18 → v19.
- A later "edit a removal" (grams, reason, date) needs no schema change.
