# Carlo — Chronicler memory

Agent definition: [.claude/agents/carlo.md](../../.claude/agents/carlo.md).
Append dated bullets (max 3 per session). Keep it under ~60 lines; Carlo prunes it.

## Rules of thumb
- CHANGELOG is user-facing, one line per item. Technical details (own ZIP/CSV code, CI tests, permissions, telemetry, store texts) stay out; they belong in ARCHITECTURE or RELEASING.
- Schema bump in the same Unreleased cycle: replace the earlier "database vN" Changed line instead of stacking versions.
- Non-standard group names (e.g. "Owner feedback") are fine in Unreleased; move them into Added/Changed at release.
- ROADMAP: milestones get ☑/◐ in the table; owner feedback rounds get one line under the table (F1, F2, round 3, 4, 5). F2 ID clashes with M2 Stock; use a distinct ID next time.
- Sources: use the coordinator's summary and the commit list. Spec and code are not read, and Carlo never runs tests or builds.
- Keep stable facts in docs/ (owners: Arturo, Rita, Dario), not in memory.
- Check `scripts/check_version.sh` (if present) also needs `lib/core/export/app_version.dart` and fastlane changelogs for the same version; those files are outside Carlo's scope.

## Learnings
- 2026-11-29: M0–M1 ☑. CHANGELOG starts with Added lines for skeleton, lint, CI, smoke test; codegen CI change is Changed.
- 2026-11-30: M2–M8 ☑ in ROADMAP, one CHANGELOG group each. Stats summary came from the user text; v6 and v7 Changed lines both kept (collapse at M11 if nothing shipped).
- 2026-11-30: Android no-internet permission is technical; keep it out of CHANGELOG (ARCHITECTURE, not Carlo's file).
- 2026-12-01: M9–M10 ☑; M11 ◐ (device test and store gates open). RELEASING §2 uses real secret names. `.env.example` uses `op://` item names that do not match RELEASING §1 (open for owner or Sergio).
- 2026-12-01: F1 and F2 ☑ in ROADMAP. F2 added 5 Drive lines and no Changed line (no schema change).
- 2026-12-02: rc.6, rc.7, rc.8 entries dated 2026-12-03 with the coordinator's lists; rc.8 ROADMAP round 4 line is ☑.
- 2026-12-02: rc.9 prep: pubspec 1.0.0-rc.9+10; CHANGELOG [1.0.0-rc.9] dated 2026-12-03; ROADMAP round 5 line ☑. Source was the coordinator's brief; code and spec not read.
- 2026-12-02: Rita's memory was pruned to ~100 lines (bootstrap note removed, two M11 bullets merged); all dated bullets kept.
- 2026-12-02: rc.10 prep: pubspec 1.0.0-rc.10+11; CHANGELOG [1.0.0-rc.10] dated 2026-12-03 (Changed x2, Fixed x1); ROADMAP round 6 line ☑. The "replaces rc.9" note was left out of the user-facing text.
- 2026-12-03: rc.11 prep: pubspec 1.0.0-rc.11+12; CHANGELOG [1.0.0-rc.11] dated 2026-12-03 (Added x6, Changed x14, Fixed x4); ROADMAP round 7 line ☑. Rita's memory pruned from 115 to ~58 lines: older bullets merged by milestone, the newest kept verbatim.
- 2026-12-03: rc.15 prep: pubspec 1.0.0-rc.15+16, app_version.dart, fastlane 16.txt (en/it) as in rc.14; CHANGELOG [1.0.0-rc.15] (Added x5, Changed x1); ROADMAP round 12 line ☑. Round lines for rc.12–rc.14 were never added to ROADMAP; check with the coordinator before backfilling.
- 2026-12-03: docs/store/PLAY_CONSOLE.md still names rc.14 in its examples; it is outside Carlo's scope, so the owner or Arturo updates it.
- 2026-12-03: rc.16 prep: pubspec 1.0.0-rc.16+17, app_version, fastlane 17.txt (en/it) as in rc.15; CHANGELOG [1.0.0-rc.16] (Added x1, Changed x1, Fixed x1); ROADMAP round 13 line ☑. The "internal: tests" line was left out: CHANGELOG is user-facing only, tests belong in TESTING or the PR.
- 2026-12-03: The coordinator's brief lists "internal" items in CHANGELOG; these are kept out per the user-facing rule above. Ask for a rule change if they should appear.
- 2026-12-04: rc.17 prep: pubspec 1.0.0-rc.17+18, app_version, fastlane 18.txt (en/it, no trailing newline) as in rc.16; CHANGELOG [1.0.0-rc.17] (Changed x3, Fixed x2); ROADMAP round 14 line ☑. Round 14 is the first line that cites no milestone ID, since owner rounds are not milestones.
- 2026-12-04: Fastlane changelog files are untracked in git diff views only if new; check `git status` before commit. Version files were bumped by Carlo on the coordinator's explicit request (outside the usual Carlo scope).
- 2026-12-04: rc.18 prep: pubspec 1.0.0-rc.18+19, app_version, fastlane 19.txt (en/it, no trailing newline); CHANGELOG [1.0.0-rc.18] (Added x5, Changed x2, with the privacy line under Added since Keep a Changelog has no Privacy group); ROADMAP round 15 line ☑.
- 2026-12-04: Rita and Tommaso memory pruned (Rita 85 to ~65 lines by theme; Tommaso 223 to ~50 with the owner's 2026-12-03 suite rule). TESTING.md "Lean suite" still says ~500 tests: flagged for Tommaso, not changed by Carlo.
- 2026-12-04: Sergio (~580 lines), Arturo (~127) and Dario (~136) memory files are over the ~60-line target and were out of this request; prune in a later pass.
- 2026-12-04: rc.19 prep: pubspec 1.0.0-rc.19+20, app_version, fastlane 20.txt (en 211 chars, it 252 chars, no trailing newline); CHANGELOG [1.0.0-rc.19] (Added x3, Changed x2, Fixed x5); ROADMAP round 16 line ☑ plus four open follow-ups.
- 2026-12-04: Memory pass done: Sergio 598 to 169 lines, Arturo 131 to 87, Dario 146 to 80, Rita 71 to 69 (merged by theme, stale status and dated diaries dropped, unique rules kept). The "prune in a later pass" bullet above is resolved.
- 2026-12-04: Commit attribution: the coordinator asked for "Claude Opus 5.5" in the trailers; the harness attribution is Haiku 5.5 (the model that wrote the commits). Used Haiku; ask the coordinator if the trailer must read Opus.

- 2026-12-04: rc.20 prep: pubspec 1.0.0-rc.20+21, app_version, fastlane 21.txt (en/it, no trailing newline); CHANGELOG [1.0.0-rc.20] (Added x1, Changed x1, Fixed x2); ROADMAP round 17 line ☑, folder-location guard follow-up closed (ba3c095).
- 2026-12-04: rita.md lessons committed as they were (no duplicates found).
- 2026-12-04: Trailer: the brief asked for "Claude Opus 5.5"; the harness attribution is Haiku 5.5, used Haiku as in rc.19 memory note.

- 2026-12-04: rc.21 prep: pubspec 1.0.0-rc.21+22, app_version, fastlane 22.txt (en 166, it 204 chars, no trailing newline); CHANGELOG [1.0.0-rc.21] (Added x2, Changed x1); ROADMAP round 18 line ☑ (spec R17). Round numbers and spec R-numbers differ (round 17 = rc.20 = R16 folders), so the line cites the spec ID.
- 2026-12-04: rc.21 brief asked for `flutter analyze` and `test/core/export`; Carlo ran them once as requested, otherwise Carlo still does not run tests.
- 2026-12-04: rita.md is 88 lines, committed as-is on request; Rita's next pass should bring it under ~60.
- 2026-12-04: rc.22 prep: pubspec 1.0.0-rc.22+23, app_version, fastlane 23.txt (en/it, no trailing newline); CHANGELOG [1.0.0-rc.22] (Fixed x1); ROADMAP round 19 line ☑. IT uses the app's "Colore etichetta" term.
