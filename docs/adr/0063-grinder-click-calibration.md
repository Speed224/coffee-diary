# ADR-0063: Grinder click calibration for ready-made grinders (schema and export v24)

- Status: Accepted · 2026-12-25 (to be implemented in R24, schema **v24**; spec `docs/specs/r24-ready-grinders.md`)
- **Supersedes one point of ADR-0061** ("Grinder step without new columns"): real grinders now need more than the
  scale. The rest of ADR-0061 stands, including the old rule as the fallback.
- Builds on ADR-0010 (export), ADR-0035 (grinder scales), ADR-0043 (sync targets), ADR-0058 (`grinders` schema 2).

## Context
The first `grinders` dataset lists nine hand grinders. Two clicks are 16 µm on a 1Zpresso J-Ultra and 62 µm on a
Timemore C5 Pro, so "two clicks when the scale has 30+ positions" (DI11) suggests changes nobody can taste on fine
grinders. Some grinders also print numbers on the dial, so "88 clicks" has to be translated by the user.
Owner, 2026-12-25: users do not know microns, so the app works in clicks; microns may be used internally.

## Options
- **A const table in the app keyed by grinder name or sync id.** No migration, but names are editable, ids are lost
  when a row is released or copied, and every new grinder needs an app release. Rejected.
- **A `tasteStep` column (clicks) in the dataset.** Simple, but bakes our tuning into the data: used synced rows are
  released and never updated, so the target could never be tuned again. Rejected.
- **A free notation pattern (`"{turn}.{number}.{click}"`).** A small language to validate for two known shapes. Rejected.
- **Chosen: three nullable facts on the grinder**, `clickMicrons`, `clicksPerNumber`, `clicksPerTurn`; everything shown
  is derived from them.

## Decision
1. **Calibration columns** (all null for a grinder the user adds): `clickMicrons` REAL, burr travel of one click;
   `clicksPerNumber` INT, clicks between two printed numbers; `clicksPerTurn` INT, set only when the dial is read with
   turns. Rule: `checkGrinderCalibration`, called by the shared row check (import and sync).
2. **Calibration is written only by sync and import.** No form field; no text ever shows or asks for microns.
3. **An edit in the form keeps them, unless the click step changes or the click range is removed; then all three are
   cleared.** They describe one click, not the range. Clearing on a min/max change was considered and rejected:
   narrowing a 0–450 slider is the likeliest edit, it would silently bring back the 2-click step, and a released
   synced grinder never gets the data again.
4. **Taste step** = the whole number of clicks nearest to `tasteTravelMicrons` (45 µm), at least 1; without
   `clickMicrons` the DI11 rule is unchanged. 45 µm is a tuning start, not a measured threshold.
5. **Dial text** is one pure function, shown in parentheses after the clicks, never through a number format (always
   dots, in every language) and never parsed. Clicks stay the only stored and typed value. No CSV column.
6. **Dataset `grinders` becomes record schema 3 before its first publication**, because a used row never gets a
   later update. An rc.32 app skips it with "needs a newer app".

7. **Reversed dial** (owner, 2026-12-25; spec §9): a fourth column, `dialReversed` BOOL, default false, for grinders
   whose higher numbers are finer. Unlike the three above it is a user setting: a switch in the grinder form, part of
   the draft, never cleared by an edit; also an optional field of the dataset (no ready-made grinder sets it).

## Consequences
- One migration of four `addColumn`; export step 23 sets `dialReversed: false` on every grinder. A v24 file is refused by older apps.
- A missing key in an old baseline equals null (`SyncContentEquality`), so nothing synced is released by the bump.
- A user who already has a grinder with the same name does not get the ready-made one (ADR-0043 skip rule), so no
  calibration and no dial text.
- A user who turns a ready-made row into another grinder with the same click step keeps wrong data. Removing the
  click range, saving and setting it again clears it. Accepted: adding a grinder is the normal way.
- Published micron figures are not measured in one way across brands; they are good enough to choose between 1 and
  6 clicks, not to convert settings between grinders. The app offers no such conversion.
- Notation is set only when documented; a wrong dial text is worse than none.
