# ADR-0058: Schema and export v21: brew TDS, favourite coffee, grinder burrs, maintenance items

- Status: Accepted · 2026-12-05 (to be implemented in R19, schema **v21**; spec `docs/specs/r19-brew-tools.md` §1–2)
- Builds on ADR-0010/0020 (export, import, merge), ADR-0011 (method behaviour is data), ADR-0035 (grinder scales),
  ADR-0043 (sync targets), ADR-0052 (text enums with a fallback), ADR-0057 (maintenance model).

## Context
R19 (owner, 2026-12-05) adds persisted data in four places: the TDS of a brew (with a computed extraction yield),
a favourite flag on a coffee, a grinder's burr type and size, and maintenance items. Golden rule 4: every field is
exported and imported in the same change. One drift migration is wanted (v20 → v21), not one per feature.

## Options and decisions

### TDS: a brew column, not a `BrewField`
- **`BrewField.tds`** (method config, `BrewValues`). Rejected: `BrewValues` is shared with recipes, so recipes
  would gain a TDS they can never have (a measurement of a made cup); every method form would grow a toggle; and
  `BrewField` is a strict persisted enum (a value needs a bump and touches sync records of methods).
- **`brews.tdsPercent` REAL nullable (chosen)**, like the brew's water (ADR-0039: per-brew facts that are not recipe
  values live on the brew row). The form shows it whenever the method shows "Coffee in cup" (R25: last, behind "Add TDS"),
  so its visibility is still data (method fields), with no method branch.
- Rule `checkTds` (`core/brew/extraction.dart`): 0.01–30 %, at most 2 decimals (rejected, never rounded).
- **Extraction yield is derived**, never stored: `tds × beverageGrams ÷ doseGrams` (`extractionYield`, the only
  formula), ideal 18–22 % as data. The CSV writes both (EY derived at export).

### Favourite: `coffees.favorite` BOOLEAN NOT NULL DEFAULT false
- A coffee-level flag (the owner: a coffee, never a bag). Not in coffee links (personal, like notes), not in CSV.
- `CoffeesRepository.setFavorite` changes only that column and `updatedAt`; merge follows the coffee row.

### Burrs: `grinders.burrType` TEXT nullable + `grinders.burrSizeMm` INTEGER nullable
- Type as text with a fallback (`BurrType` = `conical`, `flat`, `blade`; unknown kept, shown as unset), like
  `MethodIcon` and `LabelColor`: descriptive, not behaviour, so a later value needs no bump.
- Size 10–150 whole mm, null for blade grinders (`checkGrinderBurrs`). The suggested list (38–98 mm) is UI data,
  not a rule.
- **Sync:** the `grinders` target becomes record schema 2 with both fields. Both default to null, so baselines of
  linked schema 1 records stay equal under `SyncContentEquality` (a missing key = null) and nothing is released by
  the upgrade. Datasets with schema 1 records still sync. No grinder dataset is added in R19.

### Maintenance items: new table, array after `grinders`
- Model in ADR-0057. Export key `maintenanceItems`, placed after `grinders` (parent first),
  `exportReferences['maintenanceItems'] = {'grinderId': 'grinders'}`, check `checkMaintenanceItemRow`, `name`
  normalized (trim). `lastDoneAt` is an instant, not a date-only column.

### One migration and one export step
- DB `from20To21`: `addColumn` × 4 (the NOT NULL `favorite` with its constant default), `create` table + index.
- `exportSteps[20]` = `_v20To21`: sets `favorite: false` on every coffee row of a v20 file (drift's `fromJson` needs
  the key; mirrors the DB default). TDS and burrs are absent = null; `maintenanceItems` is absent = none.
  Fixture `test/fixtures/export/v20.json`.
- Settings gain `guideVoice` and `stockFavoritesOnly` (new keys, no migration, defaults on import).

## Consequences
- `data.json` arrays: `catalogItems, coffees, coffeeCatalogItems, lots, lotWithdrawals, grinders,
  maintenanceItems, waters, brewMethods, recipes, brews, ratings, ratingFlavorTags, syncSources, syncRecords`.
- A v21 file is refused by older apps, as with every bump. Merge needs no new code (generic upsert by id, strictly
  newer `updatedAt` wins).
- Derived values (extraction yield, grams ground, due state) are never exported.
- Registry guard tests cover the new table (export list, FK map vs `PRAGMA foreign_key_list`, `exportSteps` keys
  1..20); the migration test covers v20 → v21.
