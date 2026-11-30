# Arturo — Architect memory

Agent definition: [.claude/agents/arturo.md](../../.claude/agents/arturo.md).
Append dated bullets. Keep it under ~60 lines; Carlo prunes it.

## Current notes
- 2026-11-29: Project bootstrapped. Read AGENTS.md and the docs you own before each task.

## Learnings
- 2026-11-29: M1 spec written (`docs/specs/m1-app-shell.md`), ADR-0007 (drift_flutter, ISO text dates, make-migrations).
- 2026-11-29: Flutter 3.50 + material_ui: gen-l10n still emits deprecated `flutter_localizations` delegates; use `[AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates]`, never `AppLocalizations.localizationsDelegates`. Never import flutter_localizations in our code (ambiguous import).
- 2026-11-29: `sqlite3_flutter_libs` is EOL; sqlite3 3.x bundles SQLite via build hooks. `drift` + `drift_flutter` is the full runtime setup.
- 2026-11-29: Settings = key/value rows, one per `AppSettings.toJson()` key; `fromJson` never throws (defaults). New setting = new key, no migration. Numeric settings use preset lists (data) so one `SettingTile<T>` + `showChoiceSheet<T>` covers every row.
- 2026-11-29: Handedness is physical (no RTL mirroring); single source = `Handedness.alignment`, from which FAB location and `HandedActionArea` derive.
- 2026-11-30: M2 spec (`docs/specs/m2-stock.md`) + ADR-0008 (one `catalog_items` table, seeded built-ins with ids `<kind>:<key>`, one link table for all coffee attributes; replaces flavor_tags), ADR-0009 (brews skeleton now; transition-based `DepletionService.track`), ADR-0010 (drift `toJson` + `exportSerializer`; export schemaVersion = DB schemaVersion).
- 2026-11-30: gen-l10n accepts big ICU `select` messages (uppercase/digit/underscore keys, apostrophes literal) and `other{}` → `''`; use one select per catalog kind instead of one ARB key per value.
- 2026-11-30: `drift_dev make-migrations` exits non-zero if an existing `drift_schema_vN.json` differs from the code, and writes new files if the snapshot is missing → CI = run it + `git diff --exit-code` + empty `git status --porcelain` on drift paths. It never overwrites `migration_test.dart`.
- 2026-11-30: Cross-feature domain (lots, remaining, depletion) goes in `lib/core/stock/` because M4 brew needs it; feature-only CRUD (coffees) stays in `features/stock/data/`. Full-screen forms/detail = top-level routes outside the shell, so the shell FAB and tab bar never leak.
- 2026-11-30: Date-only values = `DateTime.utc(y,m,d)` and never `toLocal()`; decimal input = `,`/`.` single separator via `parseDecimal` (NumberFormat.parse in IT treats `.` as grouping).
