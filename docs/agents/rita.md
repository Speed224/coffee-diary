# Rita — Reviewer memory

Agent definition: [.claude/agents/rita.md](../../.claude/agents/rita.md).
Append dated bullets. Keep it under ~60 lines; Carlo prunes it.

## Current notes
- 2026-11-29: Project bootstrapped. Read AGENTS.md and the docs you own before each task.

## Learnings
- 2026-11-29 (M0): Regenerating .gitignore from `flutter create` silently dropped root-level secret patterns (*.jks, *.keystore, key.properties). Always diff .gitignore against main for removed secret rules; also expect *.p12/*.p8/*.mobileprovision.
- 2026-11-29 (M0): Watch analysis_options for removed/legacy error codes (e.g. `missing_return` is silently ignored by the analyzer). Verify codes exist, don't trust "No issues found".
- 2026-11-29 (M0): CI must pin the Flutter version (matches .metadata) and use `pub get --enforce-lockfile`; check analyze/test still run after codegen (drift, gen-l10n) lands.
- 2026-11-29 (M0): Template uses `package:material_ui/material_ui.dart` (Flutter 3.50), not flutter/material. Flag any new `package:flutter/material.dart` import as inconsistent.
- 2026-11-29 (M0): Open decision to enforce from M1: are generated files (*.g.dart, l10n output) committed? CONVENTIONS must state it before the first codegen PR.
