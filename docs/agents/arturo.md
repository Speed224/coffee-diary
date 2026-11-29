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
