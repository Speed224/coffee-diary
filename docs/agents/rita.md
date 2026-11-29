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
- 2026-11-29 (M1): Shared pickers returning `Future<T?>` make "dismissed" and "picked null" the same thing. Devs work around it in screens with sentinels (`''`). Require a fix in the shared API (e.g. a `({T value})?` record), not per-screen workarounds.
- 2026-11-29 (M1): Settings and import validation: "unknown value → default" also means values the app can't render (e.g. a locale with no ARB). Probe with a test: an unsupported value must not crash the screen.
- 2026-11-29 (M1): A Notifier that awaits a save before `state = next` loses updates when two changes overlap. Check every async `change()` for read-modify-write races.
- 2026-11-29 (M1): Test helpers that rebuild their own MaterialApp copy the app's delegates/themes. Share one const (e.g. delegates list) between app and tests. Mutation-test the app wiring (swap the delegates) to confirm the tests actually cover it.
- 2026-11-29 (M1): Reproduce CI in a clean `git clone` (no local generated files) inside the scratchpad, then run format → gen-l10n → build_runner → analyze → test. Use throwaway probe tests there, never in the repo.
- 2026-11-29 (M1 re-review): Error handlers in UI tend to use `on Object` (which also swallows programming `Error`s), and tests then throw `StateError` to match. Ask for `on Exception` plus a test that throws an `Exception`.
