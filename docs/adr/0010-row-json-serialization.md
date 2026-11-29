# ADR-0010: Export rows with drift's generated JSON; export schemaVersion = DB schemaVersion

- Status: Accepted · 2026-11-30 (from M2; the export itself is M6)

## Context
Golden rule 4 says every persisted field is exportable in the same change. M1 settled settings
(`AppSettings.toJson/fromJson`). From M2 on, tables hold data, and M6 needs one way to turn rows into
`data.json` and back.

## Options
- **A. Hand-written `toJson`/`fromJson` per table.** Full control of names. But each new column must be
  added to the table, the mapper and the parser by hand, and the parser is easy to forget.
- **B. drift's generated `toJson`/`fromJson` with one shared serializer**
  `ValueSerializer.defaults(serializeDateTimeValuesAsString: true)`. **(chosen)**
  - Pro: a new column is exportable automatically. JSON keys are the Dart column getters (camelCase),
    as ARCHITECTURE already states. Dates are ISO-8601, enums use their names.
  - Con: renaming a column getter renames the export key, so it needs an import mapping in M6.

## Decision
- `lib/core/export/export_serializer.dart` exports `const exportSerializer`. All row JSON uses it.
  No table gets a hand-written mapper.
- `data.json.schemaVersion` always equals `AppDatabase.schemaVersion`. One number, bumped by every
  migration, so the importer's "migrate older versions forward" uses the same steps vocabulary.
  The cost: a version bump even for migrations that change no exported data.
- Renaming a column getter is a breaking export change. The same PR must add an import mapping and
  a test.

## Consequences
M2 adds a test showing that each new table's rows round-trip through `exportSerializer` with ISO UTC
dates. M6 builds the ZIP on top of it.
