# Arturo — Architect memory

Agent definition: [.claude/agents/arturo.md](../../.claude/agents/arturo.md).
Append dated bullets. Keep it under ~100 lines; Carlo prunes it (pass 2026-12-04: merged by theme, milestone-by-milestone status dropped, it lives in ROADMAP and the specs).

## Workflow and numbering
- ADR numbers: the next free one is in `docs/adr/` (0055 used by R18; next 0056). Gaps (0029) are reserved by parallel runs: check before numbering.
- Decision-ID prefixes (spec rules: P, B, R, E, O, ST, SC, G, RL, Q, OF, GD, WA, WP, SY, GR, IM, DR) must not collide with task IDs (S, D, T, C) or with each other; grep before adding a prefix.
- Parallel Arturo instances split ADR ranges; check the index before writing.
- Cross-spec: fold a later spec's change into the milestone where the shared piece first appears; mark the later spec's bullet "already applied".
- Spec exception types follow the repository convention (`NotFoundException` for missing rows, `ArgumentError` only for wrong-kind input): check `repository_exceptions.dart` first.
- Contract deviations found during implementation are recorded inline in the spec (marked by task), not in a separate list.
- Accepted-but-unshipped ADR: amend in place plus one dated `## Notes` entry listing each fix. Shipped ADRs are superseded by a new one. When superseding, repoint the docs that cite the old ADR and fix its status line (0004 was left "Proposed").
- Owner device checks: per-milestone DoD = coordinator emulator/simulator check. Anything needing owner phones or accounts goes into the release spec's owner-question list. Owner has no iPhone: iOS is a compile check plus "unverified on a real iPhone" in the notes.
- Doc passes: check status lines of every ADR touched; write ARCHITECTURE/PRODUCT/TESTING blocks, leave DESIGN to Dario and ROADMAP/CHANGELOG to Carlo.
- In a shared worktree, skip files another agent is editing; `git add <file>` would stage their hunks.

## Data model
- Settings are key/value rows, one per `AppSettings.toJson()` key; `fromJson` never throws (defaults). New setting = new key, no migration. Numeric settings use preset lists (data).
- Handedness is physical (no RTL mirroring). Single source = `Handedness.alignment`.
- Built-in defaults: a row is "untouched" by content, never by `updatedAt`; hide/show/reset must bump `updatedAt` for merge. Migrate only untouched rows.
- Adding a value to a strict persisted enum needs a schema bump; cosmetic enums (icons) store text with fallback.
- Values that depend on another entity's config (grinder clicks) are validated with fixed limits only, never against the current config.
- Per-brew household constants (water) are brew-level columns, not inside `BrewValues` (a recipe pick overwrites values).
- To add a dimension to a list model, make the old model the degenerate case (a grams-only plan = steps without times): lossless migration, old UI keeps working.
- Method fields: create applies `only(fields)`, update applies `only(fields ∪ stored present fields)`: edits never drop data the user did not clear.
- 1:1 child rows that two devices can create use the parent id as PK (uuid + unique FK breaks merge).
- FK `SET NULL` changes child rows without bumping `updatedAt`: unlink explicitly in the repository, keep the FK as backstop.
- Drift: new NOT NULL column gets its value from `columnTransformer`. FKs are off during migrations (enabled in `beforeOpen`).
- drift 2.35 `@DataClassName('X', extending: Base)` shares an abstract base (const constructor) across tables: write list/reorder code once.
- drift list-valued JSON converters use JSON type `List<Object?>`, not `List<String>`.
- Dates: date-only = `DateTime.utc(y,m,d)`, never `toLocal()`. Decimal input = one separator via `parseDecimal`.
- Seeding "once" rows: `onCreate` + the migration step only (deterministic ids `<kind>:<key>` + `builtInTimestamp`); never the export step (a merge of an old file would resurrect deleted rows).
- Derived verdicts: per-measure ranges as data on an enum; a missing lab value is unknown, not zero.
- Ids in go_router paths must avoid `/`.
- `brews` marks: `totalTimeMs`, `bloomEndMs`, `pourMarksMs` (a list column, no marks table).
- Stats: live SQL aggregates over local-calendar edges computed in Dart and bound as UTC; never `localtime` in SQL; index `brews_brewed_at`.
- Coffee-level facts read from a label ride next to `BagFacts`, not as a `BagFact`.
- Recipes: `recipes.steps` replaces the older pour columns (ADR-0049).

## Export, import and sync
- Export format is the contract: a new persisted field appears in export and import in the same change (AGENTS rule 4). Device-local state (`backup_state.json`) is the one exception (ADR-0021).
- Deterministic writer: fixed key order, rows by PK, injected clock, one row per line; byte-identical round trip.
- Guard registries with tests: every drift table in `exportTables`, FK map vs `PRAGMA foreign_key_list`, `exportSteps` keys = 1..v-1.
- Merge upserts (`ON CONFLICT DO UPDATE`), never `INSERT OR REPLACE` (REPLACE fires ON DELETE CASCADE). Ties keep the device; `updatedAt` compared at ms.
- Import: isolate read -> `exportSteps` -> normalize -> check -> one transaction with `PRAGMA defer_foreign_keys`. Refuse the whole file on error. References resolve inside the file.
- Bare `data.json` (no photos) merge keeps device photo columns for winning rows; replace nulls them. Prefer keeping device data when a file lacks a field.
- Undo of an import swaps (snapshot current first). Undo re-holds any backup it had lifted.
- Sync: one generic table + content baselines + deterministic local ids (`<sourceId>:<target>:<recordId>`). Keep ids free of `/`.
- Dataset records reuse export JSON field names and the import path (one vocabulary, one validator).
- Reshaping a synced table: migrate `sync_records` baselines and add a sync upgrade hook, through one function.
- Sync removal: keep a tombstone (`removed`) while the source holds records.

## Native and platform
- Device-local "where the backup goes" state (grants, last backup) lives in a file, not the DB (DB writes trigger backups and exports).
- Android Auto Backup and device transfer must exclude `backup_state.json` (`fullBackupContent` + `dataExtractionRules`). iOS `isExcludedFromBackup` still open.
- Own channels instead of plugins when native code is needed for a neighbouring step (`coffee_diary/files`, `photos`, `timer_cues`, `google_auth`, `reminders`): measured size deltas first (scratch app + `aapt2`/`unzip -lv`).
- `flutter_local_notifications`, `wakelock_plus`, `archive`, `image_picker`, `google_sign_in`: rejected (size, transitive packages, EXIF). ML Kit (bundled Latin OCR, +13 MB arm64 release) accepted with a size budget.
- Flutter deep linking `go`es and drops the stack: for external links keep `flutter_deeplinking_enabled=false` and route through our channel with `push`. Intent URLs can't carry a data fragment: pass it as an extra. Never put a data URI on an intent that launches FlutterActivity.
- Exported `activity-alias` lets one trampoline serve an unexported shortcut and an exported App Link.
- Android Gradle: `--split-per-abi` adds 1000 × ABI to versionCode unless `force-version-code-ignoring-abi=true`. Read the plugin source under the SDK instead of guessing.
- Release: GitHub Free + private repo has no environment secrets or protection rules; use repository secrets. Play personal accounts need a 12-tester/14-day closed test.
- Google OAuth "Testing" status expires non-profile grants after 7 days; `drive.file` is non-sensitive (ask the owner about "In production"). Android OAuth clients match by package + SHA-1 (one per signing key).
- `drive.file` sees every file the same OAuth client created from any install: a name-based find then overwrite is a data-loss path. Guard at the write, not only in the UI.
- Drive v3: only Keep Forever revisions download directly; `revisions.list` order is unspecified; ≤100 unpinned revisions, ~30 days. Check the guide, not only the method page.
- Leaving a Drive hold by overwrite: copy to "(previous)" first, then delete (copy-then-delete).
- Play Data safety: a user-chosen upload to the user's own cloud is not "collection": Drive backup keeps "No data collected".
- Network: Dart `HttpClient` honours neither NSC cleartext/pins nor ATS. HTTPS-only and redirect rules belong in Dart; the NSC hardens only the Java stack.
- iOS share sheet "Save Image" needs `NSPhotoLibraryAddUsageDescription`; App Store icons need RGB (Flutter's `toByteData(png)` is RGBA): own PNG writer.
- Photos: normalise natively (1600 px, q85, no metadata); immutable `<documents>/photos/<uuid>.jpg`; janitor sweep over `photoColumns`.
- Privacy manifest: audit Dart as well as Swift for required-reason APIs.
- Web replicas (speed224.dev link page) and app decoders: shared vectors JSON run by both test runners, plus a differential fuzz; check URL prefixes (case, port, `..`, spaces).
- QR codes: `qr` + own painter, level H, ≤ 280 bytes for the link (positional text 182 B; base64 JSON 272 B); decodes with a 30 % centre knockout.

## Measures and facts
- Bundled ML Kit Latin on an empty app: arm64 split 15.0 → 28.0 MB; the real app +13.37 MB (budget 14 MB). Record exact bytes when headroom is under 1 MB.
- `play-services-auth:22` adds ~66 KB to the arm64 release APK.
- Natural Earth 110m: all 47 built-in origin keys exist as `ISO_A2_EH`; ~18 KB binary; one hole (Lesotho) needs even-odd fill; some centroids fall outside (anchor scanline fallback).
- Production rankings (origins): USDA FAS circular + OWID FAOSTAT item 656 (2024), baked as data with source and year.
- Water standards cited: SCAA 2009 (TDS 150; hardness 68 as CaCO₃; alkalinity ≈ 40; pH 7). Heritage ranges unverified: not cited.
- Hit testing: `WorldMap.hitTest` plus the pure `originsMapHit`; tests call what the UI calls.
- `InteractiveViewer` does not clamp a programmatic controller value: clamp the translation.

## Testing and quality (interface with Tommaso and Rita)
- Test hooks that spec a fake (BrewClock, channel stub, fake file transfer) are listed in TESTING.md, owned by Tommaso.
- State machines: define behaviour at clamps and after phase/config changes mid-run; state "every output passes the repository check" as a tested invariant.
- Review of Rita rounds: amend the decision text and list each fix in Notes; device-check questions go in Notes as a TODO, mirrored in the spec.

## 2026-12-04 (R17 remove grams)
- Stock usage = brews + `lot_withdrawals` (ADR-0054, v19); the only formula stays `LotStock.remainingGrams` (`takenGrams`). Sum a second child table with a correlated subquery, never a second join (rows multiply).
- Rejected "fake brew" for non-brew events: every brew reader (Diary, Stats, reminders, CSV, share) would need a filter. Rejected editing the bag weight: it changes price/kg and cost per cup and loses history.
- An action with its own Undo plus a depletion follow-up shows ONE SnackBar: `resolveDepletion(message:, undo:)`, never two snacks.
- Stock cards' compact bag rows have no menu; bag actions reach Stock through the coffee menu (with a bag choice), so ⋮ and long-press stay the same menu.
- Decision prefix RG used (R17).

## 2026-12-05 (R18 bag picker rows, opened date)
- "Stored optional + derived fallback at read" (ADR-0055) beats stamping a value on the first event: no write side effect, follows deletes, never overwrites what the user typed. Next ADR 0056; schema v20; prefix BP used.
- Extra per-bag facts ride the one grouped stock query as more aggregates (`min(brewedAt)` next to `sum`/`max`): picker data with no N+1 and no second join.
- An instant becomes a date-only value only through `calendarDateUtc(instant.toLocal())` in one named function; date-only columns themselves never see `toLocal()`.
- Custom rows in the generic choice sheet: add a `titleOf(option, selected)` builder and keep `labelOf` as the search text, instead of a second sheet. Visual chip kinds = new `StatusTone`s, not a new chip widget.
- Endless kit animations (marquee) break `pumpAndSettle`: say so in the spec's test notes, and honour `MediaQuery.disableAnimations` + `TickerMode`.
