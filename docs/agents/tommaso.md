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
