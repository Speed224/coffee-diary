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
- Timer state machine: start → bloom → pours → stop, and editing marks afterwards.
- Both locales build every screen without missing keys.

Commands: `flutter analyze`, `flutter test`, `flutter test integration_test -d flutter-tester` (headless, no
device; runs in CI after `flutter test`). On a device/emulator: `flutter test integration_test -d <id>`.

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

Statistics (M8):
- Data tests use `statsFixture()` in `test/helpers/fixtures.dart` (3 coffees, a custom origin and a coffee
  without one, roasters differing only in case, priced/unpriced bags, a bag-less brew, rated/unrated,
  timed/untimed, brews exactly at `from` (in) and `to` (out)) and a batch generator for 10,000 brews (< 1 s per
  query on CI; the same generator makes the 2,000+-brew backup for the device check).
- "Now" is always injected (`nowProvider` override / `now:` argument); period edges are asserted to be local
  midnight, which covers DST without changing the test time zone. Quartiles are checked against a Dart
  nearest-rank reference for n = 1, 2, 3, 4, 5, 8.
- Range queries carry a query-plan test: `EXPLAIN QUERY PLAN` must mention `brews_brewed_at`.
- Painters (`BarChart`, `RangeBar`) have no goldens: pure layout helpers (`niceCeil`, `labelStride`,
  `barRects`) are unit tested and bars are checked through their semantics nodes (walk the `SemanticsNode`
  tree; `find.bySemanticsLabel` does not see painter nodes). Kit widgets pump through
  `test/helpers/pump_kit.dart` in light and dark, EN and IT, 360x640, text scale 1.3.
