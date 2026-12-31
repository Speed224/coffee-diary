# Arturo — Architect memory

Agent definition: [.claude/agents/arturo.md](../../.claude/agents/arturo.md).
Fold dated notes into rules at each release. Target ~60–80 lines; Carlo prunes it (pass 2026-12-05: merged by theme; the R17/R18 diaries folded in).

## Workflow and numbering
- ADR numbers: the next free one is in `docs/adr/` (next: see the last section). Gaps (0029) are reserved by parallel runs: check before numbering.
- Decision-ID prefixes (P, B, R, E, O, ST, SC, G, RL, Q, OF, GD, WA, WP, SY, GR, IM, DR, RG, BP) must not collide with task IDs (S, D, T, C) or each other: grep before adding one.
- Cross-spec: fold a later spec's change into the milestone where the shared piece first appears; mark the later bullet "already applied".
- Spec exception types follow the repository convention (`NotFoundException` for missing rows, `ArgumentError` only for wrong-kind input).
- Contract deviations found during implementation are recorded inline in the spec, marked by task.
- Accepted-but-unshipped ADR: amend in place plus one dated `## Notes` entry. Shipped ADRs are superseded by a new one; repoint the docs that cite the old one and fix its status line.
- Owner device checks: per-milestone DoD = coordinator emulator/simulator check. Anything needing owner phones or accounts goes into the release spec's owner-question list. Owner has no iPhone: iOS is a compile check plus "unverified on a real iPhone".
- Doc passes: write ARCHITECTURE/PRODUCT/TESTING blocks; leave DESIGN to Dario and ROADMAP/CHANGELOG to Carlo. In a shared worktree, skip files another agent edits.
- Review of Rita rounds: amend the decision text, list each fix in Notes; device-check questions go in Notes as a TODO, mirrored in the spec.

## Data model
- Settings are key/value rows, one per `AppSettings.toJson()` key; `fromJson` never throws. A new setting = new key, no migration. Numeric settings use preset lists (data).
- Built-in defaults: a row is "untouched" by content, never by `updatedAt`; hide/show/reset bump `updatedAt` for merge. Migrate only untouched rows.
- A value added to a strict persisted enum needs a schema bump; cosmetic enums store text with a fallback.
- Values that depend on another entity's config (grinder clicks) are validated with fixed limits only.
- Per-brew household constants (water) are brew-level columns, not inside `BrewValues`.
- To add a dimension to a list model, make the old model the degenerate case (grams-only plan = steps without times): lossless migration.
- Method fields: create applies `only(fields)`, update applies `only(fields ∪ stored present fields)`.
- 1:1 child rows that two devices can create use the parent id as PK (uuid + unique FK breaks merge).
- FK `SET NULL` changes child rows without bumping `updatedAt`: unlink explicitly in the repository; keep the FK as backstop.
- Drift: a new NOT NULL column gets its value from `columnTransformer`. FKs are off during migrations (enabled in `beforeOpen`). List-valued JSON converters use `List<Object?>`.
- Dates: date-only = `DateTime.utc(y,m,d)`, never `toLocal()`. An instant becomes a date-only value only via `calendarDateUtc(instant.toLocal())` in one named function.
- Derived values from an instant (opened date, R18 ADR-0055): stored optional + derived fallback at read beats stamping on the first event (no write side effect, follows deletes, never overwrites user input).
- Extra per-bag facts ride the one grouped stock query as more aggregates: no N+1, no second join. Correlated subquery for child-table sums (rows multiply on joins).
- Stats: live SQL aggregates over local-calendar edges computed in Dart and bound as UTC; never `localtime` in SQL.
- Recipes: `recipes.steps` replaces the older pour columns (ADR-0049).
- Removals without a brew (R17, ADR-0054) do not count as brews: the only formula is `LotStock.remainingGrams`. Rejected: a "fake brew" for non-brew events, and editing the bag weight.

## Export, import and sync
- Export format is the contract: a new persisted field appears in export and import in the same change (AGENTS rule 4). Device-local state (`backup_state.json`) is the one exception (ADR-0021).
- Deterministic writer: fixed key order, rows by PK, injected clock, one row per line.
- Guard registries with tests: every drift table in `exportTables`; FK map vs `PRAGMA foreign_key_list`; `exportSteps` keys = 1..v-1.
- Merge upserts (`ON CONFLICT DO UPDATE`), never `INSERT OR REPLACE` (REPLACE fires ON DELETE CASCADE). Ties keep the device; `updatedAt` compared at ms.
- Import: isolate read -> `exportSteps` -> normalize -> check -> one transaction with `PRAGMA defer_foreign_keys`. Refuse the whole file on error.
- Bare `data.json` merge keeps device photo columns for winning rows; prefer device data when a file lacks a field.
- Undo of an import swaps (snapshot current first) and re-holds any backup it had lifted.
- Sync: one generic table + content baselines + deterministic local ids (`<sourceId>:<target>:<recordId>`); ids free of `/`. Sync removal keeps a tombstone while the source holds records. Reshaping a synced table migrates `sync_records` baselines through one function.
- Dataset records reuse export JSON field names and the import path (one vocabulary, one validator).

## Native and platform
- Device-local state (grants, last backup) lives in a file, not the DB (DB writes trigger backups and exports).
- Own channels instead of plugins for native steps (`coffee_diary/files`, `photos`, `timer_cues`, `google_auth`, `reminders`): measure size deltas first (scratch app + `aapt2`/`unzip -lv`).
- Rejected: `flutter_local_notifications`, `wakelock_plus`, `archive`, `image_picker`, `google_sign_in` (size, transitive packages, EXIF). ML Kit Latin accepted with a size budget.
- Flutter deep linking `go`es and drops the stack: keep `flutter_deeplinking_enabled=false`, route external links through our channel with `push`. Intent URLs cannot carry a data fragment: pass it as an extra.
- `--split-per-abi` adds 1000 × ABI to versionCode unless `force-version-code-ignoring-abi=true`. Read the plugin source instead of guessing.
- Release: GitHub Free + private repo has no environment secrets or protection rules; use repository secrets. Play personal accounts need a 12-tester/14-day closed test.
- Google OAuth "Testing" status expires non-profile grants after 7 days; `drive.file` is non-sensitive. Android OAuth clients match by package + SHA-1.
- `drive.file` sees every file the same OAuth client created: a name-based find then overwrite is a data-loss path. Guard at the write, not only in the UI.
- Drive v3: only Keep Forever revisions download directly; `revisions.list` order is unspecified; ≤100 unpinned revisions, ~30 days. Leaving a hold by overwrite: copy to "(previous)" first, then delete.
- Play Data safety: a user-chosen upload to the user's own cloud is not "collection" (Drive backup keeps "No data collected").
- Network: Dart `HttpClient` honours neither NSC cleartext/pins nor ATS: HTTPS-only and redirect rules belong in Dart.
- iOS share sheet "Save Image" needs `NSPhotoLibraryAddUsageDescription`; App Store icons need RGB (own PNG writer). Privacy manifest: audit Dart as well as Swift.
- Photos: normalise natively (1600 px, q85, no metadata); immutable `<documents>/photos/<uuid>.jpg`; janitor sweep over `photoColumns`.
- Web replicas (speed224.dev link page) and app decoders: shared vectors JSON run by both test runners, plus a differential fuzz; check URL prefixes (case, port, `..`, spaces).
- QR: `qr` + own painter, level H, ≤ 280 bytes (positional text 182 B; base64 JSON 272 B); decodes with a 30 % centre knockout.

## Measures and facts
- Bundled ML Kit Latin: the real app +13.37 MB (budget 14 MB). Record exact bytes when headroom is under 1 MB.
- `play-services-auth:22` adds ~66 KB to the arm64 release APK.
- Natural Earth 110m: all 47 origin keys exist as `ISO_A2_EH`; one hole (Lesotho) needs even-odd fill. Production rankings: USDA FAS + OWID FAOSTAT item 656 (2024), baked as data with source and year.
- Water standards cited: SCAA 2009 (TDS 150; hardness 68 as CaCO₃; alkalinity ≈ 40; pH 7). Heritage ranges unverified: not cited.
- Hit testing: `WorldMap.hitTest` plus the pure `originsMapHit`. `InteractiveViewer` does not clamp a programmatic value: clamp the translation.
- Print labels: 5×5 cm at 600 dpi = 1181 px (ADR-0051).

## Testing interface
- Test hooks that spec a fake (BrewClock, channel stub, file transfer) are listed in TESTING.md (owner Tommaso).
- State machines: define behaviour at clamps and after phase/config changes mid-run; "every output passes the repository check" is a tested invariant.
- Endless kit animations (marquee) break `pumpAndSettle`: say so in the spec's test notes; honour `MediaQuery.disableAnimations` and `TickerMode`.
- Decision prefix and ADR rules above; undo of an action with its own follow-up shows ONE SnackBar (`resolveDepletion`).

## Widgets (decisions only)
- Stock cards' compact bag rows have no menu; bag actions reach Stock through the coffee menu.
- Custom rows in the generic choice sheet: a `titleOf(option, selected)` builder, with `labelOf` as the search text. Chip kinds = new `StatusTone`s, not a new chip widget.

## Rules from R19 to R24 (folded 2026-12-31)
Next free ADR: 0064. Prefixes used since: BT, BL, RB, FH, MZ, DI, VW, GR.

Before writing a spec:
- Check `git branch --contains <sha>` and the branch log: HEAD can lag, and a parallel agent may have shipped part of it.
- Check OWNER_DECISIONS for a word's fixed meaning ("Percolazione" = drawdown, so the flow-through family is "A caduta").
- "Same x everywhere" rules: compute the widths at 360 dp first.
- Parallel split: one owner per shared doc and per moved folder.

Data model:
- Per-brew measurements that are never recipe values (TDS) are brew-level columns, not `BrewField`s.
- A 1→N relation is a link table for EVERY row (single = degenerate case), never a second shape or a "first" column. Generalise `_checkLinks` before adding a non-catalog link; a link of a link records link-table keys as merge winners.
- Drop an index on a removed column before `alterTable` (it re-creates old indexes from `sqlite_master`).
- One milestone = ONE migration and ONE export step; an unreleased schema takes further changes into the same step, with deterministic ids so DB and export agree. A new NOT NULL column is filled by the export step.
- Moving catalog kinds one level down: a flag on the kind (data), and keep the old getter as the union.
- "Each coffee counts its share" = exact grams and cost, share-weighted averages, whole counts. Priced only when every part is priced.
- A new text enum needs a "keep unknown on edit" field in the draft. A value stored in two fields (grind text + clicks) is written in both by the pure "apply".
- Derive per-entity tuning from existing columns before adding one. Ask what a column describes before a "clear on edit" rule; hidden data needs a way to be cleared.
- Synced rows are never updated once used: put facts in the dataset, not our tuning, and settle the record schema before first publication. Each sync schema bump moves the "newer schema is skipped" test in `sync_engine_test.dart`.

Rules engines, voice, timers:
- "General" rules = pure Dart + one const data file with a per-family default (ADR-0061). A bigger move needs a taste reading; time-only signals take the smallest step.
- Port prototypes as golden tables in the spec, deviations marked; tests never read the untracked `research/`. Golden timelines double as the test table.
- Voice: own channel, offline voices only, manifest `<queries>` TTS_SERVICE; spoken text comes from the same function as the screen. The coach has its own injectable one-shot `Timer`, a timeline of typed cues built once per plan, and says the time LEFT when it speaks; cues ≥ 1 s late are dropped.
- A `dart:async` Timer keeps firing in the Android background, a ticker does not: write the platform difference into the spec's owner list.
- Reminders reuse `coffee_diary/reminders` with an id prefix and one Dart tap dispatcher; due state is derived, never stored.
- When a step grows (1–2 → 6 clicks), re-read every text that counts clicks.
- A 3-2-1 countdown word is an ICU `select` over a String. `lib/core/brew` stays pure Dart (no meta import).

Layout:
- One FAB height = a `lift` on the one FAB location; buttons sharing a row with a field go INSIDE the bar.
- `InteractiveViewer`: infinite margin, translation clamped in the controller's `value` setter.

Doc passes:
- Grep the spec's names in `lib/`: reviews can replace a spec'd function. Record deviations as a numbered table (`Rnn-Dn`) at the end of the spec; unbuilt mockup parts are "pending owner decision", never dropped.
- Check cross-feature `ui/` imports with `grep -rn "import '../../[a-z]*/ui/" lib/features`; ARCHITECTURE lists the known debt. After moving shared code, grep ARCHITECTURE for the old path.
