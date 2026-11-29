# ADR-0007: drift setup — drift_flutter, ISO-8601 text dates, make-migrations

- Status: Accepted · 2026-11-29 (implemented in M1)
- Refines ADR-0002 (does not supersede it).

## Context
M1 introduces the database. Three choices are hard to change later:
1. how SQLite is shipped and opened;
2. how `DateTime` columns are stored (changing it later needs a data migration of every table);
3. how migrations are written and tested.

## Options and decision
1. **Opening the DB: `drift_flutter` only.** Use `driftDatabase(name: 'coffee_diary')`, a single
   line, with the file in the app documents dir. `drift_flutter` depends on `sqlite3` 3.x, which bundles
   SQLite through Dart build hooks. `sqlite3_flutter_libs` is EOL (a no-op since 0.6.0), and a direct
   `path_provider` is redundant.
   - Rejected: a hand-written `LazyDatabase` + `NativeDatabase.createInBackground` + `path_provider`.
     It is more code for the same result.
2. **`store_date_time_values_as_text: true`.** Values are ISO-8601 strings with millisecond
   precision.
   - Why: drift's default unix-seconds storage drops milliseconds (bad for brew timestamps). The text
     format is also identical to the export format and readable in a DB browser.
   - Cost: a few more bytes per row.
   - Rule: always store UTC (`toUtc()`), so lexicographic ordering is chronological.
3. **Migrations via `dart run drift_dev make-migrations`.**
   - Schema snapshots live in `drift_schemas/` (committed).
   - Migrations are written with `stepByStep` from the generated `app_database.steps.dart` (committed).
   - The generated migration tests in `test/drift/` (committed) satisfy TESTING.md's
     "every migration has a test".

## Consequences
- Build hooks need a native toolchain or prebuilt download at build time (not at runtime); CI on
  ubuntu must run in-memory DB tests without extra apt packages (verified by an M1 test).
- Every schema change: bump `schemaVersion`, run `make-migrations`, write the step, review the
  export `schemaVersion`.
