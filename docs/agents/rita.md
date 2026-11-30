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
- 2026-11-30 (M2): Forms built on a lazy `ListView` skip validators of fields scrolled out of the cache extent, so `Form.validate()` passes and repository `RangeError`/`ArgumentError` reach the UI (Save stuck disabled). Probe forms at phone size (360x640, focus moved away); tests using `useTallView` (800x2400) hide it. Forms should use `SingleChildScrollView` + `Column`.
- 2026-11-30 (M2): A spec'd CI step can be "verified" locally and still be missing from `.github/workflows/ci.yml`. Always diff the workflow file against the spec's CI snippet; mutation-test the check (change a table, expect non-zero exit).
- 2026-11-30 (M2): `double.tryParse` of a long digit string returns `Infinity`; fields with only `min` (price) accept it and `jsonEncode` later fails on export. Number parsers must reject non-finite values; every numeric field needs an upper bound.
- 2026-11-30 (M2): Async `onCreate`/`onTap` callbacks in shared sheets often have `try/finally` and no `catch`: failures become uncaught zone errors with no feedback. Check every awaited callback in the kit for a user-visible error path.
- 2026-11-30 (M2): Check `flutter test` output for "tap() derived an Offset that would not hit" warnings; a missed tap that still passes means the test is asserting on the wrong widget.
- 2026-11-30 (M2 re-review): A SnackBar shown from inside a modal bottom sheet goes to the page's Scaffold *behind* the sheet; `find.text` still finds it, so tests pass while the user sees nothing. Probe with a hit test at the SnackBar's center, and ask for inline feedback in the sheet (e.g. the field's `errorText`).
- 2026-11-30 (M2 re-review): When mutation-testing a regression, check *why* it goes red. Flow tests can fail in setup (e.g. `showKeyboard` on a field that was never built) and then hang, instead of failing on the asserted behaviour. The kit unit test (`form_page_test`, validators visited) was the clean detector.
- 2026-11-30 (M3): `late final` fields that read `context` (e.g. a controller built with `Localizations.localeOf(context)`) and are first touched in `build` crash in `dispose()` when the build path that touches them never ran (e.g. unknown route param). Probe forms with an invalid id/query param: open, pop, save.
- 2026-11-30 (M3): Using `updatedAt` for two jobs (merge "newer wins" and "row untouched since seeding") breaks: reset/hide must bump it for merge, so they also mark the row "touched". Ask for content-based checks (row equals old defaults) instead.
- 2026-11-30 (M3): `getSingle()` on a missing id throws `StateError` (an Error), which slips past every `on Exception` handler in the kit. Check repository "not found" paths reachable from routes or menus.
- 2026-11-30 (M3): Drift's `migrateAndValidate(db, n)` runs the app's whole MigrationStrategy, `beforeOpen` included, at version n. Once seeding touches newer tables, only the latest target can be tested. Accept it, but have TESTING.md record the rule.
- 2026-11-30 (M3): Mutating a file under a path the CI drift step diffs proves nothing, because the edit itself makes the diff dirty. Read the make-migrations exit/log instead: a changed table with no version bump is a fatal "schema for version N already exists and differs".
- 2026-11-30 (M3 re-review): Fixes can move a shared constant or helper into a widget file (e.g. `grinderIcon` and `sortGrinders` in `grinder_field.dart`), so screens import a widget just to get a value. Also check that "not found" errors are the same type across repositories (`NotFoundException` here, `ArgumentError` there).
- 2026-11-30 (M4): A state machine whose output a repository later validates (timer → `checkBrewTiming`) must guarantee the invariant itself. Probe the edges (limit clamp, wall clock set back after a sleep, config changed while stopped then Resume) and ask for a property test: any action sequence → `check…(toX())` never throws.
- 2026-11-30 (M4): FormPage resets `_dirty` before `onSave` and restores it only `on Exception`: an `Error` (RangeError from a repo check) leaves no message *and* no discard guard, so Back silently drops the data. Restore dirty in `finally` unless save completed.
- 2026-11-30 (M4): Layouts that only appear with the keyboard open (compact bars) get no tests and are checked on a wide simulator (402 dp). Probe at 360x640 with `tester.view.viewInsets`, EN+IT longest label, every timer state, 3 handedness. A `Row(mainAxisSize.min)` child that is not `Flexible` gives `FittedBox` unbounded width, so labels never scale and overflow.
- 2026-11-30 (M4): A new layout variant tends to re-implement handed ordering locally (`Consumer` + `Directionality.ltr` + `left ? [...] : [...]`). Require the shared handed widget (`HandedActionPair`) to be extended instead.
- 2026-11-30 (M4): Async feedback that awaits haptics before a keep-awake/lock call can land after `dispose()`'s release. Order side effects so the lock call goes first, or block it once released.
