# ADR-0055: Bag opened date: an optional stored date, else the day of the first brew (schema v20)

- Status: Accepted · 2026-12-05 (to be implemented in R18, schema **v20**; spec `docs/specs/r18-bag-picker-rows.md`)
- Builds on ADR-0002 (derived values are never stored), ADR-0009/0054 (`LotStock` and the one stock query),
  ADR-0010/0020 (export and import), the date-only rule (`DateTime.utc(y, m, d)`).

## Context
Owner, 2026-12-05, approving the bag picker rows (R18): a bag shows "aperto 28 nov", and the bag form gets an
optional "Data di apertura". When the field is empty, the bag counts as opened on the day of its first brew; with
neither, it has no opened date. He also agreed to "aperto da N giorni" in the coffee detail and in Stock.

## Options
- **A. Stored only.** The user types the date. Rejected: most bags would never get one, so the picker chip and
  "aperto da N giorni" would almost never show.
- **B. Derived only** (first brew). Rejected: the owner wants to set the date himself (opened before the first
  logged brew, or a bag opened for someone else). It also gives no way to correct a wrong first brew.
- **C. Stamp `openedDate` when the first brew is saved.** Rejected:
  - It is a write side effect on every brew save. Deleting or moving that brew leaves a stale date. An import or
    merge of brews would not stamp it.
  - The user could not tell a date they typed from one the app wrote. Clearing the field would bring it back at
    the next brew.
- **D. An optional stored column plus a read-time fallback (chosen).**
  - `effective = lots.openedDate ?? local calendar day of min(brews.brewedAt)`.
  - Pro: no write side effects. It always matches the brews (delete the first brew and the date moves). What the
    user typed is never overwritten. It needs one nullable column.
  - Con: the effective date is computed on every read. It costs one more aggregate in a query that already
    groups by bag.

## Decision
1. **Column** `lots.openedDate`: `DateTimeColumn`, nullable, date-only (`DateTime.utc(y, m, d)`, never
   `toLocal()`).
   - Schema **v20**, with migration `from19To20`: `addColumn`.
   - It has no range rule beyond being a date. There is no cross-field rule against the roast or purchase date,
     the same as those two have none. `DateField` already refuses future days.
2. **The one derivation** lives in `core/stock/stock_math.dart`, in a pure function:

   ```dart
   DateTime? openedDateOf(DateTime? stored, DateTime? firstBrewedAt) =>
       stored ?? (firstBrewedAt == null ? null : calendarDateUtc(firstBrewedAt.toLocal()));
   ```

   - `firstBrewedAt` is an instant (UTC), so the local calendar day is taken from it. This is the only place a
     brew instant becomes a bag date.
   - `LotStock` gains `firstBrewedAt` and the getter `effectiveOpenedDate`. No screen computes the date itself.
3. **No extra query.** `LotsRepository._stockQuery` reads `min(brews.brewedAt)` next to the existing
   `sum(doseGrams)` and `max(brewedAt)`, in the same join and group. `watchAll` and `watchChoices` (the picker)
   get it with no N+1 query and no second join.
4. **Only brews open a bag.** Removals (ADR-0054) do not count: "Regalato" can mean the whole bag was given away
   unopened.
5. **Export:** `lots.openedDate` is in `data.json` as a date-only column (`dateOnlyColumns['lots']`).
   - `exportSteps[19]` is identity: absent in v19 means null. The fixture is `v19.json`.
   - CSV is unchanged.
   - The effective date is derived, so it is never exported.
   - Bags are not synced and do not travel in coffee links, so no other format changes.

## Consequences
- Golden rule 4 holds in the same change: the stored field is exported and imported. A v20 file is refused by
  older apps, as with every bump.
- The bag form shows the derived day as a hint while the field is empty. Saving with the field empty keeps it
  null, so the fallback stays live.
- "Opened N days ago" counts from the effective date with `daysSince`. A brew logged later for an earlier day
  does not exist, because `brewedAt` is not editable. If it ever becomes editable, the derivation follows it with
  no change here.
