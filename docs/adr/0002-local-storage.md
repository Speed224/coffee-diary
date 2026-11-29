# ADR-0002: Local storage with drift (SQLite), UUID ids, derived stock

- Status: Accepted · 2026-11-29

## Context
Relational data (coffee → lots → brews → ratings), offline, must be exported/imported and merged.

## Decision
- **drift** on SQLite: typed queries, reactive streams, tested migrations.
- **UUID v4** string primary keys so imports can merge without id clashes.
- **Settings in the same DB** (`settings` key/value table) → one storage, one export path,
  no extra dependency.
- **Remaining stock is derived** from lot weight minus brew doses, never stored, so it can't drift
  out of sync after edits/deletes/imports.

## Consequences
Code generation (`build_runner`) is part of the dev loop. Each schema change needs a migration
test and a `schemaVersion` review of the export format.
