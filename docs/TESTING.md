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
- Timer state machine: start → bloom → pours → stop, and editing marks afterwards.
- Both locales build every screen without missing keys.

Commands: `flutter analyze`, `flutter test`, `flutter test integration_test` (device/emulator).
