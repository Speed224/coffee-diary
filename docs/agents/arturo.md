# Arturo — Architect memory

Agent definition: [.claude/agents/arturo.md](../../.claude/agents/arturo.md).
Append dated bullets. Target ~60–80 lines; Carlo prunes it (pass 2026-12-05: merged by theme; the R17/R18 diaries folded in).

## Workflow and numbering
- ADR numbers: the next free one is in `docs/adr/` (0055 used by R18; next 0056). Gaps (0029) are reserved by parallel runs: check before numbering.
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

## 2026-12-05 — R19 brew tools (spec r19, ADR-0056–0058; next free ADR 0059; decision prefix BT)
- Worktree HEAD can lag the commit the coordinator names: check `git branch --contains <sha>` and branch from that sha.
- Per-brew measurements that are never recipe values (TDS) are brew-level columns, not `BrewField`s; show them via
  one `BrewValuesFields.afterOf` hook keyed on an existing field, so visibility stays method data.
- Several features in one milestone share ONE migration and ONE export step; a new NOT NULL column needs the
  export step to fill its default (drift `fromJson` requires the key), as v15 `removed`.
- Reminder-like features reuse `coffee_diary/reminders` with an id prefix + optional channel id + one Dart tap
  dispatcher; due state is derived (no stored counter), notify at a fixed local hour, schedule only future instants.
- Text-to-speech: own channel, offline voices only (Android `isNetworkConnectionRequired` / `KEY_FEATURE_NOT_INSTALLED`),
  manifest `<queries>` TTS_SERVICE for API 30+; voice text comes from the same function as the on-screen text.

## 2026-12-05 — R19 docs pass
- Review rounds can silently replace a spec'd function (`availableReviewYears` → `watchYearsWithBrews`): grep the
  spec's names in `lib/` before the doc pass and strike outdated implementation notes, pointing to the deviation.
- Record round deviations as a numbered table (`R19-Dn`) at the end of the spec, with file paths; unimplemented
  mockup parts go there as "pending owner decision", never silently dropped.
- The "no cross-feature `ui/` import" rule had drifted (5 imports into `stats/ui` and `brew/ui`): ARCHITECTURE now
  lists them as debt; check with `grep -rn "import '../../[a-z]*/ui/" lib/features` in every doc pass.
- One display rule per unit format (`formatMass`) beats per-screen kg/g choices; name it in ARCHITECTURE rules.

## 2026-12-08 — R20 blends + live ratio (spec r20, ADR-0059; next free ADR 0060; decision prefix BL)
- A 1→N relation (brew → bags) is a link table for EVERY row (single = degenerate case, grams = dose), never a second
  shape or a denormalised "first" column; the existing "link rows follow their parent" merge path covers it.
- Drift `alterTable` re-creates the table's old indexes from `sqlite_master`: drop an index on a removed column first.
- `_checkLinks` assumed every link item is a catalog item: generalise registry checks before adding a non-catalog link.
- "Each coffee counts its share" = exact grams/cost and share-weighted averages; counts stay whole (plural strings
  take ints, a 10 % part would round to 0). Priced only when every part is priced: never half-count a cost.
- Check `git log` on the branch before specifying: a parallel agent had already shipped the ratio pill (226a9a1).
- (R20 part 2, ADR-0060; next free ADR 0061; prefix RB) Unreleased schema: fold a second change into the same vN step
  and export step (deterministic ids like `<coffeeId>:origin` so the DB step and `exportSteps` agree).
- Moving catalog kinds one level down: a `perOrigin` flag on `CatalogKind` (data) + keep `CoffeeView.items` as the union,
  so most readers do not change. A link of a link needs the merge to record link-table keys as winners.

## 2026-12-10 — R21 one FAB height + map zoom (spec r21, no ADR; next free ADR still 0061; prefixes FH, MZ)
- One FAB height across pages = a `lift` on the one FAB location (`Sizes.navBar`, pinned in the theme), valid because
  every pushed route is top-level above the shell; buttons that share a row with a field go INSIDE the bar, not FABs.
- Before specifying a "same x everywhere" rule, compute the widths at 360 dp: the centred 40/60 anchor left a ~90 dp
  search field, so Stock's centred modes use the side's edge (flagged to the owner).
- `InteractiveViewer` with a finite `boundaryMargin` refuses any scale under viewport/boundary (`_matrixScale`): to zoom
  out below cover, use an infinite margin and clamp the translation per axis in a `TransformationController.value` setter.
- Parallel split rule: give one developer every shared doc (DESIGN.md, map line included) to avoid same-file edits.

## 2026-12-19 — R22 suggestions / dial-in (spec r22, ADR-0061; schema v23; next free ADR 0062; prefix DI)
- A rules engine that must be "general" = pure Dart rules + one const data file keyed by `BuiltInMethod` with a
  per-family default; a nullable text-enum column (`brewStyle`) lets custom/synced methods opt in. Rejected: rules as
  a sync dataset (offline first), user-editable numbers (owner: no magic numbers).
- Port a research prototype as a golden table in the spec (inputs + expected outputs), with every deviation marked:
  tests must never read the untracked `research/` files.
- Before reusing a word, check OWNER_DECISIONS for its fixed meaning: "Percolazione" = drawdown, so the flow-through
  family is "A caduta" in Italian.
- Derive per-entity tuning from existing columns before adding one (grind taste step from `clickStep` + range).
- Moving a feature's `ui/charts` into `core/ui/charts` when a second feature needs it pays the cross-feature import
  debt at once; give the move (and its import fixes) to Dario so no file has two owners.

## 2026-12-20 — R22 review follow-up (spec r22 §13; no ADR)
- A data-driven "bigger move" (personal slope) needs a taste reading to justify it; time-only signals move the
  smallest worthwhile step. Write such guards into the spec with a golden case (r22 case 17), not just prose.
- When a value lives in two fields (grind text + clicks), the pure "apply" function must write both, or the form
  shows two truths.
- Text enums with fallback need a "keep unknown on edit" field in the draft (`MethodDraft.keepBrewStyle`), like
  `burrType`: put that in the spec of every new text-enum column.
- After moving shared code (charts → core/ui/charts), grep ARCHITECTURE for the old path: layout, debt list and
  rules all named it.

## 2026-12-20 — R23 voice waits (spec r23, ADR-0062 supersedes ADR-0056 §5; next free ADR 0063; prefix VW)
- A countdown needs utterances at times the timer fires no event: give the coach its own injectable one-shot
  `Timer` to the next cue (rescheduled on every update) instead of new `TimerEvent`s or a per-frame ticker.
- Build the voice timeline once per plan as unshifted typed cues (say / count); Next step shifts all pending cues
  alike, so an index counter (`said`) stays valid and nothing repeats after pause/resume.
- Generality = rules on step kinds and times only: points are group starts + water ends + Start; a wait needs "no
  water open at p" (else Start or a pour start would announce a wait while pouring) and a next point that is a step.
- Say the time LEFT at speak time (not the planned gap) and drop wait/count of cues >= 1 s late: skips and
  catch-up stay correct without special cases.
- Write golden timelines (A–E) into the spec with the exact cue list; they double as the test table.
- (R23 docs pass) Spec ARB formats must match what intl accepts for the chosen type: a word-per-number countdown is a
  `select` over a String ('3'), not a plural over an int; check the generated arb before the doc pass.
- `lib/core/brew` stays pure Dart: no `@immutable`/meta import in specs for core/brew types.
- A `dart:async` Timer (unlike a ticker) keeps firing in the Android background: write the platform difference
  (iOS suspends → late-cue rule) into the spec's owner list whenever a feature leaves the widget tick.

## 2026-12-25 — R24 ready-made grinders (spec r24, ADR-0063; schema v24; next free ADR 0064; prefix GR)
- Synced rows are released once used and never updated: put facts (µm per click) in the dataset, not our tuning
  (a taste step), and settle the record schema before the first publication of a dataset.
- Ask what a column describes before writing a "clear on edit" rule: calibration belongs to one click, so a new range
  keeps it and a new step clears it. Invisible data also needs some way for the user to clear it.
- When a "step" grows from 1–2 to 6 clicks, re-read every text that counts clicks: the "1–2 clicks" fallback and a
  per-click slope rounded to whole seconds were both wrong. Say the effect of the suggested move instead.
- Replace a `label` string parameter by the entity when a second fact of the same entity is needed.
- Every sync schema bump also moves the "newer schema is skipped" test in `sync_engine_test.dart` by one.
