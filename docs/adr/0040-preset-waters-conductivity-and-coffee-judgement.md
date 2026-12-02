# ADR-0040: Preset waters seeded once, a conductivity column, and a derived coffee judgement

- Status: Accepted · 2026-12-02 (to be implemented in R5, schema **v11**, spec `docs/specs/r5-water-presets.md`)
  The **preset waters** (seeding, the `seedPresetWaters` flag, the merge reconciliation amendment) and the
  rejection of "a downloadable list" are **superseded by ADR-0043** (R8, schema v13: the app ships no preset data;
  the same 12 waters are the first online dataset). Conductivity and the coffee judgement stand.
- Supersedes the "**No built-in waters**" point of ADR-0039 (owner decision 2026-12-02). The rest of ADR-0039
  stands.
- Builds on ADR-0039 (waters), ADR-0038 (`sortOrder`), ADR-0008 (deterministic ids, `builtInTimestamp`),
  ADR-0024 (label words as data), ADR-0010/0020 (export, import).

## Context
The owner tested rc.8 and sent a table of 12 Italian bottled waters with their label values, the
conductivity, a "TDS meter estimate" (about half the conductivity) and a verdict for coffee. He asked for:
1. conductivity (µS/cm) as a value, read from labels too;
2. those 12 waters ready in the app for every user;
3. the verdict ("Giudizio") computed by the app, with a "?" that explains how and why.

ADR-0039 said "no built-in waters": analyses change and we cannot keep them true offline. The owner accepts
that trade-off because the waters are useful as a starting point and the user can edit them. Rules that
apply: offline (1), no parameter copies and behaviour as data (2), no dependency (3), everything exported (4).

## Conductivity
1. **Derive it from TDS** (or TDS from it). The ratio varies from about 0.55 to over 1 across the owner's
   table (Rocchetta 176/323, Fonte Essenziale 2430/2200). Rejected.
2. **One more nullable `REAL` column `conductivityUsCm`, a `WaterParam` with a unit. (chosen)** Same shape as
   the other values (ADR-0039 option 3). The value is stored as printed. Labels state 20 °C (Italy) or
   25 °C. A 25 °C value is about 10 % higher, which is irrelevant for an estimate, and a reference-temperature
   column would be a field nobody types. `WaterParam` gains `unit` (`mgPerL | none | microSiemensPerCm`), so
   formatting, the form suffix and the label parser's accepted units are data, not `isPh` branches.
- The **TDS meter estimate** is derived, never stored: conductivity × `tdsMeterFactor` (0.5). Pen meters
  measure conductivity and convert it with a fixed factor. Cheap meters typically use about 0.5 (NaCl scale);
  "442" meters use about 0.65–0.7. 0.5 matches the owner's table. It is not the dry residue (which also loses
  part of the bicarbonate as CO₂ at 180 °C), and the judgement does not use it.

## Preset waters
1. **Built-in rows like methods** (ADR-0011: fixed ids, never deleted, reset, content-checked upgrades). The
   owner wants them editable and deletable like any water, and brand names need no l10n. The machinery buys
   nothing. Rejected.
2. **A downloadable list.** Breaks offline-first for no gain; 12 rows fit in a Dart file. Rejected.
3. **Seed on every open (`beforeOpen`), like catalog values.** A deleted preset would come back at the next
   start. Rejected. A tombstone setting would fix it at the cost of a new persisted, exported key. Rejected.
4. **Ordinary rows seeded once. (chosen)** They are inserted in `onCreate` (new install) and in the v10 → v11
   step (existing install), and never again. The ids are deterministic (`water:<key>`) and the timestamps are
   `builtInTimestamp`. So two devices hold the same rows, merging their backups is a tie (no duplicates), and
   any user edit is newer and wins. A preset is skipped when any water already has the same name (compared
   trimmed, case-insensitively, apostrophes folded), so a user who typed "Panna" keeps only their own. The
   presets go after the user's waters, in the owner's order. Brand is null (the name *is* the brand) and the
   type is bottled.
- The seeder uses **raw SQL with a fixed v11 column list**, like `_seedSortOrders`: a migration step must not
  use the generated table of a later schema.
- **Old files (export step 10 = identity).** An alternative was to seed presets into migrated v10 files to
  mirror the DB step. A merge of an old file would then resurrect presets the user deleted, which breaks
  "never re-seed". So importing a v10 file adds no presets. A merge keeps the device's presets. A replace
  leaves the file's waters only, as if the user had deleted the presets. From v11 on, backups carry them like
  any row.
- **Amendment 2026-12-02 (Rita, round 5): merge reconciles untouched presets.** A fresh install already holds
  the 12 presets, so a merge of a v11 backup could bring back a preset the other phone had deleted, or keep a
  second "Panna" next to the user's own (the other phone skipped the preset). After the rows of a v11+ file are
  merged, the importer deletes each device preset row (`water:*`) that is **all of**: untouched (its content
  still equals the compiled preset: name, values, no brand, bottled, no notes, not archived; checked by
  content, not `updatedAt`, sort order aside); used by no brew; and either missing from the file or sharing a
  `waterNameKey` with a file water that has another id. Edited or used presets always stay. Files older than
  v11 leave the device presets alone (WP10). Code: `Importer._dropUntouchedPresets`. The import sheet
  recommends Replace when restoring onto a new phone.
- **Tests:** `AppDatabase(executor, {seedPresetWaters = true})` and `AppDatabase.inMemory({seedPresetWaters =
  true})`. The flag affects `onCreate` only. The shared test helper turns it off, so tests of other features
  keep an empty waters table. The app never passes it.

## Coffee judgement
1. **A stored verdict column.** It would go stale when the values change, and the rule could never improve.
   Rejected.
2. **TDS alone.** Simple, but it cannot see alkalinity. Rocchetta (TDS 176, inside the SCA range) is "No" in
   the owner's table because of its alkalinity (152 mg/L CaCO₃). Rejected.
3. **A weighted score (0–100).** It is opaque and needs invented weights, and the "?" could not explain it in
   one table. Rejected.
4. **Per-measure ranges, worst level wins. (chosen)** There are three measures, each rounded to whole mg/L as
   displayed: total hardness as CaCO₃, alkalinity as CaCO₃ and TDS. Each falls in a level range; the water
   gets the worst. The ranges are data on the `WaterMetric` enum (`core/equipment/water_judgement.dart`, pure
   Dart). The "?" sheet renders them from the enum, so no threshold lives in an ARB string. At least two
   measures are required. A missing value is unknown, not zero ("n.d." means not determined). So Fiuggi
   (no HCO₃) is judged on hardness and TDS, and Sant'Anna (no Mg) on alkalinity and TDS.

| Level | Hardness | Alkalinity | TDS |
|---|---|---|---|
| Only for blending | 0–16 | 0–9 | 0–29 |
| Light | 17–49 | 10–29 | 30–74 |
| Excellent | 50–85 | 30–75 | 75–250 |
| Good | 86–150 | 76–120 | — |
| Not recommended | ≥ 151 | ≥ 121 | ≥ 251 |

Anchors: the SCA (SCAA) Water Standard. TDS target 150 mg/L, acceptable 75–250. Calcium hardness target
68 mg/L CaCO₃, acceptable 17–85. Alkalinity at or near 40 mg/L CaCO₃. pH 7 (6.5–7.5). Sodium about 10 mg/L.
The SCA calcium range is applied to total hardness because magnesium extracts too (Hendon,
Colonna-Dashwood & Colonna-Dashwood, J. Agric. Food Chem. 2014; Colonna-Dashwood & Hendon, "Water for
Coffee", 2015). Bicarbonate buffers acidity: too much flattens the cup and makes it chalky, too little
leaves it sour (same sources). Navarini & Rivetti (Food Chemistry 122, 2010) cover hardness and alkalinity in
espresso and scale. The boundaries between levels are **this app's choice**, calibrated so the owner's 12
verdicts come out as in his table (spec §2.6.3). The sheet presents them as guidance and says so. pH, sodium,
the other minerals and conductivity are not used.

## Consequences
- Schema **v11**: `addColumn(waters.conductivityUsCm)` + seeding. `exportSteps[10]` is the identity. Fixture
  `v10.json`. Older apps refuse v11 files (ADR-0010). No new persisted enum (`WaterUnit`, `WaterVerdict`,
  `WaterMetric` are not stored).
- No dependency, no permission, no network. About 12 rows of constants.
- The empty "No waters yet" state now appears only after the user deletes every water. New waters go after
  the presets (ADR-0038 "end of the list").
- Preset values are a 2026 snapshot of labels. The form of a preset water and the "?" sheet say to check the
  bottle. Updating the constants later changes only new installs. Existing rows are user data and are never
  rewritten.
- Changing a threshold later is a one-line data change plus the fixture table. Nothing is migrated.
- The label parser's accepted units become per-unit data (`unitWords`). "µS/cm" is no longer a blanket skip
  unit; it is the conductivity unit, and it is still skipped for every other value.
