# Tommaso — Tester memory

Agent definition: [.claude/agents/tommaso.md](../../.claude/agents/tommaso.md).
Append dated bullets. Keep it under ~60 lines; Carlo prunes it.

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

## Learnings
- 2026-11-30: A SnackBar still slides in after `pump(400ms)`: `pumpAndSettle` before tapping its action.
- 2026-11-30: `Form.validate()` needs a `pump()` before error text is findable; `999:00` is a valid duration.
- 2026-11-30: A `BrewTimer` `Start` snapshot is the only undo during an automatic run; test what Undo reverts in each mode.
- 2026-11-30 (M8): KeepLast cards hand out old buckets while the range is new (RangeError); assert after `pumpAndSettle`.
- 2026-12-01: 1167 -> 511 tests in the lean pass; the Drive-target picker test lives in `test/features/settings/data_flow_test.dart`.
- 2026-12-03 (R12): A new guided Pour defaults to 0:00-0:20, so "end before start" needs End `000`. A Note row has no text until typed: find it by its icon.
- 2026-12-03: Missing photo in an import is refused at read (brokenReference); a non-image photo fails at apply and rolls back. Export writes a null path for a missing file.
- 2026-12-04 (R15): Unknown stored label colour survives an edit (`_labelColorPicked`); end-to-end encode -> decode -> apply covered in `coffee_link_import_test`. The web vectors test compares with `../Portfolio` only when it exists (skipped in CI).
- 2026-12-04 (R16): `FakeDriveServer` now models revisions (`setContent` adds one), `revisionsNeedPin`, copy, delete; assert "nothing overwritten" with `server.contentWrites` / `uploadRequests`. `FakeDriveBackup` (service/widget tests) records `calls` in order.
- 2026-12-04 (R16 fixes): A widget test whose expected text is missing can hang the runner at shutdown ("Cannot close sink while adding stream"); run with `timeout` and read the first failure. Android backup rules are checked by regex in `test/android/backup_rules_test.dart` using `FileBackupStateStore.fileName`.
- 2026-12-04: Stalled-download test = raw loopback `HttpServer` (contentLength 100, 5 bytes, hang) + `DriveBackup(timeout: 300ms)` inside `runZonedGuarded` to prove no uncaught async error.
- 2026-12-04: After Back up now ends `exists`, `untilIdle` dismisses the SnackBar; assert state/calls and the absence of "Backup saved", not the paused snack.
- 2026-12-05 (R18 fixes): A `DateTime(...).toUtc()` fixture proves nothing about `toLocal()` under TZ=UTC; CI reruns `stock_math_test.dart` with `TZ=Europe/Rome`. Check a new test by mutating the line it guards (BSD sed fails on paths: use python replace).
- 2026-12-05: `pumpApp(tester, LotFormScreen(lotId: id), db: db)` with `Fixtures` (`lot` + `brew`, brewed at `fixtureTime`) is the light harness for lot form wiring.
- 2026-12-05: Store screenshots set `accessibilityFeaturesTestValue(disableAnimations: true)` so a looping MarqueeText cannot hang `pumpAndSettle`. Lang x scale x direction matrices: two cases are enough.
- 2026-12-05 (R19 T1): `test/fixtures/export/v20.json` was built from v19.json with a throwaway script (bump version, add openedDate, a 2nd coffee/lot/grinder/brew); a hand-made v(N+1) file must carry the new required columns (`favorite`), only the migrated version gets them filled by `exportSteps`.
- 2026-12-05: Sync datasets are all-or-nothing: one invalid record skips the dataset (tests assert the problem `detail` `target#id` and that the row is unchanged). Grinder records need click min/max/step all or none.
- 2026-12-05: Maintenance math returns local DateTimes; compare with `.toUtc()` or local constructors (DateTime equality includes isUtc). Mutation runs: a small script that replaces one line, runs `flutter test <area>`, and restores in `finally`.
- 2026-12-05: `dart format test` touches other agents' files in a shared checkout: format only your own paths. `Fixtures.brew(tds:)`, `grinder(burrType:, burrSizeMm:)`, `coffee(favorite:)` and `everything()` (favourite, TDS, burrs, 2 maintenance items) are the R19 helpers.
- 2026-12-05 (R19 T3): A "hang" in a combined run was a plain assertion failure followed by the runner-shutdown bug ("Cannot close sink while adding stream"); read the first `EXCEPTION CAUGHT` (here: the taller Stats filter sheet at text scale 1.3 covers `tapAt(10, 10)`, so `closeFilters` now uses `binding.handlePopRoute()`). A parallel run while another agent edits `lib/` can also fail on transient compile errors.
- 2026-12-05: Mutation check of `burrSizeMm: blade ? null : size` survives by design: the chip tap already clears `_burrSize`; the Save-time guard is defence in depth.
- 2026-12-05 (R19 review findings): `dayTickProvider` is tested with a counting `nowProvider` override and `tester.pump(minutes)` (testWidgets timers are fake); the stale-status test mutates a `clock` variable, then `ProviderScope.containerOf(...).invalidate(dayTickProvider)`.
- A "form leaves" test must assert what is left on screen (the list under it): the empty-Scaffold fallback hides the form title too, so `findsNothing` on the title alone survives removing `leaveMissing`.
- Zone-sensitive tests compute the expectation with `at.toLocal().year` so one test is meaningful in Rome and Los Angeles; CI has a step running `year_review_test` under both zones.
- Query plans: the perf test in `stats_repository_test` is the EXPLAIN helper (spy on the DB); `_doses` legitimately uses `brews_grinder` (assert the index per statement and no `SCAN brews`). Mutating one WHERE term is not enough when another term still hits the index.
- `debugDefaultTargetPlatformOverride` needs try/finally; two `pumpApp` in one test warn about two DBs: one test per platform.
- 2026-12-08 (R20 T1-T3): `Fixtures.brew(parts: [(lotId:, grams:)])` writes blend rows (a lone `lotId` = one part, grams = dose). `v21.json` was derived from v20.json by script (3 bags, 4 brews, 1 rating); a v22 file for refused-blend cases is built in the test from v21.json (drop `lotId`, set `brewLots`), one parametrised test over `refused(json)`. Export text puts one row per line: assert `{"brewId":...,"position":0}` fragments, not a whole array.
- 2026-12-08: Merge-of-parts test exports the device DB, edits `brews[].updatedAt` and `brewLots` in the JSON, then merges (newer wins, tie/older keep). Stats blend scenario: 10+5 blend rated 8 plus a single 15 g brew rated 6 gives Etiopia avg 6.8, totals 7.0 (shares add to 1).
- 2026-12-08 (R20 T4): a child-less `DecoratedBox` in a loose Row has height 0 and every "exists" test still
  passes; assert `tester.getSize` (SplitBar regression, 0.0 vs 8.0). `find.textContaining('%')` also hits the TDS
  suffix, use `' %'`. Check read-only via the `EditableText` under the field.
- 2026-12-08 (R20 part 2): The origin block has no visible "Origin N" text (only a Semantics label; the origin picker is the header): find the blocks by their fields, not by title.
- 2026-12-08: A failing widget test through `pumpCoffeeDiary` can hang the runner at teardown ("Cannot close sink"); rerun with `timeout 120 flutter test --timeout 60s` to see the real failure.
- 2026-12-08: `test/fixtures/export/v21.json` now carries origin/process/roast-level links; tests that bump it to schema 22 must drop `coffeeCatalogItems` (old-shaped links).
- 2026-12-08: `Fixtures.link` routes per-origin kinds to the coffee's first origin; use `fx.origin(coffeeId, position:, percent:)` plus raw `coffeeOriginItems` inserts for multi-origin stats data.
- 2026-12-08 (R20 fix round): coffee_origins_form_test did not hang (Sergio's timeout was the stale 'Percentage' finder; label is now 'Share'). A v21 coffee with only altitudeMaxM now gets an origin on export migration and is then refused (invalidData, coffeeOrigins) because altitude is both-or-none; refused-blend checks are one parametrised test in import_reader_test.
- 2026-12-09 (test-first trial, remaining decimals): wrote tests from the owner decision before Sergio's code; the status chip label is 'Low' (not 'Low stock'). Tests use only existing APIs (stockStatusOf, LotStock, DepletionService, LotsRepository.removeGrams), so zero API drift; the shared checkout compiles only once the dev's edits settle, wait before running.
- 2026-12-10 (test-first, sheets over shell): `test/app/sheet_over_shell_test.dart` opens Stock filters through `pumpCoffeeDiary` and hit-tests the centre of every FAB and TextField: no hit path may contain that render box (the sheet must cover the shell). Failed on old code ("FloatingActionButton is drawn over the sheet"). Hit-testing beats `tester.tap` here, which only warns when the target is covered.
- 2026-12-10 (test-first, filters in the app bar): FilterButton test now asserts `Icons.tune` + neutral/tinted/badge on the app bar IconButton; one test in origins_map_screen_test checks Icons.tune inside AppBar and no FAB on Stats and map. Sergio's lib edits were already in the shared worktree, so nothing was seen failing on old code. No test referenced Icons.sort/filter_list.
- 2026-12-10 (R21 test-first): `Matrix4.getMaxScaleOnAxis()` includes the z axis (1 after `scaleByDouble(s, s, 1, 1)`), so a zoom below 1 reads as 1: the "- reaches min zoom" test caught it in the map controller. Zoom buttons are IconButtons whose Tooltip is inside: find the button with `find.ancestor(of: byTooltip, matching: IconButton)`. A probe copy of the repo in the scratchpad (rsync without .git/build) lets you add prints to lib without touching the shared tree.
- 2026-12-19 (R22 test-first): wrote `dial_in_test.dart` (105 tests: T1-T9, table-driven, 16 prototype cases), `migration_v22_v23_test.dart`, `suggestions_export_test.dart`, `quick_taste_test.dart` from the spec before Sergio's code; all passed on first run against it. Engine tests build `DialInTrial`/`DialInContext` by hand (no DB) except `trialOf`, which reads a real brew through `BrewsRepository.watch`.
- 2026-12-19: Italian arb uses the typographic apostrophe (`Com\u2019era`), the spec writes a straight one. `ImportException`/`ImportProblem` live in `import_exception.dart`. While another agent edits `lib/`, a combined run can print transient compile errors for one file and still run the rest: rerun that file alone.
- 2026-12-19 (R22 widgets): `suggestions_screen_test.dart` (5) and `method_style_test.dart` (2) use `pumpCoffeeDiary` + `goTo(AppRoutes.suggestions(...))`; the quick-taste sheet is scoped with `find.descendant(of: find.byType(BottomSheet))` because the card's "How was it?" button has the same text; all 7 passed first run. Static `test(`/`testWidgets(` count is 1242; loops over tables multiply it (dial_in_test runs 105 from ~25 declarations).
- 2026-12-20 (R23 test-first): voice waits tests use `FakeTimers.startTimer` as `GuideVoice(schedule:)` and a per-second `run` (clock + `timer.tick()` + `timers.advance` + `pumpEventQueue`); timelines are tables compared as short strings built in the test (own formatter, not `GuideCue.toString`). Reset is only offered when paused: pause first. Spec rule "a cue < 1 s late keeps its wait" gives table rows at 0.5 s and exactly 1 s late.
- 2026-12-25: never use getSingle() on a table that data/ fills; select by syncLocalId.
