# ADR-0011: Brew methods as data — seeded editable built-ins and a `BrewField` set column

- Status: Accepted · 2026-11-30 (to be implemented in M3)
- 2026-12-03: ADR-0047 adds the yield to every built-in and, for that one change, migrates every built-in row
  whose previous default lacked it (not only untouched rows); see its reasons.
- Builds on ADR-0008 (seeded built-ins with deterministic ids) and ADR-0009 (brews and stock).
- Changes the planned `brew_methods` / `recipes` rows in ARCHITECTURE (see "Consequences").
- Corrected 2026-11-30 before any default change shipped (M3 review): "untouched" built-in rows are
  defined by **content**, not by `updatedAt`. Hide/show and reset bump `updatedAt` (merge needs it, ADR-0010),
  so the old `updatedAt == builtInTimestamp` test would exclude a reset row from every future default.

## Context
F3/F4 say the brew form and timer depend on the method: which values are asked (dose, water, yield,
temperature, grinder, grind setting), whether the timer has a bloom phase, whether taps mark pours, and
how the ratio is computed. Golden rule 2 says this is data, not `if (method == espresso)`.
Nine methods are built in and must be localized. Users add their own. M4 reads the configuration;
M6 exports and merges it across devices.

## Options for storing a method's configuration
- **A. One boolean column per field** (`showWater`, `showYield`, ...).
  - Pro: plain SQL, no converter.
  - Con: every new field is a migration, and code must map 8 columns to a set everywhere.
- **B. A JSON settings blob** (`config TEXT`).
  - Con: no typed access, and an untyped object in the export.
- **C. One `fields` text column holding a set of `BrewField` names**, through a drift
  `JsonTypeConverter2<Set<BrewField>, String, List<Object?>>`. **(chosen)**
  - Pro: typed `Set<BrewField>` in Dart. A new field is a code change with no migration. The export
    is a readable JSON array (`["dose","water","bloom"]`).
  - Con: no SQL filter on a single field (we never need one).

## Options for built-in methods
- **Config in Dart only, rows hold just key + hidden flag.** The brew form reads two sources, and users
  cannot adapt a built-in.
- **Seeded rows that carry the full config, editable by the user, never deleted. (chosen)**
  One read path for built-in and custom methods. The user can turn off pours on V60 and reset it later.
  - Cost: a later change to a built-in default does not reach existing installs on its own.

## Decision
- `BrewField` enum: `dose, water, beverage, temperature, grinder, grindSetting, bloom, pours`.
  Each value carries its input kind and range (data). `bloom` and `pours` are timer phases, the others
  are values. `beverage` is the yield (UI "Yield"); `yield` cannot be a Dart identifier in async code.
- `dose` is in every method's set (the repository adds it). Stock math needs it (ADR-0009).
- "Has bloom" is `fields.contains(BrewField.bloom)`. There is no `hasBloom` column (one source of truth).
- `ratioBasis` (`water` | `beverage`) is stored per method. The repository normalizes it to a basis
  whose field is in the set, when there is one.
- `icon` stores a `MethodIcon` name as plain text. An unknown name renders a fallback icon, because
  icons are cosmetic and must never break a read or an import.
- Built-ins (`BuiltInMethod` enum: `v60, chemex, espresso, aeropress, frenchPress, moka, siphon,
  hoop, coldBrew`):
  - The id is `method:<key>`. Timestamps are fixed at `builtInTimestamp` (2026-01-01Z). `name` is null,
    and the label comes from the ARB `select` `brewMethodName`.
  - They are seeded in `beforeOpen` with insert-or-ignore.
  - Users can edit the icon, fields and ratio basis, hide or show the method, and reset it to its
    defaults. They cannot rename or delete it.
  - A future change to a built-in default ships as a migration step that updates only rows whose
    `icon`, `fields` and `ratioBasis` still equal the **previous release's** defaults for that key
    (`archived` and `updatedAt` are ignored), i.e. rows the user never customized or has reset. The step
    bumps `updatedAt` of the rows it changes. Every hide/show, edit and reset bumps `updatedAt` (M6 merge).
- No manual ordering (no `sortOrder`): lists show built-ins in enum order, then custom methods A–Z.
  M4 puts recently used methods first, derived from brews.
  **Superseded 2026-12-02 by ADR-0038:** methods (and grinders) have a user `sortOrder` (schema v9); this
  order is now only the starting order and the tie-break.
- References:

  | From | To | On delete |
  |---|---|---|
  | `recipes.methodId` | `brew_methods` | CASCADE (recipes belong to their method; the UI warns with the count) |
  | `recipes.grinderId` | `grinders` | RESTRICT (archive the grinder instead) |
  | `brews.methodId` (M4) | `brew_methods` | RESTRICT (hide the method instead) |
  | `brews.grinderId` (M4) | `grinders` | RESTRICT |
  | `brews.recipeId` (M4) | `recipes` | SET NULL (a brew keeps its own copy of the values) |

- Adding a value to a persisted enum (`BrewField`, `RatioBasis`, `CatalogKind`) changes what an older
  app can read. It needs a `schemaVersion` bump (an empty migration step is fine), so an older app
  rejects the newer export (ADR-0010). `MethodIcon` is exempt because it falls back.

## Consequences
- ARCHITECTURE drops `brew_methods.hasBloom` and `sortOrder`, and adds `ratioBasis`. `yieldGrams`
  becomes `beverageGrams` in `recipes` and in the planned `brews` columns.
- The converter's JSON type is `List<Object?>`. drift's default serializer does `json as T`, and
  `jsonDecode` yields `List<dynamic>`, so `List<String>` would fail on import. A test round-trips
  through `jsonEncode`/`jsonDecode`.
- M4 builds the brew form and timer from `method.fields` with no per-method code.
