# Carlo — Chronicler memory

Agent definition: [.claude/agents/carlo.md](../../.claude/agents/carlo.md).
Append dated bullets. Keep it under ~60 lines; Carlo prunes it.

## Learnings
- 2026-11-29: M0 ☑; CHANGELOG has Added entries for skeleton, lint, CI, smoke test.
- 2026-11-29: M1 ☑ in ROADMAP; CHANGELOG Unreleased has M1 Added lines plus a Changed line for CI codegen. ROADMAP "Open questions" had no stray blank lines.
- 2026-11-30: M2 ☑; CHANGELOG Unreleased Added has 10 Stock lines. ROADMAP has no notes column or section, so deferred follow-ups were not added (ask coordinator if wanted).
- 2026-11-29: Hygiene: all agent files are under 30 lines. Duplicates to merge in the owners' files: the delegates rule (Arturo, Tommaso, Sergio). Stable facts to move to docs/ by their owners: the l10n delegates rule and the codegen-committed decision (Rita's open item, belongs in CONVENTIONS).
- 2026-11-30: M3 ☑ in ROADMAP; CHANGELOG Unreleased gained 9 Equipment/Coffee-lists Added lines plus a Changed line for database v3.
- 2026-11-30: ROADMAP has one line noting M4–M11 specs are ready as drafts in docs/specs/ (no per-milestone column exists).
- 2026-11-30: M4 ☑ in ROADMAP; CHANGELOG Unreleased gained 11 brew Added lines, a Changed line for database v4, and a new Fixed section (keyboard/Save fixes for all forms).
- 2026-11-30: M5 ☑ in ROADMAP; CHANGELOG Unreleased Added gained 10 rating/reminder lines, Changed now says database v5 (v4 line replaced since v4 never shipped), and Fixed gained a section-header alignment line.
- 2026-11-30: Rule of thumb: when a schema bump lands in the same Unreleased cycle, replace the earlier Changed line rather than stacking versions.
- 2026-11-30: M6 ☑ in ROADMAP; CHANGELOG Unreleased gained 9 export/import/backup Added lines and a Fixed line for bag dates before 2000. Technical details (own ZIP/CSV code, all-or-nothing import, CI integration test) stay out of CHANGELOG.
- 2026-11-30: Kept the CHANGELOG user-facing; the user-supplied summary was used as the source, no code or spec was read.
- 2026-11-30: M7 ☑ in ROADMAP; CHANGELOG Unreleased gained 9 photo/label Added lines, and the Changed line now says database v6 (v5 line replaced) plus the ~13 MB app size note.
- 2026-11-30: Android no-internet permission is a technical fact; it was left out of CHANGELOG and belongs in ARCHITECTURE if not already there (Carlo does not edit it).
- 2026-11-30: M8 ☑ in ROADMAP; CHANGELOG Unreleased gained 10 Stats Added lines and a new Changed line for database v7 (v6 line kept, per owner instruction to leave M7 entries intact; the "replace earlier version line" rule was not applied here).
- 2026-11-30: Stats summary was taken from the user-supplied text; no code or spec was read. Changed now stacks v6 and v7 lines; consider collapsing at M11 if nothing shipped.
- 2026-12-01: F1 ☑ noted in ROADMAP under the table (F1 is not a milestone row); CHANGELOG Unreleased gained a "Owner feedback (F1)" group of 12 lines and a Changed line for database v8 (v6 and v7 lines kept).
- 2026-12-01: Used the user-supplied F1 summary as source; the spec and code were not read. Owner feedback group is a non-standard subsection name, as requested; consider moving its lines into Added/Changed at release.
- 2026-12-01: M9 ☑ in ROADMAP; CHANGELOG Unreleased Added gained 5 share-card lines and Changed gained a line on the iOS photo-add permission text.
- 2026-12-01: Source was the user-supplied M9 summary; spec and code were not read. Carlo does not run tests.
- 2026-12-01: M10 ☑ in ROADMAP; CHANGELOG Unreleased Added gained 9 Origins map lines; the Stats Consumption/Average persistence fix went to Fixed, not Changed (no schema change in M10).
- 2026-12-01: Source was the user-supplied M10 summary; spec and code were not read. Carlo does not run tests.
- 2026-12-01: M11 ◐ in ROADMAP with the owner's open items under the table; CHANGELOG Unreleased gained icon/splash, About and portrait-only lines plus one signed-release Changed line. Store texts and gate details stayed out (user-facing rule).
- 2026-12-01: RELEASING.md §2 now uses the real secret and variable names, checked against release.yml and android-build.yml; base64 is piped through `tr -d '\n'`. Open for the owner or Sergio: `.env.example` uses `op://coffee-diary-keystore/...` item names and an `op://` CD_KEYSTORE_PATH, which do not match §1.
- 2026-12-01: Source was the coordinator's M11 brief plus the workflow and script files. Carlo does not run tests or builds.
- 2026-12-01: F2 (Google Drive backup) noted in ROADMAP under the table, as F1 was; the "F2" ID already names M2 Stock in the table, so future readers may confuse them. Consider a distinct ID (e.g. "F2-Drive") at the next owner feedback round.
- 2026-12-01: CHANGELOG Unreleased Added gained 5 Drive backup lines (kept the "Google Drive backup (F2)" lead); no Changed line since F2 has no schema change; the INTERNET permission and ML Kit telemetry pin are technical and were left out (belong in ARCHITECTURE if not there).
- 2026-12-01: Used the user-supplied F2 summary as the source; spec and code were not read.
- 2026-12-02: rc.6 release prep: CHANGELOG [1.0.0-rc.6] section and Play 7.txt files (en 440, it 495 chars; it-IT needed two trims to fit 500). check_version.sh passes.
- 2026-12-02: Kept M11 ◐ in ROADMAP (device test and store gates still open). Source was the coordinator's rc.6 list; spec and code were not read.
- 2026-12-02: rc.7 prep: pubspec bumped to 1.0.0-rc.7+8; CHANGELOG [1.0.0-rc.7] dated 2026-12-03; ROADMAP owner feedback round 3 line added. Source was the coordinator's summary and commit list; code and spec were not read.
- 2026-12-02: check_version.sh also needs lib/core/export/app_version.dart (appVersion, still rc.6) and fastlane changelogs 8.txt (en-US, it-IT). Both are outside Carlo's files, so the static check fails until they are updated.
- 2026-12-02: rc.8 prep: pubspec bumped to 1.0.0-rc.8+9; CHANGELOG [1.0.0-rc.8] dated 2026-12-03 (Added/Changed/Fixed from the coordinator's list); ROADMAP owner feedback round 4 line marked ◐ (not yet reviewed/merged). Spec and code were not read.
- 2026-12-02: The coordinator's app_version.dart and fastlane 9.txt changes were already in the worktree when Carlo ran; Carlo did not touch them. The schema v10 line follows the brief's Added wording, not the ADR text.
