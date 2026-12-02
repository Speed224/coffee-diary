# ADR-0038: User order of brew methods and grinders (`sortOrder`, schema v9)

- Status: Accepted · 2026-12-02 (owner feedback round 3, schema **v9**)
- Supersedes the "no manual ordering" line of ADR-0011 (and M3 P3).

## Context
The owner wants to order the brew methods and the grinders in Settings › Equipment, and to see that order in
every picker (brew form, recipe form, grinder picker, recipes list). Until v8 the order was derived:
built-ins in `BuiltInMethod` order then custom methods A–Z; grinders A–Z. No column held an order, so it must
be persisted (and, by golden rule 4, exported and imported).

## Options
1. **A settings key with the list of ids.** No migration, but a second source of truth that drifts from the
   rows (deleted ids, merge imports), and settings are not merged per row. Rejected.
2. **An `INTEGER sortOrder` column on `brew_methods` and `grinders`. (chosen)** One value per row, travels
   with the row through export and the per-row merge (newest `updatedAt` wins, ADR-0010).

## Decision
- `sortOrder INTEGER NOT NULL DEFAULT 0` on both tables. Ascending; ties fall back to the old default order
  (`compareMethods` / `sortGrinders` in `lib/core/equipment/equipment_order.dart`), so rows from a merge or
  a hand-made file never sort randomly.
- DB step v8 → v9: `addColumn` × 2, then positions 0..n-1 in the order the lists had (`defaultMethodPositions`,
  `defaultGrinderPositions`); `updatedAt` is not bumped (deterministic on every device).
- Export step 8 (`_v8To9`) applies the same functions to the file's rows. No CSV change (methods and grinders
  are not in the brews CSV beyond their names).
- New rows go last: `create` uses `nextSortOrder` (max + 1); `seedBuiltIns` appends missing built-ins after
  the existing rows in enum order (0..8 on a new device; a future built-in or a file without built-ins lands
  at the end).
- `reorder(ids)` puts the given ids first and keeps the others in their current order; only rows whose
  position changes are written, and they bump `updatedAt` (so the order wins in a merge).
- UI: `EntitySection.onReorder` makes a section of `EntityListPage` user-ordered (drag handle +
  "Move up"/"Move down" in the row menu, which are also screen reader actions). Only the shown section is
  reorderable; hidden methods and archived grinders keep their positions after it.
- Pickers (`MethodField`, `GrinderField`) list in the user order. Recency (M4) only picks the default
  method of a new brew; it no longer reorders the method picker.

## Consequences
- Two columns, no new table, no persisted-enum change. Older apps refuse v9 files (ADR-0010).
- After a merge of two devices with different orders, each row keeps the newer position; ties are resolved
  by the default order.
