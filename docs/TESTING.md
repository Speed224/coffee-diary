# Testing

Owner: **Tommaso**.

| Level | What | Tooling |
|---|---|---|
| Unit | Repositories, stock math, ratio, export/import, CSV encoder, OCR text parser | `flutter_test`, drift in-memory DB |
| Widget | Shared UI kit (`core/ui`), handed layout in all 3 modes, timer state machine | `flutter_test` |
| Integration | Happy path: add coffee + lot → brew with timer → rate → stock decreases → export | `integration_test` |

Mandatory tests:
- Export → import → export round-trip yields identical `data.json`.
- Every DB migration has a test from the previous schema version.
  The generated drift loop (`test/drift/app_database/migration_test.dart`) migrates every start
  version, but only to the **latest** schema: `beforeOpen` seeds built-ins during
  `migrateAndValidate`, and intermediate targets lack the tables it seeds, so they cannot be
  validated. Chain coverage comes from every start version -> latest, plus a data-integrity
  test per step.
- No preset data (R8, ADR-0043): `createTestDb()` is a fresh install: built-ins and the default sync source, no
  waters. Sync never touches the network in tests: `testOverrides` serves the repository's `data/` through
  `FakeHttpsFetcher`; `syncInto(db)` (same helper file) fills a DB the way the Sync button does.
- Sync (ADR-0043): the rules live in the pure planner (`sync_plan_test.dart`, table-driven); engine tests use an
  in-memory DB and the fake fetcher; `test/data/data_files_test.dart` validates every file in `data/` with the
  app's own parser (CI gate for the default source).
- Timer state machine: start → bloom → pours → stop, and editing marks afterwards.
- Both locales build every screen without missing keys.

Commands: `flutter analyze`, `flutter test`, `flutter test integration_test -d flutter-tester` (headless, no
device; runs in CI after `flutter test`). On a device/emulator: `flutter test integration_test -d <id>`.
- Run **one** `flutter test` process per worktree, with the default concurrency (about 50 s for the whole
  suite). It builds the sqlite3 native asset once and shares it, so it does not race (checked 2026-12-02 from a
  deleted `build/native_assets`). Two `flutter test` processes at once in the same worktree DO race on
  `build/native_assets` (libsqlite3) and unrelated files fail. CI runs one `flutter test`: nothing to change.
- Timing: `flutter test -j 1 --file-reporter json:<file>` gives one test at a time with start/done times per
  test (and a `loading` entry per file, the compile); sum them per test and per file to find slow ones.
- Wait helpers (`untilIdle`, `untilTrue` in `test/helpers/data_ui.dart`) alternate a zero-length real-zone yield
  and a 20 ms pump, bounded by real time. Never sleep real milliseconds per pump: drift runs in the fake zone and
  needs pumps, not time (a 10 ms sleep per pump made each export/import wait cost ~6 s).

Regression rules (M3):
- Every form gets at least one phone-size (360x640) test; the tall view alone hides overflow and range bugs.
- Repository validation (decimals, ranges, unknown ids, missing rows) is tested at the repository
  and, where the UI depends on it, through `EntityListPage` (error SnackBar must be hit-testable).
- Always-on fields come from `BrewField.alwaysOnFields`; tests derive from it, never hard-code `dose`.

Timer and platform (M4):
- The timer state machine (`BrewTimer`) is tested with a fake `BrewClock` (controlled `now()` and
  `monotonic()`), never real time: phases, the 500 ms tap guard, Resume, and elapsed = max(monotonic,
  wall clock).
- Widget tests that mount the brew form stub the `coffee_diary/screen` channel
  (`TestDefaultBinaryMessengerBinding` mock handler) and can assert the keep-awake calls.

Ratings and reminders (M5):
- The reminder service (`RatingReminders`) is tested with `FakeReminderScheduler` (records
  schedule/cancel, `enabled`/`requestResult` flags, `simulateTap(id)`) and an injected clock and
  `FakeTimers` (manual `startTimer` + `advance`), never real waiting.
- `pumpCoffeeDiary` overrides `reminderSchedulerProvider` with the fake by default: widget tests never
  hit the `coffee_diary/reminders` channel. Only `reminder_scheduler_test` talks to a mocked channel
  (method names and arguments, missing plugin swallowed).

Export, import and backup (M6):
- The round trip is **byte-identical**: `Fixtures.everything()` → export with an injected clock →
  replace-import (and merge into an empty DB) → export with the same clock → same `data.json` bytes; CSV of
  both DBs identical.
- One hand-written export fixture per schema version in `test/fixtures/export/` (`v1.json … vN.json`, plus
  `cli.zip` made with the `zip` CLI); a schema bump adds the next fixture and its test.
- Registry guards: every drift table except `settings` is in `exportTables` (parents first),
  `exportReferences` matches `PRAGMA foreign_key_list`, `exportSteps` keys = `1..schemaVersion-1`.
- Drive backup (F2, ADR-0037): `FakeGoogleAuth` (scripted tokens/failures, records `clearToken`/`revoke`) and
  `test/helpers/fake_drive_server.dart` (in-memory Drive v3 on a loopback `HttpServer`). Drive tests use plain
  `test()` and never `TestWidgetsFlutterBinding.ensureInitialized()`: its `HttpOverrides` answers 400.
- Platform: `FakeFileTransfer` (records calls; scripted cancel/`unavailable`/`notPersistable`) and the M5
  `FakeTimers` + injected clock for `BackupService`; widget tests never hit the `coffee_diary/files`
  channel. Only `file_transfer_test` talks to a mocked channel.
- Byte checks (BOM, ZIP bytes) read bytes: `File.readAsStringSync` strips the UTF-8 BOM.

Photos and label reading (M7):
- OCR fixtures live in `test/fixtures/ocr/*.json` (each file = a list of pages, each page an `OcrPage` JSON
  list of lines; hand-written from typical bags, our own text). Real-bag fixtures are added from device runs:
  debug builds `debugPrint` each page's JSON. Shared parser setup (built-in catalog items, lexicon, fixture
  loader) is `test/helpers/scan_kit.dart`; keep roaster lists per test (a shared roaster changes other fixtures).
- Parser tests pin the exact preselected set per fixture and the `ScanScores` constants; the 300-line parse
  stays under 300 ms.
- Platform: `FakePhotoCapture` (scripted files / cancel / `PhotoException`; `normalize` copies bytes) and
  `FakeTextRecognizer` (pages by path from fixtures; can throw) in `test/helpers/`; widget tests never hit the
  `coffee_diary/photos` or `coffee_diary/ocr` channels. Only `photo_capture_test` and `text_recognizer_test`
  talk to a mocked channel. `tinyJpeg()` gives valid image bytes for the photo store and import checks.
- Native normalize (upright, ≤ 1600 px, no GPS/Make/Model) and real OCR are covered only by the device
  integration test (`integration_test/`, committed test image with EXIF orientation 6 and fake GPS).
- File checks go through `PhotoStore.dir` in a temp directory: discarded forms, replaced and removed photos
  and failed imports must leave no file behind.
- Water labels (R4, ADR-0039): `label_water_test.dart` builds the spec samples A-F with `pageOf` (B, the
  two-column table, as hand-placed boxes) and pins every reading (value and "below"); the word data test checks
  that no name of one value folds to another and that ignored values (nitriti, silice, ...) match nothing. A real
  bottle label that misses a value becomes a `test/fixtures/ocr/water_*.json` fixture.
- `LabelReading` (sides, generation guard, cleanup) is shared by both reviews: the coffee review tests cover
  it; the water form flow test (`water_flow_test.dart`) drives camera -> review -> Fill -> Save at 360x640.
  Close the keyboard before `ensureVisible` + tap in long forms: a focused field scrolls itself back.

Statistics (M8):
- Data tests use `statsFixture()` in `test/helpers/stats_fixture.dart` (3 coffees, a custom origin and a coffee
  without one, roasters differing only in case, priced/unpriced bags, a bag-less brew, rated/unrated,
  timed/untimed, brews exactly at `from` (in) and `to` (out)) and the batch generator `seedBulkBrews()` in
  `test/helpers/stats_bulk.dart` for 10,000 brews (< 1 s per query on CI; the same generator makes the
  2,000+-brew backup for the device check, see below).
- "Now" is always injected (`nowProvider` override / `now:` argument); period edges are asserted to be local
  midnight, which covers DST without changing the test time zone. Quartiles are checked against a Dart
  nearest-rank reference for n = 1, 2, 3, 4, 5, 8.
- Range queries carry a query-plan test on the **real** statements: a drift `QueryInterceptor` records every
  SELECT the repository sends, and each one touching `brews` is run again under `EXPLAIN QUERY PLAN`, which must
  mention `brews_brewed_at`. Never copy the SQL into the test.
- Painters (`BarChart`, `RangeBar`) have no goldens: pure layout helpers (`niceCeil`, `labelStride`,
  `barRects`) are unit tested and bars are checked through their semantics nodes (walk the `SemanticsNode`
  tree; `find.bySemanticsLabel` does not see painter nodes). Kit widgets pump through
  `test/helpers/pump_kit.dart` in light and dark, EN and IT, 360x640, text scale 1.3.
- Screen tests open the real app on the Stats tab with `openStats()` (`test/helpers/stats_ui.dart`: fixed "now",
  locale, theme, text scale, extra overrides; `barLabels`, `barCenter`, `statsScroll`, `chipSelected`,
  `scrollStatsTo`). Use `scrollStatsTo` before tapping inside the list: a widget at the very edge of the list is
  under the filters bar and the navigation bar (the tap misses with only a warning). Failing streams are
  simulated by overriding `statsRepositoryProvider` with a `StatsRepository` subclass; a slow methods list by
  overriding `brewMethodsProvider` with a gated stream.
- Regression tests for review findings live in `stats_regression_test.dart`: switching the period keeps scroll,
  group chip and metric; Brews gridlines are whole numbers; load errors show `commonLoadError`; no "No timed
  brews" hint while methods load.
- Backup for the device check (spec section 7), 2,000+ brews ending today, for the last 12 weeks and months to
  have data:
  `STATS_BACKUP_OUT=/absolute/path/stats.zip STATS_BACKUP_BREWS=2500 flutter test test/tool/stats_backup_test.dart`
  (`STATS_BACKUP_BREWS` defaults to 2500). Import the ZIP in Settings > Data (replace). Without
  `STATS_BACKUP_OUT` the file only checks the generator on 60 brews.
## Lean suite (owner, 2026-11-30)

The suite had ~2000 tests; the owner finds that far too many for this app. **Target: about 500 tests
in total, full suite under ~4 minutes.** Every agent follows these rules when adding tests.

- **Keep** (always): data-integrity tests (export/import round trip, migrations, stock math, timer
  state machine, parsers such as the OCR label parser, import validation); per screen one happy path
  plus the key edge cases (data loss, discard guard, Save reachable with the keyboard open at 360 dp);
  one localization/theme smoke test overall.
- **One combination:** do not multiply tests over EN/IT x light/dark x handedness unless the test is
  about l10n, theme or handedness itself. Pick one (EN, light) and cover the rest by the smoke test.
- **No duplicates:** the same behaviour is asserted in one place only (repository, widget or flow,
  not all three).
- **Table-driven:** many near-identical cases become one test looping over a table, or a few
  representative cases. Property-style tests use a handful of seeds (about 10), not hundreds.
- **Do not test** trivial getters, generated code, pixel/size micro-assertions, or the wording of
  every string.
- New feature budget: a handful of tests per feature (one flow + edge cases + its data-integrity
  case). If a new test pushes the count up, merge or drop an older, weaker one.
- Count with `flutter test --reporter=json | grep -c '"type":"testDone"'` (includes one
  "loading" entry per file).

Second lean pass (2026-12-01): 1167 -> about 510 tests, full suite about 55 s. Untouched on purpose: round trip,
migrations, real-label fixtures, release keep rules. Property tests run 2 seeds; EN/IT x theme x handedness
matrices are one combination each. Count includes the Drive-target picker test in `data_flow_test`.

Speed pass (2026-12-02, owner: the count may grow with features, slow tests are the problem): 810 -> 796 tests.
`-j 1`: 216 s -> 159 s wall, test bodies 145 s -> 89 s (the rest is ~69 s of per-file compile); slowest test
14.3 s -> 1.6 s, slowest file `data_flow_test` 32.6 s -> 4.0 s. Default `flutter test`: about 52 s. The cause was
the 10 ms sleep per pump in `untilIdle`/`untilTrue`; removed tests were parameter copies of one code path
(iOS variants of platform-agnostic keyboard cases, per-handedness copies of kit placement, EN+IT empty states).

Owner feedback (F1):
- `FakeTimerCues` (`test/helpers/`) is in `testOverrides` and records `(cue, vibrate, sound)`; only
  `timer_cues_test` talks to a mocked `coffee_diary/timer_cues` channel. `FakeFileTransfer` scripts backup
  `targets` and records `target`/`folderName`.
- Generated assets have a byte test: `test/tool/timer_sounds_test.dart` regenerates the WAVs and compares them
  with the committed files (header, durations, peak).
- Generated images: test content, size, PNG header and no-overflow; no goldens in CI (platform fonts).
- Schema v8: drift migration v1..v7 → v8, fixture `v7.json`, round trip with grinder scales and clicks/RPM.
- Schema v9: migration v8 → v9 keeps the shown order (`migration_v8_v9_test`), fixture `v8.json`, user order
  through export + import, repository reorder and one drag/Move up widget test (ADR-0038).

Origins map (M10):
- Tool tests live under `test/tool/` (`world_map_encoder_test.dart`: projection, simplify, anchor, encode →
  `WorldMap.decode` round trip, varint edges).
- The committed asset `assets/map/world_110m.bin` is tested directly (`world_map_test.dart`): header, every
  built-in origin present once and hit-testable at its anchor, holes (Lesotho), dots win over neighbours,
  garbled bytes → `FormatException`.
- Map interactions are tested through painter semantics nodes and the `TransformationController` state
  (double-tap 2.5×, reset); no goldens.

Lean suite (owner rule 2026-11-30): about **500 tests in total**; per screen one happy path plus the key edges
(regressions, golden-rule guards); no EN/IT × light/dark matrices (one locale/theme pass per kit widget is
enough). Full rules: Tommaso's lean-suite change.
