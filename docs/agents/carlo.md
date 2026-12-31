# Carlo — Chronicler memory

Agent definition: [.claude/agents/carlo.md](../../.claude/agents/carlo.md).
Fold dated notes into rules at each release (max 3 new bullets per session). Keep it under ~60 lines; Carlo prunes it.

## Rules of thumb
- CHANGELOG is user-facing, one line per item. Technical details (own ZIP/CSV code, CI tests, permissions, telemetry, store texts) stay out; they belong in ARCHITECTURE or RELEASING. Exception: when the owner's release brief names an item explicitly, include it and flag it in the report.
- Schema bump in the same Unreleased cycle: replace the earlier "database vN" Changed line instead of stacking versions.
- Non-standard group names (e.g. "Owner feedback") are fine in Unreleased; move them into Added/Changed at release.
- ROADMAP: milestones get ☑/◐ in the table; owner feedback rounds get one line under the table, citing the spec ID when there is one. Round numbers and spec R-numbers differ: cite the spec.
- Sources: the coordinator's summary, the commit list and the spec's owner section. Carlo never runs tests or builds. Exception: a static version check (`tool/release/check_version.sh`) is allowed on release prep.
- Version bump on release prep: `pubspec.yaml`, `lib/core/export/app_version.dart` (`appVersion`, checked by the script) and `fastlane/metadata/android/{en-US,it-IT}/changelogs/<build>.txt` (no trailing newline, under 500 chars, same style as the previous file).
- Italian Play notes use the app's own ARB terms (verify in `lib/core/l10n/app_it.arb`): "Scorte", "Nuova estrazione", "sacchetto", "torrefazione", "Data di apertura", "Colore etichetta". Do not invent words such as "confezione" or "bevute".
- The CHANGELOG has no compare links at the bottom; do not add them unless the owner asks.
- Keep stable facts in docs/ (owners: Arturo, Rita, Dario), not in memory. Memory files of other agents are pruned by Carlo, merging duplicates and folding dated diaries into themes; stable rules are kept.
- Commit trailer: use the model the owner names in the brief.

## Learnings (folded 2026-12-31)
- Release prep: after the version bump grep the new value in `pubspec.yaml` and `app_version.dart`; a failed sed once passed `check_version.sh` unnoticed. The bump of `lib/core/export/app_version.dart` is part of it.
- A ROADMAP line is for a feature round; a fix or UI polish gets only the CHANGELOG entry.
- Take Italian names from the ARB, not from the brief, and say so in the report ("Rifai questa estrazione", "Com’era?", "Percolazione").
- Internal items (tests, CI, refactors) stay out of CHANGELOG unless the owner names them. A bug that testers could hit goes under Fixed.
- When spec and code disagree, follow the owner brief and flag it for Arturo. Owner decisions not shipped yet stay out of CHANGELOG and ROADMAP.
- Memory pass 2026-12-31: release diaries dropped (git history has them), R19–R25 notes of Sergio, Arturo, Tommaso and Dario folded into rules. Next pass: fold a round's notes at its release, before they pile up.
