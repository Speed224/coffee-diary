# ADR-0009: Brews table skeleton in M2, and one transition-based depletion check

- Status: Accepted · 2026-11-30 (implemented in M2). Usage source partly superseded by ADR-0054 (2026-12-04):
  remaining = weight − brews − grams removed; the depletion check is unchanged.
- Builds on ADR-0002 (remaining stock is derived, never stored).

## Context
Remaining grams = `lot.weightGrams − Σ brews.doseGrams`, but brews arrive in M4. M2 must show
remaining grams, low-stock and negative states, and the "auto-archive / propose archive" behaviour,
so that M4 only plugs brews in. Depletion happens in two places: when a brew is saved or edited (M4),
and when a lot's weight is lowered (M2).

## Options for the usage source
- **A. Create a minimal `brews` table now** (`id, lotId, doseGrams, brewedAt, createdAt, updatedAt`).
  The remaining query is final SQL. M4 adds its columns with a migration. **(chosen)**
  - Pro: real SQL and real streams. Tests insert brew rows to cover remaining, negative and
    depletion math now.
  - Con: a table with no UI in M2. M4 must write a migration that adds NOT NULL columns (e.g.
    `methodId`) through a table rebuild.
- **B. A `UsageSource` interface returning 0 until M4.**
  - Pro: no speculative schema.
  - Con: the remaining query and stream merging would be rewritten in M4, and nothing about the
    math is tested against SQL until then.

## Options for the depletion trigger
- **State-based** ("remaining ≤ 0 and not archived"). A user who declines archiving, or who unarchives
  a finished lot, would be asked again (or re-archived) on every save.
- **Transition-based** (remaining went from > 0 to ≤ 0 during this change). **(chosen)**
  - It asks or archives exactly once per depletion.
  - A manual unarchive sticks.

## Decision
- M2 creates `brews` with the columns above. `brews.lotId` is `ON DELETE RESTRICT`, so a lot or coffee
  with brews cannot be deleted; the UI suggests archiving instead. M4 owns the table from then on.
- One API in `lib/core/stock/depletion.dart`:
  `DepletionService.track(Set<String> lotIds, Future<void> Function() change)`. It reads the remaining
  grams of each lot, runs `change`, reads them again, all in one transaction. For every non-archived lot
  that crossed to ≤ 0 grams, it auto-archives the lot (setting on) or proposes it (setting off).
  `resolveDepletion(context, ref, result)` is the one UI follow-up: a confirm dialog for proposals, and
  a SnackBar with Undo for auto-archives.
- The `autoArchiveFinishedLots` setting defaults to **off**. Negative stock is allowed and may mean the
  bag weight was wrong, so hiding a lot without asking would be surprising.

## Consequences
M4's brew save and brew edit wrap their writes in `track({oldLotId, newLotId}, ...)` and call
`resolveDepletion`, with no new depletion code.
