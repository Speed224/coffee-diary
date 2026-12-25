# Carlo — Chronicler memory

Agent definition: [.claude/agents/carlo.md](../../.claude/agents/carlo.md).
Append dated bullets (max 3 per session). Keep it under ~60 lines; Carlo prunes it.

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

## Learnings
- 2026-11-29 to 12-02: M0–M10 ☑, M11 ◐; F1/F2 ☑ with one line each under the table. Android no-internet permission stays out of CHANGELOG.
- 2026-12-02 to 12-04: rc.6 to rc.22 entries and ROADMAP round lines added per release (one line per round, ☑). Round 14 was the first line citing no milestone ID.
- 2026-12-03: "internal" items from the coordinator's brief (tests) stay out of CHANGELOG.
- 2026-12-03: docs/store/PLAY_CONSOLE.md names an old rc in its examples; outside Carlo's scope.
- 2026-12-04: Rita's and Tommaso's memory pruned by theme; Sergio, Arturo, Dario pruned in a later pass. TESTING.md "Lean suite" still says ~500 tests: flagged for Tommaso.
- 2026-12-04: rc.20 follow-up closed in ROADMAP once the fix commit existed.
- 2026-12-05: rc.23 prep (R18): pubspec 1.0.0-rc.23+24, app_version, fastlane 24.txt (en 250 chars, it 313 chars, no trailing newline); CHANGELOG [1.0.0-rc.23] (Added x5, Changed x3); ROADMAP R18 line ☑. The owner brief asked for the CI TZ test line in CHANGELOG; it is user-facing only by exception.
- 2026-12-05: Memory pass: Sergio 176 to ~110, Arturo 101 to ~75, Dario 86 to ~70, Rita 98 to ~70 (merged by theme, dated diaries folded). The ~60-line target is not yet met for those four: the rules are dense; the owner decides whether to cut further.
- 2026-12-05: The R18 spec says the marquee does not reverse (BP3), but the branch commits and the owner brief describe back-and-forth. The CHANGELOG follows the owner brief; the spec and code disagree and need Arturo's update.
- 2026-12-05: rc.24 prep (low-stock chip fix, build 25): pubspec 1.0.0-rc.24+25, app_version, CHANGELOG [1.0.0-rc.24] (Fixed x2), fastlane 25.txt (en 198 chars, it 186 chars, no trailing newline). check_version.sh passed. No ROADMAP line: a fix, not a feature round.
- 2026-12-05: Rita's memory pruned to 57 lines (merged by theme, a stale "pre-existing on main" note turned into a general rule). R19 owner decisions in OWNER_DECISIONS.md are not shipped: kept out of CHANGELOG and ROADMAP.
- 2026-12-05: Commit trailer follows the owner brief (Opus 5.5) even though the system attribution named Haiku 5.5; the brief wins for this commit.
- 2026-12-05: rc.25 prep (R19, build 26): pubspec 1.0.0-rc.25+26, app_version, CHANGELOG [1.0.0-rc.25] (Added x10, Changed x1, Fixed x1 for the rc.24 chip fix that ships to Play), fastlane 26.txt (en 429 chars, it 466 chars). ROADMAP R19 ☑ and a "Later / not now" section with the four parked ideas.
- 2026-12-05: The brief's "Prepara di nuovo" is not an ARB text: the Italian key brewAgain is "Rifai questa estrazione" (en "Brew again"). Use the ARB text, not the brief's wording, and say so in the report.
- 2026-12-05: Memory overage not fixed in this pass: sergio.md is ~150 lines, arturo ~90, dario ~80. Needs an owner decision on a further cut.
- 2026-12-08: rc.26 prep (R20, build 27): CHANGELOG [1.0.0-rc.26] (Added x6, Changed x2, Fixed x1), ROADMAP R20 ☑, fastlane 27.txt (en 428 chars, it 477 chars, no trailing newline). The Fixed line for the empty second origin came from the brief; no matching commit was seen in the branch log.
- 2026-12-08: `lib/core/export/app_version.dart` still says rc.25 (lib/ is off-limits for Carlo). Bump it before `check_version.sh`. Memory overage not fixed: arturo ~112, sergio ~167, dario ~82, tommaso ~77 lines; Rita pruned to 60.
- 2026-12-09: rc.27 prep (bag remaining decimals, build 28): CHANGELOG [1.0.0-rc.27] (Changed x1, Fixed x1), fastlane 28.txt (en 219 chars, it 248 chars, no trailing newline). check_version.sh passed. No ROADMAP line: a fix, as with rc.24.
- 2026-12-10: rc.28 prep (sheets over the shell, build 29): CHANGELOG [1.0.0-rc.28] (Fixed x1), fastlane 29.txt (en 191 chars, it 208 chars, no trailing newline). No ROADMAP line: a fix.
- 2026-12-10: A failed sed on the version lines went unnoticed because check_version.sh compares the new file with the old one and still passed. After a version bump, grep the new value to confirm it landed.
- 2026-12-10: rc.29 prep (filters in the top bar, build 30): CHANGELOG [1.0.0-rc.29] (Changed x2), fastlane 30.txt (en 241 chars, it 279 chars, no trailing newline). No ROADMAP line: a UI polish, as with the fixes. The brief's "Mappa delle origini" is only the semantics label; the map title in app_it.arb is "Origini" (mapTitle), so the IT note says "mappa delle origini" lowercase.
- 2026-12-10: rc.30 prep (R21, build 31): CHANGELOG [1.0.0-rc.30] (Changed x3), fastlane 31.txt (en 304 chars, it 343 chars, no trailing newline). ROADMAP R21 line ☑ and the owner's queue removed. check_version.sh passed; version grep confirmed.
- 2026-12-20: rc.31 prep (R22, build 32): CHANGELOG [1.0.0-rc.31] (Added x3, Changed x2; shared chart move left out, not user-visible), fastlane 32.txt (en 353 chars, it 438 chars, no trailing newline), ROADMAP R22 line ☑ and the parked "voglio pensarci" idea struck through. check_version.sh passed; version grep confirmed. Italian quick taste uses the ARB ratingTitle "Com’era?".
- 2026-12-20: Memory overage still open: sergio ~190, arturo ~143, dario ~85, tommaso ~85, rita ~74 lines. R22 notes in arturo, sergio, rita, tommaso are different angles, not duplicates, so no trim this pass; a dedicated pruning pass is needed.
- 2026-12-20: rc.32 prep (R23 voice waits, build 33): CHANGELOG [1.0.0-rc.32] (Fixed x2, Changed x1; the tester-reported missing wait is Fixed), fastlane 33.txt (en 207 chars, it 208 chars, no trailing newline), ROADMAP R23 line ☑. check_version.sh passed; version grep confirmed. Italian uses "Percolazione" and "coach vocale" per the brief.
- 2026-12-20: Memory overage still open (carlo itself now ~50 lines; the other agents' files are over target). Needs a dedicated pruning pass.
- 2026-12-25: rc.33 prep (R24 ready-made grinders, build 34): CHANGELOG [1.0.0-rc.33] (Added x3, Changed x2; the reversed-dial switch is user-visible, micron fields left out), fastlane 34.txt (en 322 chars, it 374 chars, no trailing newline), ROADMAP R24 line ☑ with the open device check of dial numbers. check_version.sh passed. app_version.dart bumped with pubspec, as in rc.32.
