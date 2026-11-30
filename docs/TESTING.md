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
