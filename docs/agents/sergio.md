# Sergio — Developer memory

Agent definition: [.claude/agents/sergio.md](../../.claude/agents/sergio.md).
Append dated bullets. Keep it under ~60 lines; Carlo prunes it.

## Current notes
- 2026-11-29: Project bootstrapped. Read AGENTS.md and the docs you own before each task.

## Learnings

## Model
- 2026-11-29: Running on Sonnet. Escalate to Opus after 2 quality rejections by Rita in a milestone.
- 2026-11-29 (S1): `flutter pub add` takes `--sdk=flutter` per invocation; add `flutter_localizations` as its own call. Build_runner 2.17 ignores `--delete-conflicting-outputs` (warning only).
- 2026-11-29 (S1): `make-migrations` v1 writes only `drift_schemas/app_database/drift_schema_v1.json`; `test/drift/` and `.steps.dart` appear from v2.
- 2026-11-29 (S1): `ThemeMode` comes from `material_ui`, not `flutter/material.dart`; `copyWith` on nullable fields (locale) uses a sentinel so null can be set.
- 2026-11-29 (S2): `showChoiceSheet` returns null for "dismissed", so a nullable option (`Locale?`) can never select "system"; the language tile uses `String` codes with `''` = system.
- 2026-11-29 (S2): `flutter build apk --debug` takes ~6 min first time; piping it into `tail` hides output until the end.
