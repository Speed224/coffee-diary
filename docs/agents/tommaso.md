# Tommaso — Tester memory

Agent definition: [.claude/agents/tommaso.md](../../.claude/agents/tommaso.md).
Fold dated notes into rules at each release. Keep it under ~60 lines; Carlo prunes it.

## Suite size (owner rule 2026-12-03)
- Tests may grow with features if each checks real behaviour and the suite stays fast. Slow tests are the problem, not the count. Earlier "~500 tests" target is retired; TESTING.md "Lean suite" still says it (owner of TESTING.md to update).
- Full suite 2026-12-04 (after R15): 1045 passed, 1 skipped, 62 s. Count `testDone` events, not `test(` calls, when matrices loop.
- Prune only dead setUp/helpers after removals: `dart fix --apply test`, then delete unused declarations until analyze is clean. Remove tests by unique name, never by a whole-file regex.

## Shared helpers (reuse, do not re-create)
- `test/helpers/pump_app.dart`: `pumpApp`, `testApp`, `pumpCoffeeDiary(tester, settings:, db:, overrides:, scheduler:)`, `useTallView` (800x2400), `usePhoneView` (360x640), `tapNavDestination`.
- `test_db.dart` (`createTestDb`), `fixtures.dart` (`Fixtures` inserts raw rows; `everything()` must include new columns).
- Flow helpers: `equipment_ui.dart`, `brew_ui.dart` (`BrewRig`), `rating_ui.dart`, `data_ui.dart`, `scan_ui.dart`, `coffee_photo_ui.dart`, `stats_ui.dart`, `stats_fixture.dart`, `fake_timers.dart`, `fake_keep_awake.dart`, `photo_files.dart` (`tinyPng()`).
- Test apps use `appLocalizationsDelegates` from l10n.dart; never re-list delegates. Riverpod 3 `Override` comes from `package:flutter_riverpod/misc.dart`.

## Finders and pumping
- Pair each UI-state test with a phone-size (360x640) case; tall view alone hid a real RangeError.
- `pumpAndSettle` never returns with a spinner, a running ticker or a KeepLast reload: use `pump(duration)`, `untilTrue` or `untilIdle`. Anything touching the zip or import isolate runs inside `runAsync`; seed rows with plain awaits outside it.
- Always run with `timeout` and `--plain-name`; a failing test can hang `flutter test` for minutes. Kill only your own PIDs (`pkill -f flutter_tester` kills other sessions).
- Scope finders inside sheets and dialogs: `find.descendant(of: find.byType(BottomSheet), ...)`, `AlertDialog`. Confirm buttons share text with menu items. Routes above the shell need `skipOffstage: false`.
- Tap label text via the owning widget (`find.widgetWithText(PickerField, label)`); grep output for "would not hit".
- `FilledButton.icon` is a private subclass: use `find.bySubtype<FilledButton>()`. Icon-only buttons: `find.byTooltip`.
- Sorting imports by hand: flutter_test before material_ui, alphabetical; run `dart fix --apply` only when allowed.
- Use `closeTo` for float layout (47.999999 vs 48) and `tester.pump()` after `enterText` before back gestures (PopScope).

## Behaviour checks
- Migrations: loop only the latest schema (`beforeOpen` seeds tables that do not exist at old targets); chain coverage from v1->3 and v2->3. Fill generated `vN.SettingsData` lists and compare with `unorderedEquals`.
- Drift rows with Set fields compare by identity: assert `fields` separately. Drift keeps full time precision; importer merges compare whole seconds on purpose.
- BrewTimer: >= 500 ms between accepted taps; end runs with `stop()` when pours hide Stop; use `FakeBrewClock` and `FakeKeepAwake`. Property test over seeds lives in `brew_timer_invariants_test.dart`.
- Sync/Drive: `FakeDriveServer.failPuts` gives a partial upload (500 on PUT); `failNext` hits any next request. A failed write must leave lastSuccessAt and pending untouched.
- Query plans: capture real SELECTs with a drift `QueryInterceptor`, not a hand-copied SQL string.
- Read code before adding tests: many table-driven rules already exist; target the real gaps (cross-layer flows, failure paths).

## Device and environment
- Worktrees cannot download the sqlite3 native asset: copy `.dart_tool/hooks_runner/shared` from the main checkout.
- If another agent's WIP breaks lib/ compilation, test a snapshot: `git archive HEAD`, copy ignored generated files, `flutter gen-l10n`.
- Device runs with seed data: a scratch `lib/main_seed.dart` (never committed) with `flutter run -t`.
- Photo fixtures come from `tool/make_photo_fixtures.swift`; `test/helpers/jpeg_exif.dart` reads EXIF without packages.
- Android: `adb` lives in `~/Library/Android/sdk/platform-tools`; `cmd uimode night` flips dark mode.

## Waits and hangs
- `untilIdle` (`data_ui.dart`) ends after 5 quiet turns (no spinner, no scheduled frame) and never calls `pumpAndSettle`; its grace counts turns as well as real time, so a loaded machine waits longer (2026-12-31, it was the cause of the photo and scan flakes). To check a wait, run the test with more busy loops (`yes >/dev/null`) than cores.
- A "hang" is usually a plain failure followed by the runner-shutdown bug ("Cannot close sink while adding stream"): rerun with `timeout 120 flutter test --timeout 60s` and read the first `EXCEPTION CAUGHT`.
- A SnackBar still slides in after `pump(400ms)`: settle before tapping its action. After Back up now ends `exists`, `untilIdle` dismisses it: assert state and calls.
- `Form.validate()` needs a `pump()` before error text is findable; `999:00` is a valid duration.
- While another agent edits `lib/`, a combined run can show transient compile errors: rerun that file alone. Format only your own paths.

## Finders and assertions
- Hit-test (no path may contain the covered box) to prove that a sheet covers the shell: `tester.tap` only warns.
- Child-less boxes can have height 0 and still "exist": assert `tester.getSize`. `find.textContaining('%')` also hits the TDS suffix: use `' %'`. Read-only: look at the `EditableText`.
- A "form leaves" test asserts what is left on screen, not only that the title is gone.
- IconButton by tooltip: `find.ancestor(of: byTooltip, matching: IconButton)`. A Note row is found by its icon; origin blocks by their fields.
- `Matrix4.getMaxScaleOnAxis()` includes z. `debugDefaultTargetPlatformOverride` needs try/finally; one `pumpApp` per test.
- Italian ARB text uses ’, specs may use '. KeepLast cards hand out old buckets while the range is new: assert after settling.

## Data and fixtures
- Migrations: `migration_interrupted_test` proves a failed upgrade rolls back whole; a new step needs no copy of it.
- `Fixtures.brew(parts: [(lotId:, grams:)])` writes blends (a lone `lotId` = one part); `Fixtures.link` routes per-origin kinds to the first origin; `fx.origin(...)` plus raw `coffeeOriginItems` for multi-origin data.
- Export fixtures `vN.json` are built from the previous one by script, with the new required columns. v21 has old-shaped links: drop `coffeeCatalogItems` when bumping it. Refused files: one parametrised test over `refused(json)`. Export text is one row per line: assert fragments.
- Missing photo in an import = refused at read (brokenReference); a non-image photo fails at apply and rolls back.
- Never `getSingle()` on a table that `data/` fills: select by `syncLocalId`. One invalid record skips the whole dataset.
- An unknown stored enum value must survive an edit. The web vectors test compares with `../Portfolio` only when it exists.

## Time, engines, Drive
- Zone-sensitive tests compute the expectation with `toLocal()`; `DateTime(...).toUtc()` proves nothing under TZ=UTC (CI reruns two files in other zones). DateTime equality includes isUtc.
- `dayTickProvider`: a counting `nowProvider` override and `tester.pump(minutes)`, or invalidate it after changing a `clock` variable.
- Query plans: `stats_repository_test` has the EXPLAIN helper; assert the index per statement and no `SCAN brews`.
- Engine tests build `DialInTrial`/`DialInContext` by hand, except `trialOf`. Voice tests: `FakeTimers.startTimer` as `GuideVoice(schedule:)`, a per-second `run`, timelines as short strings. A `Start` snapshot is the only undo during an automatic run. Reset is offered only when paused.
- `FakeDriveServer` models revisions, pins, copy and delete: assert "nothing overwritten" with `contentWrites` / `uploadRequests`. Stalled download = raw loopback server inside `runZonedGuarded`. Backup rules are checked in `test/android/backup_rules_test.dart`.
- Mutation-check a new test by breaking the line it guards, restoring in `finally`; defence-in-depth guards may survive by design.
- Store screenshots disable animations, so a looping `MarqueeText` cannot hang them.
