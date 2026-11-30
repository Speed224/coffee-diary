# Conventions

Owner: **Rita**. This is the checklist used in every review.

## Reuse (project rule #2)

- Before writing a widget, function or class, **search** `lib/core/` and the feature for an existing one.
- If a new piece differs from an existing one only by a value, **parametrize the existing one**.
- Behaviour that differs per brew method, per entity or per screen goes in **configuration/data**
  (e.g. `BrewField` sets), not in duplicated code or `switch` chains spread through the UI.
- Shared UI lives in `lib/core/ui/` and is owned by Dario. Screens compose these widgets.
- CRUD screens for simple entities (grinders, methods, recipes, custom catalog values, flavor tags)
  share one generic list/edit scaffold rather than one hand-written screen each: lists are
  `EntityListPage` (rows in sections), edits are `FormPage` or `NameFormPage` (ADR-0012).
- Don't abstract prematurely either: extract on the **second** real use, not the first.

## Dart / Flutter

- Follow *Effective Dart*. `flutter analyze` with zero issues, `dart format` applied.
- `const` constructors wherever possible. No `print` — use `debugPrint` or a logger in `core/utils`.
- No hard-coded user-facing strings: use `AppLocalizations`.
- No hard-coded colors, text styles or spacing in widgets: use `Theme.of(context)` and the
  spacing tokens in `core/ui/tokens.dart`.
- Files ≲ 300 lines; widgets ≲ 100 lines in `build`. Split when larger.
- Public APIs of `core/` have a one-line doc comment.
- **UI imports:** use `package:material_ui/material_ui.dart` (Flutter 3.50+ decoupled Material).
  Never import `package:flutter/material.dart`.
- **Generated code is not committed.** `*.g.dart` (drift) and `lib/core/l10n/generated/`
  (gen-l10n) are git-ignored and excluded from analysis; regenerate with
  `dart run build_runner build` and `flutter gen-l10n`. CI runs codegen before analyze.
- **Riverpod without codegen** (plain `Provider`/`Notifier` declarations): one less build step.

## Data

- Every new persisted field: drift column + migration + export/import + round-trip test, same PR.
- A new table = one `exportTables` entry (`core/export/export_tables.dart`); per-table import rules go in
  its `check`/`columnNormalizers` hooks, never in a per-table `if`/`switch` elsewhere (ADR-0020).
- Every `schemaVersion` bump: an `exportSteps` entry (identity allowed) + a fixture
  `test/fixtures/export/vN.json` and its test.
- No `insertOrReplace` / `InsertMode.replace` on tables with children (it deletes and cascades); merge uses
  `insertOnConflictUpdate`.
- Device-local state (backup location, status) stays out of the DB and the export (`backup_state.json`,
  ADR-0021).
- Units in names: `doseGrams`, `waterTempC`, `totalTimeMs`.

## Git

- Branches: `feat/…`, `fix/…`, `chore/…`, `docs/…`, `refactor/…`, `test/…` off `main`.
- [Conventional Commits](https://www.conventionalcommits.org/): `feat(brew): add pour marks to timer`.
- PRs are squash-merged; the PR title is the commit message.
- Versioning: SemVer in `pubspec.yaml` (`0.x` until first public release); tags `vX.Y.Z`.
- Never commit secrets, keystores, `key.properties`, `.env`.

## Review checklist (Rita)

- [ ] Follows golden rules in `AGENTS.md`.
- [ ] No duplicated logic / parameter-only copies; shared parts moved to `core/`.
- [ ] Strings localized (EN + IT both present).
- [ ] Theme tokens used, dark mode checked.
- [ ] Handedness respected for primary actions.
- [ ] Forms checked with the keyboard open (Save/timer reachable above it, keyboard dismissable) — in a widget test with `viewInsets` and on a simulator.
- [ ] Export/import updated for new data.
- [ ] Tests added/updated; analyze + tests green.
- [ ] No new dependency without justification.
- [ ] Docs/ADR updated when behaviour or architecture changed.
