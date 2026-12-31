# Roadmap

Owner: **Carlo**. Status: ☐ todo · ◐ in progress · ☑ done.

| # | Milestone | Features | Status |
|---|---|---|---|
| M0 | Project setup: repo, docs, agent team, Flutter skeleton, CI | — | ☑ |
| M1 | App shell: navigation, theme mode, l10n EN/IT, handedness, settings storage | F1 | ☑ |
| M2 | Stock: coffees, lots, remaining grams, low-stock, archive | F2 | ☑ |
| M3 | Equipment: methods (built-in + custom), grinders, recipes | F3 | ☑ |
| M4 | Brew logging + timer (bloom, pours, editable marks) | F4 | ☑ |
| M5 | Rating + flavor tags + "how was it?" reminder | F5 | ☑ |
| M6 | Export / import ZIP + CSV + optional cloud-folder backup | F6 | ☑ |
| M7 | Photo + on-device OCR prefill | F7 | ☑ |
| M8 | Statistics | F8 | ☑ |
| M9 | Share card | F9 | ☑ |
| M10 | Origins map | F10 | ☑ |
| M11 | Release: Play Store / GitHub Releases APK | — | ◐ |

Base (M1–M6) is built before the "nice to have" milestones.

F1 (owner feedback round 1, after M7 and M8) ☑: grinder clicks and RPM, bag price per kg, timer cues, backup location, handedness tab order. See CHANGELOG.

M11 ◐: signing, release pipeline and gates are built; every release since `v1.0.0-rc.1` goes to GitHub Releases and to
the Play closed test (Alpha). Still open: Play production access (12 testers for 14 days) and the iOS channel.

F2 (Google Drive backup, owner feedback round 2, spec `docs/specs/f2-drive-backup.md`, ADR-0037) ☑: Android Drive backup through the Drive API, offline-first. See CHANGELOG.

Owner feedback round 3 (rc.7, 2026-12-03) ☑: map borders and filters, Stats filters, layout and FAB fixes, Stock sort and filters, equipment reorder, database v9 (ADR-0038). See CHANGELOG.

Owner feedback round 4 (rc.8, 2026-12-03) ☑: waters (Settings section, label reading, brew picker, share card and Stats filters), Stock bag sort, Stats periods, page transition and layout fixes, database v10 (ADR-0039). See CHANGELOG.

Owner feedback round 5 (rc.9, 2026-12-03) ☑: preset Italian waters, conductivity and coffee suitability verdict, Notifications settings, four button positions, backup merge of presets, form picker keyboard fix, database v11 (ADR-0040). See CHANGELOG.

Owner feedback round 6 (rc.10, 2026-12-03) ☑: floppy-disk Save and "+" add icons with long-press names, first-tap-only-ends-editing in forms, slider tap fix. See CHANGELOG.

Owner feedback round 7 (rc.11, 2026-12-03) ☑: online sync with configurable sources (ADR-0043), new brew timer (ADR-0044), reset local data (ADR-0041), coffee altitude (ADR-0042), search and sort, database v15. See CHANGELOG.

Owner feedback round 12 (rc.15, 2026-12-03) ☑: guided recipes with planned times and grams, live pour guide, Next step, Pause and Undo, step cues, three synced guided recipes, database v17 (ADR-0049). See CHANGELOG.

Owner feedback round 13 (rc.16, 2026-12-03) ☑: guided recipe steps reorder by drag or Move up/down, guided brew screen stacks past, current and future steps, fix for waits after an action inside a pour. See CHANGELOG.

Owner feedback round 14 (rc.17, 2026-12-04) ☑: guided brew screen keeps the timer on top and lists every step done and to come, more compact current card, "over the plan" inside the card, fixes for duplicate-time steps and end-of-plan overflow. See CHANGELOG.

Owner feedback round 15 (rc.18, 2026-12-04) ☑: coffee import links (Android App Links, web page fallback), QR card as a 5×5 cm label, generated label with a colour chosen in the coffee form, database v18 (ADR-0050, ADR-0051, ADR-0052). See CHANGELOG.

Owner feedback round 16 (rc.19, 2026-12-04) ☑: restore from Google Drive with versions and a "(previous)" copy, connect guard that holds the automatic backup, Home restore link, Android backup excludes the backup state, QR logo follows the cup with a red outline, database unchanged. See CHANGELOG and ADR-0053.

Owner feedback round 17 (rc.20, 2026-12-04) ☑: edge-safe margins for buttons, action bars and floating buttons on curved screens, folder-backup guard (Restore / Replace / Cancel), undo of a restore keeps the backup on hold, folder detection fails safe. See CHANGELOG.

Owner feedback round 18 (rc.21, 2026-12-04, spec R17) ☑: remove grams from a bag with a reason and Undo, bag History of brews and removals, removals in backups (export format 19), not counted in Stats. See CHANGELOG.

Owner feedback round 19 (rc.22, 2026-12-04) ☑: label colour dot stays inside its field, applies to every picker field with an icon. See CHANGELOG.

Owner request R18 (rc.23, 2026-12-05, spec `docs/specs/r18-bag-picker-rows.md`, ADR-0055) ☑: bag picker rows with sliding name and notes, chips for roaster, grams, roast date and opened date, optional "Date opened" on the bag, "opened N days ago" in Stock, database v20. See CHANGELOG.

Owner feature round R19 (rc.25, 2026-12-05, spec `docs/specs/r19-brew-tools.md`, ADR-0056–0058) ☑: brew again,
TDS and extraction yield, compare two brews, voice coach for guided recipes, maintenance reminders, "Your year"
share card, grinder burr type and size, favourite coffees, grind hint chips, guided pour timeline, database v21. See CHANGELOG.

Owner feature round R20 (rc.26, 2026-12-08, specs `docs/specs/r20-blend-ratio.md` and `docs/specs/r20-roaster-blends-species.md`, ADR-0059, ADR-0060) ☑: live ratio beside dose and water, brew blends of up to five bags, roaster blends with origin percentages, coffee species per origin, database v22 with blends and origins in export v22, CSV coffeeGrams and species columns. See CHANGELOG.

Open follow-ups:
- Before any iOS release: exclude `backup_state.json` from iCloud backup (`isExcludedFromBackup`).
- S3 device check of the Drive restore (versions list, "(previous)" copy, connect guard).
- In-app "Scan QR" (the phone camera already scans the QR card).

Owner feature round R21 (rc.30, 2026-12-10, spec `docs/specs/r21-fab-height-map-zoom.md`) ☑: add (+) button at one height on every page (forms' Save and pages opened from Settings included), Stock search, camera and + in one bottom row, origins map zoom buttons at the hand side and zoom out to the whole world. See CHANGELOG.

Owner feature round R22 (rc.31, 2026-12-20, spec `docs/specs/r22-suggestions.md`, ADR-0061) ☑: Suggestions page from a lightbulb on brew and coffee detail (dial-in assistant, one change at a time, explained in words), "How was it?" quick taste saved and exported, Flow-through and Immersion method families, Brew again moved to the ⋮ menu on brew detail, database and export v23. See CHANGELOG.

Owner feature round R23 (rc.32, 2026-12-20, spec `docs/specs/r23-voice-waits.md`, ADR-0062) ☑: guided recipe voice coach says how long to wait after each pour, counts 3, 2, 1 before each step, and says to wait for the drawdown to finish. Database and export unchanged. See CHANGELOG.

Owner feature round R24 (rc.33, 2026-12-25, spec `docs/specs/r24-ready-grinders.md`, ADR-0063) ☑: nine ready-made grinders in Sync online, suggestions propose a click count that suits the grinder, dial number shown for some grinders ("30 clicks (0.6.0)"), a switch for grinders where a higher number is finer, database and export v24. Open: check the dial numbers on a real grinder. See CHANGELOG.

Owner feature round R25 (rc.34, 2026-12-31) ☑: Save and Close keyboard above the open keyboard in every form, ✓ key on number and time fields, TDS behind "Add TDS" at the end of the brew form. Open: try it on the phone. See CHANGELOG.

Technical debt round (rc.35, 2026-12-31, ADR-0064) ☑: atomic database upgrade, recovery screen when the diary does not open, messages instead of blank pages, backup folder protected on slow providers, native tests, libraries and SQLite 3.55.0, CI in parallel jobs. Open: try the recovery screen on a phone. See CHANGELOG.

## Later / not now

Owner's parked ideas (from `docs/OWNER_DECISIONS.md`, R19 section). Not planned.
- Freezer: a bag kept in the freezer pauses the roast age ("non ancora", not yet).
- ~~Dial-in assistant: grind suggestion from past brews~~ done in R22 (rc.31).
- Bluetooth scale ("voglio costruirla io prima", not now).
- AI over the journal ("interessante ma va pensata bene", not now).

## Open questions

- iOS distribution channel.
- Licence: the repository is public and has none.
