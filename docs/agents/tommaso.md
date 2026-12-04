# Tommaso — Tester memory

Agent definition: [.claude/agents/tommaso.md](../../.claude/agents/tommaso.md).
Append dated bullets. Keep it under ~60 lines; Carlo prunes it.

## Current notes
- 2026-11-29: Project bootstrapped. Read AGENTS.md and the docs you own before each task.

## Learnings
- 2026-11-29: `test/helpers/pump_app.dart` (`pumpApp`, `testApp`, `testOverrides`) and `test_db.dart` (`createTestDb`) are the shared helpers; reuse them for shell tests.
- 2026-11-29: Riverpod 3 `Override` type must be imported from `package:flutter_riverpod/misc.dart`.
- 2026-11-29: FAB/aligned x positions compare with `closeTo` (float error, e.g. 15.999999).
- 2026-11-29: Use the delegates `[AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates]` in test apps; `cancelButtonLabel` is 'Annulla' under `it`.
- 2026-11-29: macOS BSD sed has no `\n` in replacements; use python or Edit for multi-line edits.
- 2026-11-29: `pumpCoffeeDiary(tester, settings:, db:)` in `test/helpers/pump_app.dart` pumps the real `CoffeeDiaryApp`; persistence checks reload via `SettingsRepository(db).load()` on the returned DB.
- 2026-11-29: Pick a choice-sheet option with `find.widgetWithText(RadioListTile<T>, label)` to avoid clashing with tile subtitles ("System" appears in several tiles).
- 2026-11-29: Only one `createTestDb()` per test (loops pumping several apps trigger drift's multiple-database warning); use one test per variant.
- 2026-11-29: Language tile is `SettingTile<Locale?>`; pick with `_choose<Locale?>` (RadioListTile generic must match exactly).
- 2026-11-29: Test apps must use `appLocalizationsDelegates` from l10n.dart; never re-list delegates.
- 2026-11-29: Failing-save test: override `settingsRepositoryProvider` with a `SettingsRepository` subclass whose `save` throws.
- 2026-11-29: `dart fix --apply` sorts imports (directives_ordering) after scripted edits; run it before analyze.
- 2026-11-29: Apostrophes in ARB strings ("Couldn't") need double-quoted Dart literals in finders.
- 2026-11-30: `test/helpers/fixtures.dart` (`Fixtures(db).coffee/lot/brew/readLot`) inserts raw rows so repo tests don't depend on the repo under test; reuse it for M4 brews.
- 2026-11-30: Migration data test: fill the generated `v1.SettingsData`/`v2.SettingsData` lists and compare with `unorderedEquals`; built-ins are seeded by `beforeOpen`, so check them with a second `migrateAndValidate` test.
- 2026-11-30: Drift `DataClass` rows (`Lot`, `Brew`, ...) have const ctors and `toJson(serializer: exportSerializer)`; wrap in `jsonEncode/jsonDecode` to prove the wire format round-trips.
- 2026-11-30: Time zone offsets (UTC+14/-12) cannot be faked in Dart tests; `calendarDateUtc` is tested via wall-clock edge hours instead.
- 2026-11-30: Stock tests in `app_shell_test.dart` break when stock empty-state strings change; update them with the S2 screen work.
- 2026-11-30: `tester.pageBack()` fails under the Italian locale (finds no back button); tap `find.byType(BackButton)` instead (`_back` in `stock_flow_test.dart`).
- 2026-11-30: A `Form.onChanged`-driven `PopScope(canPop)` needs a `tester.pump()` after `enterText` before the back gesture, or no discard dialog shows.
- 2026-11-30: Routes pushed above the shell leave `NavigationBar` offstage; use `skipOffstage: false` to find it. Search inside a sheet with `find.descendant(of: find.byType(BottomSheet), ...)`.
- 2026-11-30: `useTallView` and `tapNavDestination` live in `test/helpers/pump_app.dart`; `Fixtures.linkBuiltIn` links a coffee to a built-in catalog value. IT nav label for Stock is "Scorte".
- 2026-11-30: Never run `dart fix --apply` here (auto-mode blocked it); fix import order by hand (flutter_test before material_ui).
- 2026-11-30: Always include at least one phone-size (`usePhoneView`, 360x640) test per form/flow; the 800x2400 `useTallView` hid a real RangeError (B2). Use tall view only for convenience, never as the only coverage.
- 2026-11-30: Tapping a label `find.text('Origin')` on a PickerField/field can miss (label sits under the decoration, "would not hit test" warning); tap `find.widgetWithText(PickerField, label)` (`_tapPicker`). Grep test output for "would not hit" after UI changes.
- 2026-11-30: On a 640px screen long choice-sheet lists put options off-screen; narrow them via the sheet search field before tapping. Off-screen form fields: `tester.dragUntilVisible(field, find.byType(Scrollable).first, Offset(0,-200))`.
- 2026-11-30: macOS `sed -i` needs `-i ''`; a failed `sed` plus a pipe to `flutter test` can hang the shell, run them separately with `timeout`.
- 2026-11-30: `FormPage` tests host the page behind a push button (`_host`) so back/discard works; `pumpApp` already provides the ProviderScope it needs.

## 2026-11-30
- In lazy-list forms, scroll back to the top and assert the target field is rebuilt before interacting, so regressions fail fast instead of hanging.
- Sheet error feedback belongs inside the sheet: assert with find.descendant(BottomSheet) plus hitTestable, and that no SnackBar exists.

## 2026-11-30 (M3 T1 data layer)
- Migration test loops must only target the latest schema: the app's `beforeOpen` seeds tables that do not exist at intermediate targets (v1->v2 alone would fail); chain coverage comes from v1->3 and v2->3.
- In `testWithDataIntegrity`, `newDb` is the generated `DatabaseAtVn` (raw strings/ints, no converters); decode with `BrewFieldSetConverter().fromSql` and compare enums by `.name`. Importing `drift/drift.dart` clashes with matcher's `isNull`: use `hide isNull, isNotNull`.
- Drift data classes compare `Set` fields by identity: assert `row.fields` separately, never `expect(row, equalsOtherRow)` when a Set is inside (the export `Recipe`/`Grinder` ones are fine).
- `Fixtures` now has `grinder`, `method`, `recipe`, `link`, `readCoffee`, `linksOf`; use them instead of repositories when setting up preconditions.
- Duplicate-vs-built-in-label checks are form (UI) logic, not repository: the repo only checks other customs of the same kind.

## 2026-11-30 (M3 T1 kit/widget tests)
- `pumpApp` ends in `pumpAndSettle`, which never returns with a spinner on screen: for loading states use `tester.pumpWidget(testApp(...))` plus `pump()`.
- `pump_app.dart` imports the real app/router, so any widget test fails to compile while lib/ is mid-edit by another agent; pure unit tests (labels, format) still run alone.
- A sheet's search `TextField` clashes with form fields: scope with `find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField))`.
- Pick-sheet tests: assert no `Radio`/`RadioListTile<T>` and that a null option is `(value: null)`, not a dismissal (tap the barrier at `Offset(10,10)`).
- Don't compare EN/IT labels where Italian equals English (Dose); use clearly different ones (Yield/Resa).

## 2026-11-30 (M3 T1 flow/phone tests)
- Shared flow helpers live in `test/helpers/equipment_ui.dart` (`goTo` pushes any route on the real router, `rowAction(title, action)` opens a row menu, `tapPicker`, `typeInto` = enterText+pump, `tapSave`, `goBack`); `goTo` leaves the shell on the Diary tab, so `goBack` then `tapNavDestination` works.
- `flutter test` can hang for minutes after the first failing test in a file; run with `-r expanded` into a scratchpad log, kill with `pkill -f flutter_tester`, and fix the failure rather than waiting. Filter one test with `--plain-name`.
- Coffee detail renders catalog values as one rich line ("Process: Washed"), so assert `find.text('Process: Washed', findRichText: true)`; the stock list hides coffees without a lot (default In stock filter), so add `fx.lot` before looking for one.
- Confirm buttons share text with the menu item ("Reset to defaults", "Delete"): scope them with `find.descendant(of: find.byType(AlertDialog), ...)`.
- Hidden-field drop on recipe save: switch method away and back to prove values survive in the form, then save on the other method and assert the DB column is null.

## 2026-11-30 (M3 review fixes)
- `BrewValues.waterTempC` is an `int`, so a 92.5 temperature cannot be built; decimal checks only apply to grams fields.
- A deleted row vanishes from list streams, so "menu action on a just-deleted row" is tested as repository NotFoundException plus an `EntityListPage` action that throws it (error SnackBar hit-testable).
- `setArchived` on a missing id silently writes nothing (no NotFoundException); only update/reset/delete use `_get`.
- Derive always-on expectations from `BrewField.alwaysOnFields` instead of hard-coding Dose.
- Unknown `?methodId=` fallback is asserted via `sortMethods(...)` first active, not a hard-coded method name.

## 2026-11-30 (M4 T1 data/unit part)
- `test/helpers/fake_keep_awake.dart` (`FakeKeepAwake extends KeepAwake`, `calls`, `isOn`); `Fixtures.brew` now takes water/beverage/tempC/grindSetting/notes.
- BrewTimer guard: every test step needs >= 500 ms between accepted taps, and with pours the pill never becomes Stop, so end runs with `stop()` (not `primary()`); elapsed after Resume includes the stopped gap.
- B11 tests need a method with every field (`fx.method(fields: BrewField.values.toSet())`); the seeded V60 drops beverage etc. on create, so it cannot hold "stored extras".
- Records holding Lists compare by identity: assert `pourMs` apart from the tuple.
- `schemaAt(n).rawDatabase.execute(sql, [params])` seeds raw v3 rows, then `migrateAndValidate` and use the real repositories on the result.

## 2026-11-30 (M4 D1 kit widget tests)
- `FilledButton.icon`/`.tonalIcon` are private subclasses: `find.byType(FilledButton)` misses them, use `find.bySubtype<FilledButton>()`; `enableFeedback` is only readable via `.style?.enableFeedback`.
- Timer-bar tests: `FakeBrewClock.advance` plus `tester.pump(by)` drives the ticker; never `pumpAndSettle` while running (ticker never settles). "No rebuild inside one second" is asserted with `identical(tester.widget<Text>(...), before)`.
- A SnackBar is still sliding in after `pump(400ms)` (Undo at y=684 on a 640 view): use `pumpAndSettle` before tapping its action.
- `Form.validate()` needs a `tester.pump()` before the error text is findable; `999:00` is a valid duration (minutes, 16.6 h), the clock regex allows 3 digits only.
- When another agent's WIP breaks lib/ compilation: `git archive HEAD | tar -x` into the scratchpad, copy the gitignored generated files, run `flutter gen-l10n`, copy `test/`, and run there.

## 2026-11-30 (M4 T1 flow/phone tests)
- `test/helpers/brew_ui.dart` (`BrewRig.pump`, `tapTimer`, `runV60`, `pick`, `inPicker`, `mockPlatformChannel`) is the shared harness for brew flows; `pumpCoffeeDiary` now takes `overrides` (fake `brewClockProvider`/`keepAwakeProvider`).
- `tapTimer` advances the fake clock BEFORE tapping, so `brewedAt` equals `rig.startedAt` (clock after the Start tap), not the clock's initial value.
- On the Android test platform every Material tap (FAB, pickers) plays `SystemSound.click`: call `platform.clear()` right before timer taps when counting sounds; timer buttons use `enableFeedback: false`.
- The shell FAB text "New brew" stays findable after the form opens only if offstage routes are included; assert the form with `find.byType(BrewFormScreen)` instead of its title text.
- `scrollUntilVisible` stops once a lazy-list child is merely built (cache extent), so drag further before asserting geometry against the FAB; several auto-archived bags in one save are unreachable through the UI (only covered in `depletion_prompt_test`).

## 2026-11-30 (M4 post-review tests)
- An `Error` thrown by `FormPage.onSave` is rethrown after the `finally`, so it never reaches `tester.takeException()`; capture it with `runZonedGuarded(() => tapSave, ...)`.
- Compact bar (keyboard open): the secondary is an icon-only `IconButton` with a tooltip, so find it with `find.byTooltip(label)`, not `rig.button(label)`.
- `BrewTimer` property test (300 seeds, `FakeBrewClock` wall jumps/set-backs) lives in `brew_timer_invariants_test.dart`; elapsed monotonicity is only asserted across consecutive running readings.
- Do not create two `createTestDb()` in one widget test (drift warning); split per-DB assertions into separate tests.
- `python str.index("    });\n")` also matches inside deeper-indented closers; check edits with `dart format` before running.

## 2026-11-30 (Rita F1 long-time bar test)
- Set text scale with `tester.platformDispatcher.textScaleFactorTestValue` after `BrewRig.pump` (reset via addTearDown).
- Rendered sizes can be 47.999999999999986: compare 48 dp minimums with a 1e-6 tolerance.
- Past 1 h: `clock.advance` + `tester.pump(duration)` in one jump is enough to reach the h:mm:ss display.

## 2026-11-30 (M5 T1 kit/service tests)
- `test/helpers/fake_timers.dart` (`FakeTimers.startTimer` + `advance`/`fireNext`/`pending`) replaces ad-hoc timer fakes; `RatingReminders` tests set `now` first, then `timers.fireNext()`.
- Host tests (`reminder_tap_test.dart`) override `routerProvider` with a tiny GoRouter and `ratingRemindersProvider` with a fake-clock service; read the pushed route via `router.routerDelegate.currentConfiguration.last.matchedLocation` (`.uri` ignores pushes).
- Lifecycle in tests: `handleAppLifecycleStateChanged(inactive)` then `resumed` (paused -> resumed asserts); semantics actions via `tester.semantics.increase(find.semantics.byLabel(...))`.
- Gesture tests on a parent-owned value need `tester.pump()` after each tap, or the widget still sees the old value (re-tap/clear logic reads `widget.value`).
- Group header tests: flavor root labels are not the obvious ones (chocolate is under "Nutty/Cocoa"); assert headers from the wheel data, not guesses.

## 2026-11-30 (M5 T1 flow/phone tests)
- `pumpCoffeeDiary`/`BrewRig.pump` take `scheduler:` (a `FakeReminderScheduler`, exposed as `rig.scheduler`); never add a second `reminderSchedulerProvider` override in `overrides` (Riverpod asserts on a double override).
- `test/helpers/rating_ui.dart`: `scoreBar(label)`, `tapScore(tester, label, n)` (ensureVisible + tapAt segment), `filledSegments`; `appBarAction(tester, text)` in `equipment_ui.dart` opens the app bar menu. `Fixtures.rating` takes all five attributes.
- Discard dialog's cancel is "Keep editing" (not "Cancel"); a wrong dialog finder in a flow test makes `flutter test` hang after the failure, so always run with `timeout` and `pkill -f flutter_tester`.
- A new brew needs `rig.type('Dose', ...)` before `rig.save()`, else the form silently does not save (and the reminder permission is never asked).
- Read-only `ScoreBar` taps miss hit-testing on purpose: assert `onChanged == null` and use `tap(..., warnIfMissed: false)`.

## 2026-11-30 (M5 Rita-fix tests)
- `_safe` only swallows Exceptions: an Error from the scheduler surfaces as an uncaught zone error; observe it with `runZonedGuarded` around `start()` + `settle()` (create the service inside the zone).
- Settled-reminder tests: fire the timer with `now` advanced, then `setMinutes(bigger)`; assert `scheduled` length unchanged. A raised delay that already passed goes through the `old.due != due` branch (cancel, no schedule).
- Geometry for headers: `getTopLeft`/`getTopRight` of the `Text` inside `SectionHeader` vs `getRect(find.byType(BottomSheet))`; `pumpApp(textDirection: rtl)`; `_open` in the sheet tests now forwards `textDirection`.
- `BrewRig.pump(overrides: [...])` takes extra provider overrides (e.g. a repository subclass whose `delete` throws `Exception`) to reach the SnackBar error path.
- Sort imports alphabetically (`directives_ordering` is flagged by analyze after hand-adding imports).

## 2026-11-30 (M6 T1 flow/phone/lifecycle tests)
- `test/helpers/data_ui.dart`: `pumpData` (app on Settings or the data page, fake files + memory backup store), `untilIdle` (progress dialog) / `untilTrue` (no dialog), `backupOf` (real ZIP from another DB), `fileWith`, `v5Json`, `rowsOf`, `dataJsonOf`. Anything touching the import reader or zip isolate must run inside `t.runAsync` or the test hangs (and `flutter test` then prints nothing until killed).
- Tapping a button that starts work behind `runWithProgress` must be followed by `untilIdle`, never `pumpAndSettle` (the spinner never settles).
- Drift `store_date_time_values_as_text` keeps full precision (ms and even us) in the DB and the export; the importer's merge compares whole seconds on purpose, so a same-second edit ties and keeps the device row.
- `integration_test/` has no `integration_test` package in pubspec: the file uses only `flutter_test` + test helpers (analyze clean). To check it headless, copy it into `test/` with the imports rewritten, run, delete (a file under `integration_test/` makes `flutter test` ask for a device).
- Full-app lifecycle: `binding.handleAppLifecycleStateChanged(inactive)` then `hidden` fires `AppLifecycleListener.onHide`; DB edits inside `t.runAsync` reach the service via `tableUpdates`.

## 2026-11-30 (M7 T1 non-S4 tests)
- While another agent edits `lib/` in the same worktree, anything importing `pump_app.dart` (router) may not compile: run it in a snapshot (`git archive HEAD` into the scratchpad, copy ignored generated files with `git ls-files --others --ignored --exclude-standard lib test`, then `flutter pub get`). Never `pkill flutter_tester` (kills other sessions' runs; the classifier denies it).
- macOS `sed -i '1i ...'` fails; use python to prepend imports. `tinyPng()` in `test/helpers/photo_files.dart` is a decodable 1x1 PNG for `Image.file` tests (wait with `runAsync` + pump).
- Semantics of `PhotoField`: the label lives on a child node; use `find.bySemanticsLabel(label)` then `getSemantics`, not `find.byType(PhotoField)`. Close button visual is 40 dp, the tap target (semantics rect) is 48.
- Two-finger pinch in tests: first moves are eaten by slop (a 40+40 spread gave exactly 1.5x); assert `> 1.2`, and `pump(1s)` after `up()` or a DoubleTap timer stays pending.
- Parser: a 300-line parse takes 30-50 ms here (budget 300 ms); two-edit roaster typos still match with a lower score; "a b c" becomes a preselected name (noise).

## 2026-11-30 (M7 T1 S4 screens)
- `test/helpers/scan_ui.dart` (`ReviewRig`: pushes the scan route on the real app and records the popped `CoffeePrefill`; `GatedRecognizer`; `chipOf`/`chipOn`/`tapChip`) and `test/helpers/coffee_photo_ui.dart` (`CoffeePhotoRig`: seed coffees with a photo file, `untilReviewRead`). Fixtures with a front and a back page need `rig.sides(name)`: the origin lines live on the back.
- Seed rows with plain awaits in the test body, never inside `runAsync` (hangs); a hung/failed test makes `flutter test` wait for its timeout, so always run with `timeout` and `--plain-name`. Seeded photos must `store.unpin(path)` (newPath pins), or the repository never deletes the old file.
- File deletions after a commit are real IO: poll with `untilTrue(t, () => rig.files()...)`, don't assert right after Save.
- Review chips are lazy: use a tall view for logic tests, phone view only for layout. New values start off; the form shows several varieties as one `Text` ("SL28, SL34") and the detail uses `Text.rich` (`textContaining(..., findRichText: true)`). "Colombia" is a built-in variety, not a new value.
- `pumpAndSettle` never settles while the review reads (spinner): use `untilRead`/`untilReviewRead`, and wait for the route to exist before waiting for the spinner to go.

## 2026-11-30 (M7 Rita findings: device test, v6 fixtures)
- Images for device tests come from `tool/make_photo_fixtures.swift` (macOS ImageIO writes real EXIF orientation/GPS/Make/Model); it also emits `test/fixtures/photos/photo_fixture_bytes.dart` (base64) because a device test cannot read repo files. No PIL/exiftool needed.
- `test/helpers/jpeg_exif.dart` is a package-free EXIF tag reader (IFD0 + Exif + GPS pointer); `photo_fixtures_test.dart` guards the fixture so CI notices a broken generator.
- `integration_test/photo_privacy_test.dart` skips native tests via `skip: Platform.isAndroid||isIOS ? null : reason`; the export test runs under `flutter test integration_test -d flutter-tester`.
- Native normalize/OCR tests were NOT run on a device here; first run on an emulator may need threshold tweaks (red pixel check, OCR words).
- `FakeTextRecognizer.error` is now `Exception?` to simulate non-OCR failures.
## 2026-11-30 (M8 T1 stats data tests)
- `test/helpers/stats_fixture.dart`: `statsFixture(fx)` (Jan-Nov 2026, 4 brews/month, 3 coffees, KE/CO/custom origin, priced and unpriced bags, partial ratings and times) returns `StatsData` with a `SeedBrew` list so expectations are computed in Dart, never by the SQL under test; `statsNow`, `statsFixtureRange()`, `originId(key)`.
- DST checks (`stats_period_edges_test.dart`) assert hour lengths (167/169 h weeks) only when the machine zone has the Rome 2026 changes (`_hasDst`, otherwise skipped); edge/bucket membership asserts hold in any zone.
- Label helpers need no widget tree: `lookupAppLocalizations(Locale)` + `initializeDateFormatting('en'/'it')` in `setUpAll`.
- Hand-written migration tests go in their own file (`migration_v6_v7_test.dart`), `import 'package:drift/drift.dart' hide isNotNull, isNull`; `schema.rawDatabase.execute` seeds the old schema.
- Importing `flutter_localizations` next to `material_ui` clashes on `GlobalMaterialLocalizations`; use the `material_ui` one only.

## 2026-11-30 (M8 T2 screen tests)
- `test/helpers/stats_ui.dart`: `openStats` (real app on the Stats tab, fixed now, locale/theme/text scale/overrides), `barLabels`/`barCenter` (semantics of the painter bars), `scrollStatsTo`. A widget at the very edge of the list sits under the period bar and nav bar: the tap only warns and misses; use `Scrollable.ensureVisible(alignment: 0.4)`.
- Painter text is not findable: assert chart gridlines through the `BarChart` widget (`integer`, `values`) and `niceCeil`, and bars through semantics nodes (filter nodes without `\n`, the card node merges the title).
- Query-plan tests: `AppDatabase(NativeDatabase.memory().interceptWith(QueryInterceptor))` records the repository's real SELECTs; set `driftRuntimeOptions.dontWarnAboutMultipleDatabases` for the second DB. `interceptWith` needs `ApplyInterceptor` from drift.dart.
- A failing widget test that leaves things pending can make `flutter test` hang until killed (about 100 s); run with `timeout`, and kill only your own PIDs.
- Scroll regressions need frame-by-frame checks: `pump(16ms)` after the tap and print `maxScrollExtent`/`pixels`; the offset clamps for one frame when cards collapse while loading and never comes back.

## 2026-11-30 (M8 KeepLast follow-up)
- Cards using KeepLast keep stale data while loading: assert chips/lists only after `pumpAndSettle`, and scroll back up before looking for off-screen chips (ListView does not build them).
- A test that throws inside `pumpAndSettle` can hang the runner at shutdown ("Cannot add event while adding stream"); put `@Timeout(Duration(seconds: 20))` on UI test files so they fail fast.
- Real bug found by the T2 test "All over more than 24 months": KeepLast hands out old buckets while `range.edges` is already new -> RangeError in ConsumptionCard.

## 2026-11-30 (lean suite)
- Owner target: ~500 tests, suite under ~4 min; rules are in docs/TESTING.md "Lean suite". Prefer one flow + edge cases per screen; one locale/theme/handedness combination.
- Matrix loops (locale x theme x handedness, seeds 0..300, per-language tables) inflate counts silently: count `testDone` events, not `test(` calls.
- A fresh git worktree cannot download the sqlite3 native asset in the sandbox: copy `.dart_tool/hooks_runner/shared` from the main checkout.
- When mass-deleting tests, drop empty `for` loops, unused helpers and imports (`dart fix --apply test`, then `flutter analyze`).

## 2026-12-01 (lean suite, second pass)
- 1167 -> 511 tests, 88 s -> 57 s. A name-based remover (balanced-paren scan, first string literal) is far safer than hand edits; remove by unique substrings, since the first match wins ("Italian" hit the wrong test).
- Never regex-remove empty `group(...)` across a whole file with `.*?` and `re.S`: it spans several groups and wipes tests. Detect groups by balanced parens and remove those with no `test(`/`testWidgets(`/`for (` in the body.
- After removing tests, groups keep dead setUp/helpers: run the group sweep, then `dart fix --apply test`, then delete unused declarations until `flutter analyze` is clean.
- Per-file counts need the json `suite` event (suiteID -> path); testStart `url` points at widget_tester for testWidgets.
- Rebase can drop tests silently: the Drive-target picker test lives in `test/features/settings/data_flow_test.dart` now.

## 2026-12-01 (M9 device check)
- Device runs with seed data need no repo change: copy the repo to the scratchpad, add `lib/main_seed.dart` (Fixtures + a photo file written to the PhotoStore) and `flutter run -t lib/main_seed.dart`; the worktree stays clean. Fixture `exif_rotated.jpg` is almost white: generate a gradient PNG for visual checks.
- This Xcode has no Simulator.app, so there are no taps via GUI: a 400 ms poller in the seed main reads `/private/tmp/m9tap.txt` ("x y" in screenshot pixels) and dispatches pointer events; `xcrun simctl io booted screenshot` shows the result. Native sheets (share, permission) cannot be tapped this way.
- Android: `adb shell run-as <pkg>` can overwrite files in `app_flutter/`; a stray `monkey` launch opened a Google sign-in screen, use `am start -n <pkg>/.MainActivity`.
- Card visual check: with a photo band and a long body the body shrinks to ~0.6 and leaves the right half empty (score not right-aligned); without the photo it fits at full scale.

## 2026-12-01 (M11 tests and device check)
- Release device check without a PC-side tap tool: `adb shell input tap` works on Android; `adb shell cmd uimode night yes|no` flips dark mode and `am start -W` + immediate `screencap` catches the splash. adb/emulator live in `~/Library/Android/sdk/{platform-tools,emulator}`, not on PATH.
- Android 12+ draws its own splash (launcher icon in a circle); the dark one clips the saucer at the circle edge, the light one does not show a circle (same color as the background).
- The Pixel launcher put a pink ring on our dock icon (not in the foreground asset): a launcher effect, not an asset bug. The simulator also kept an old Flutter-default "Coffee Diary" from an earlier bundle id.
- `sed -i` on macOS needs `-i ''`; a failed sed in a chain silently skipped my edit but the test still passed because the line was harmless: check the file after sed.
- About test reaches Settings via the real router (pumpCoffeeDiary), then scrollUntilVisible; call `registerExtraLicenses()` first so the licenses page lists ML Kit and Natural Earth.

## 2026-12-01 (demo data)
- Seeded demo data must respect domain rules (brew date >= bag purchase, stock >= 0); assert them in the existing test, not just row counts.
- Deterministic way to drain "finished" bags: prefer them for 2 of 3 brews and clamp the last dose to the remaining grams so they end at exactly 0 g.

## 2026-12-01 (large demo profile)
- `DEMO_PROFILE=large` (helper `test/tool/demo_data_large.dart`) plans brews in memory first (error-diffused daily counts for an exact total, weekly/seasonal weights), then inserts bags with `archived = remaining == 0`.
- A bag every 13 days left 22 brews without stock; every 10 days gives none. Assert `unstocked == 0` when tuning volumes.
- Drift `Expression<bool>` has no `&` without importing drift.dart; filter custom origins in Dart instead.

## 2026-12-03 (R12 guided recipes tests)
- A new guided Pour defaults to 0:00-0:20, so "end before start" needs End `000` (0:00), not `001`; the same error text appears in the sheet and under the row, so scope finders with `find.descendant(of: find.byType(BottomSheet), ...)`.
- A Note row has no text label until typed: open it with `find.byIcon(RecipeStepKind.note.icon)` (import `recipe_step_icon.dart`).
- Full suite on 2026-12-03: 935 tests, 59 s, none over 5 s (count `testDone` events without hidden/loading); well above the ~500 owner target, a prune pass is due.
- R12 left the ADR-0047 legacy pour list tests in `equipment_flow_test.dart` and `pour_grams_test.dart` on purpose: that editor still exists when Guided is off.

## 2026-12-03 (gap check: sync, photos, Drive)
- Read code before adding tests: sync plan rules and Drive client status mapping were already table-tested; real gaps were recipes (schema 3 steps) through the engine, missing/corrupt photos in export and import, and service-level state after a failed Drive write.
- Import with a photo missing from the ZIP is refused at read (brokenReference); a non-image photo fails at apply (invalidData) and rolls back; export writes a null path for a missing file. All by design, now tested.
- `FakeDriveServer.failPuts` answers the upload body (PUT) with 500 after the session started: a partial upload; `failNext` only hits the next request of any kind.
- A failed Drive write leaves lastSuccessAt, location and pending untouched; unavailable (revoked) stops automatic writes until backUpNow or a new pick.

## 2026-12-04 (R15 coffee link + QR tests)
- Full suite after R15: 1045 passed, 1 skipped, 62 s. Most R15 spec section 9 cases already existed; real gaps were the unknown stored colour on edit, QR screen handedness, and an encode-to-import end-to-end.
- Bug found: the coffee form wrote `_labelColor?.name`, so editing a coffee with an unknown (newer palette) colour reset it to null; spec 5.5 says unknown names are kept. Fixed with a `_labelColorPicked` flag (stored value kept until the user picks).
- End-to-end in `coffee_link_import_test`: `coffeeLinkUrl` -> `decodeCoffeeLink` -> `apply` on a second in-memory DB. A second `createTestDb` only logs drift's multiple-database warning, harmless.
- The web decoder vectors are a byte-identical copy; `coffee_link_test` compares it when `../Portfolio` exists (skips in CI). Portfolio `npm test`: 44 pass.
- `Handedness` has only left/right in tests (`leftSide`); handedness tests there compare x with half the 360 dp view.
