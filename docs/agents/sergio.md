# Sergio — Developer memory

Agent definition: [.claude/agents/sergio.md](../../.claude/agents/sergio.md).
Append dated bullets. Target ~60–80 lines; Carlo prunes it (pass 2026-12-05: merged by theme, R-diaries folded into rules).

## Model
- Running on Sonnet. Escalate to Opus after 2 quality rejections by Rita in a milestone (none recorded yet).

## Shell, git and tooling
- The sandbox refuses heredocs and compound commands mixing git, flutter or python: write scripts with Write into the scratchpad, or use Edit. Scratchpad names are prefixed `sergio-`.
- macOS `sed -i` needs `''`; BSD sed has no `\b`. Multi-line edits: python or perl. `open(dst,'w')` truncates before reading when src == dst.
- Shared checkout: never `git stash`, bare `git commit`, `dart format lib` or `pkill`. Commit with explicit paths or a temporary index; format only own paths.
- Fresh worktree: `build_runner build -d` and `flutter gen-l10n` before analyze; rerun gen-l10n after the last ARB edit.
- `flutter test`: wrap in `timeout`, `--timeout 60s`, scratch log; never pipe into tail. Teardown hang ("Cannot close sink"): kill only your own `flutter_tester` PID. One `flutter test` per worktree. Full run ~1 min; background the five dirs over 120 s.
- `flutter build apk --debug` first run ~6 min; a stale GeneratedPluginRegistrant usually passes on rerun.
- Native checks: `aapt2 dump` on a `--release` APK (debug keeps INTERNET); `apksigner verify --print-certs`; `adb` at `~/Library/Android/sdk/platform-tools/adb` always with `-s <serial>`.
- Native files enter `ios/Runner.xcodeproj/project.pbxproj` by hand (unused id prefix, `plutil -lint`).

## Schema and migrations (drift)
- Bump checklist: `latestSchemaVersion`, `fromNToM` + `exportSteps[N]`, `build_runner`, `dart run drift_dev make-migrations` (as CI only). If onUpgrade does not compile, cut it, regenerate, restore.
- Test constants to update: writer `"schemaVersion"`, migration_test aliases, `newerVersion`, serializer key sets, `everything()`, export fixture and loop, the schemaVersion test. Add `migration_vN_vN+1_test` with raw old rows.
- Nullable date-only column: column + addColumn + `dateOnlyColumns` + `exportSteps[N-1]: _same` + `vN.json` fixture (older one plus a row of the new shape).
- New export table: registry entry (parents first), `exportReferences`, `exportSteps[N-1]: _same`, previous-version fixture, a line in `everything()`, and a `columnNormalizers` entry when the repository normalises.
- Table rebuild: `TableMigration(columnTransformer:)`. A NOT NULL column with a default still forces the data class constructor: grep `Foo(` in tests. Dropping a column: `m.dropColumn`, no rebuild.
- Seed-once rows: `onCreate` + the migration step only (never `beforeOpen`, never the export step).
- A type used by a column converter must be imported by `app_database.dart` itself.
- Parallel branch owns the next version: write against a placeholder step; after merge take theirs for generated files and restore your step under its real number.
- Dates are ISO-8601 text (ADR-0007): raw inserts write UTC `toIso8601String()`; `DateTime.parse('2026-02-21')` is local, so force UTC for zone-less imports.
- sqlite3 variable count must equal the highest `?N`. `customUpdate(..., updateKind: UpdateKind.insert)` returns the row count. `CREATE TRIGGER ... RAISE(ABORT)` forces a mid-transaction failure in tests.
- drift data classes compare Set/List by identity: compare fields separately.

## Data model and settings
- Repositories: validating methods `async` (so `throwsA` sees the Future). One not-found type (`NotFoundException`). Flag every spec deviation in the hand-off.
- Numeric input: upper bound, reject non-finite (`double.tryParse` of 309+ digits is Infinity; `.round()` throws).
- Text limits count graphemes: `.characters.length`, never `.length`. Save paths catch `ArgumentError` too, not only `Exception`.
- Derived values from two sources re-run on both. "Fill only while blank" remembers what the form loaded (`_loaded`).
- New `AppSettings` field: constructor default, `_boolOf`, copyWith, toJson, ==, hashCode, `nonDefaultSettings` (test/helpers/transfer.dart), old-backup test. A setting whose meaning changes is migrated in `normalizeSettings`.
- Optional JSON keys left out when null keep old files readable. A delete refusal needing data throws a subclass carrying it (`CoffeeInUseException(brewCount)`). go_router ids avoid `/`.
- Equal-value rules use `foldForSearch`; stored labels stay as typed.
- Synced reference data: one table + content baselines (`SyncContentEquality`, absent key = absent value) + deterministic local ids. Keep a tombstone while the source holds records.
- Stock: usage = brews + `lot_withdrawals`; a child-table sum goes in a correlated `subqueryExpression(selectOnly(...))`, never a second join.
- Widget units come from `unitGramsDecimal` / `unitGramsSuffix`, never a literal.

## Backup, files and Drive
- Backup pause (ADR-0041): only the confirmed user action lifts a safety pause; imports and their undo never do. A hold lifted by import needs Undo to re-hold. Strict save: `pause()` chains a throwing `_store.save`; check the flag at each loop iteration.
- Undo is a swap (snapshot current first). Helpers that clear state must not clear history.
- Services: catch `Exception` only; clear `running` in `finally`. A stream of state uses a controller that subscribes in `onListen`.
- Writes never overwrite. Byte-identical round trips need deterministic writers (fixed key order, rows by PK, injected clock).
- Downloads: `followRedirects=false`, `<to>.part` then rename. A stalled body: make the source stream fail (`Stream.timeout(onTimeout: addError)`), never `await sink.close()` after `addStream(...).timeout`.
- Drive (ADR-0037/0053): one `_withToken(at, run)` wrapper for every call. `put()` never PATCHes a same-named file the ref did not know. Only Keep Forever revisions download directly; else pin -> download -> unpin (unpin in `finally` if the pin succeeded).
- Shared helpers live where the flow lives: `importPlan(context, ref, plan)` serves picker, guard and Drive list; `driveFailureText` maps failures; the guard is `backup_guard.dart` (temp dir `backup-restore/`, kept until the import ends).
- Folder guard: a neutral interface (`FoundBackup`) for Drive-only types; per-location texts from one function, never a bool in the widget. Native detection fails closed (unknown metadata = a backup; 0 bytes = empty only on local storage).
- `backup_state.json` is excluded from Android Auto Backup (`backup_rules.xml`, `data_extraction_rules.xml`). iOS `isExcludedFromBackup` still open.
- Native: validate `dir` on both platforms; encode in the background; require READ+WRITE persistable grants; delete temp copies. Channel results reply on the main thread (iOS). Android `MainActivity` is the one `onActivityResult` dispatcher.
- Launch: ignore the launch extra on recreate (`savedInstanceState != null`) and `FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY`; always `setIntent` with the cleaned intent. Static shortcuts start NEW_TASK|CLEAR_TASK: handle warm and cold paths.
- One no-UI trampoline serves shortcut and App Link (exported `activity-alias`), forwards with fixed flags, no data URI. `flutter_deeplinking_enabled=false`.
- Links: slice the raw string after the first `#`; the decoder never throws. Channel value `{action, link}` on Android, a plain string on iOS. iOS scene apps take quick actions via `FlutterSceneLifeCycleDelegate`.
- Release manifest: `tools:node="remove"` on INTERNET in main. ML Kit's `datatransport` pulls INTERNET and ACCESS_NETWORK_STATE; the CI gate checks permissions, not components. R8 keep rules in `proguard-rules.pro`; test on a `--release` APK. Every release-safety invariant in Android XML gets a static Dart test.
- Network: one allowed file per client (guard test); HTTPS-only and redirects in Dart (`HttpClient` ignores NSC and ATS). TLS tests use a loopback `HttpServer`, without `TestWidgetsFlutterBinding`.
- Own MethodChannel over `flutter_local_notifications` (ADR-0014 precedent). Sync and import: `catch` at the top of a user action with a generic "failed, nothing changed" message.

## Widgets and forms
- FormPage: no lazy ListView (off-screen validators skip); `helperText` for hints that must stay visible; hides Save while `viewInsets.bottom > 0`.
- First tap only ends editing (`FirstTapEndsEditing`). Material Slider acts at tap-down (100 ms). Test with `startGesture` + `pump(150 ms)` + `up`.
- Controllers that need `Localizations.localeOf`: create in `didChangeDependencies` (`??=`). `late final` controllers: init in `initState`. Controller listeners fire on focus: never mark dirty from them. Two-way derived fields: one `_writing` guard.
- Numeric controllers prefill with `NumberFormat('0.00', locale)`; `NumberFormat('0')` rounds halves away from zero.
- Icon-only buttons: `IconActionButton(tonal:)`, `IconFab`, `AddFab`, `FloatingActionScaffold`. `find.byTooltip` finds Tooltip: use `find.ancestor`.
- Bottom bars: `SafeBottom` / `showSafeSheet`, never raw `showModalBottomSheet`. Every Align/Center in a bottomNavigationBar needs `heightFactor`. A widget in a Scaffold slot reads the slot's MediaQuery.
- Handed nav: `Directionality(ltr)` around NavigationBar; physical order via `HandedActionPair` / `HandedButtonBar`.
- Lists: many sections = ONE `SliverList.builder`. Lazy children need `scrollUntilVisible`. Keyed children moved into one Column become siblings: duplicate keys.
- Reorder: `SliverReorderableList.onReorderItem`; `ReorderHandle` gives Move up/down semantics. Shared list in `core/ui/reorder_list.dart`.
- Dialogs that close themselves push their own `DialogRoute` and `removeRoute` it. Route params are validated against rows; routes needing `extra` use `redirect`.
- SnackBars: `snackOn` only. Errors are dialogs, never SnackBars behind sheets. An action with its own Undo plus a depletion follow-up: `resolveDepletion(message:, undo:)`, one SnackBar.
- Empty states caused by filters say so and offer "Clear filters". Sheet cap 85% maxHeight; test 40 options at 360x640.
- A shared kit padding change moves every height budget: run the full suite. Side-edge margin is `Spacing.edgeSafe` in `HandedActionArea`, never per screen.

## Text and l10n
- ARB edits by script: `json`, `indent=2, ensure_ascii=False`; EN and IT key sets identical; remove keys with their last use.
- Same word, different meaning per screen: new key. Audit untranslated words (IT equal to EN). ICU `select` needs `other{}`; typographic apostrophes ’.
- Italian: the UI says "estrazione", not "preparazione"; the owner's word wins ("Blooming"); "emoji" is feminine. Degree sign: labels print `º` too.
- CSV and UI header labels match in both locales (audit `csvColumn`). Store copy: no third-party brand names.

## Tests
- `pumpAndSettle` never returns while a timer ticks, a spinner spins, or real I/O runs: use `pump(Duration)`, `untilTrue`, `untilIdle`. A looping marquee: `pumpWidget(testApp(...))` + `pump(duration)`; assert the row's `animate` flag, since `hasRunningAnimations` stays true at rest.
- Override a provider once per rig (`testOverrides` / `pumpCoffeeDiary`). Override `worldMapProvider` in widget tests.
- `find.bySemanticsLabel` misses `CustomPainter.semanticsBuilder` nodes: walk `tester.getSemantics`. Merged labels (PickerField): `contains`.
- Layout checks load Roboto (`test/helpers/real_font.dart`); Ahem is ~1 em per glyph.
- `tester.tap` holds 0 ms; Slider needs `startGesture` + `pump(150 ms)`. Tap guards run on the fake clock: advance it first.
- Real decodable PNG (zlib), not magic bytes. `Image.file` errors resolve only in real async time: use `file: null`.
- Mutation-check each new test on old code; a reverted lib can hang: `timeout 100`. Export fixtures from old versions run every export step: build from the newest first.
- Suite: full ~1 min; 1061 tests in rc.18.

## Maths, parsers and algorithms
- Parser tuning is data (`label_keywords.dart`). Fuzzy matching only from 6 letters. OCR: multi-letter confusions (`rn`, `vv`, `cl`) before single swaps; a lone `c` after a number is a unit.
- `num.clamp(lo, hi)` throws when lo > hi. `map.h * (frame / map.h)` can round under frame: `math.min<double>`.
- `ref.read(autoDisposeProvider.future)` can dispose while loading: hold `ref.listenManual`. Riverpod cycles assert even for lazy reads: invert the dependency.
- Stats SQL: `+b.method_id` keeps the range on `brews_brewed_at`; dates are ISO text. Charts: integer axes use an even max.
- Timers: elapsed = max(monotonic, wall).

## Repo facts
- ADR numbers: next free in `docs/adr/`; accepted spec ids stay as written. Owner decisions live in `docs/OWNER_DECISIONS.md`.
- Android/iOS build gates run only when native code or config changed (AGENTS speed rules).

## 2026-12-05 (R19 step 1)
- Old migration tests that read rows through the latest data classes must call `migrateAndValidate(db, AppDatabase.latestSchemaVersion)`; a fixed old target breaks on the next added column (`Null check` in `$XTable.map`).
- A new table with an FK into a synced target forces `SyncUse(...)` on that target (guard `sync_targets_test`); a new NOT NULL column forces `favorite:`-style args in every `Coffee(...)` constructor in tests.
- `sed -i` failing in an `&&` chain silently skips the rest (including heredocs that create files): check the file exists before analyzing.
- Parallel agent in the same checkout: format only own paths (`dart format lib/core` touched Dario's files); another agent's in-progress `brew_timeline.dart` broke `brew_guided_flow_test` during my run.
- A typed `typedef` for record rows avoids `dynamic` from `map[k] ?? const []` (avoid_dynamic_calls).

## 2026-12-05 (R19 step 3)
- A shared sheet that needs a custom inline error gets a parameter (`showChoiceSheet.createErrorText`), not a fork; `onCreate` throwing an `Exception` is the validation channel.
- Filters built by constructing a new value object (`StatsFilter(...)` in the sheet's `set`) silently drop new fields: pass every field through or use `withX`. Boolean `with` setters use a named `{required bool on}` (avoid_positional_boolean_parameters).
- An unknown stored enum text (newer app) is kept via a "touched" flag in the form: untouched save passes `keepBurrType`, any chip tap clears it.
- Stats tests for bags bought need `purchaseDate` inside the range (fixture lots default to `createdAt` outside it).
- Running several test dirs in one `flutter test` call can exceed the 120 s tool limit; run by area with `timeout 115`.

## 2026-12-05 (R19 step 4)
- `showPickSheet` shows `labelOf` as the tile title and searches only it: put the date in the label (search by day), the rest in `subtitleOf`.
- Brew rows differ in more than the edited value (changing a dose also changes the ratio row): widget tests count tinted rows accordingly.
- A form started from another record is "not dirty" simply by not calling `markDirty` and seeding controllers/`_grinderId` from the copied values; programmatic `controller.text =` never marks dirty, so chip taps must call `markDirty`.
- macOS `sed -i` needs `-i ''`; use python for multi-line edits. `dart format lib` can touch other agents' files: format own folders only.
- New ARB keys added without asking (no way to ask mid-run): `brewAgainCopied`, `brewCompareOnlyDifferences`, `brewCompareNoDifferences`; mention in the hand-off.

## 2026-12-05 (R19 step 5)
- A new element above a fixed-height layout (the pour labels on the guided screen) can push the "as many cards as fit" counts down in the small phone test view: relax the count, state why, never the layout.
- Platform channel recipe: Dart `Speech` interface + `ChannelSpeech` (swallow Platform/MissingPlugin) + provider + `FakeSpeech` in `test/helpers`; new Swift files must be added by hand to `project.pbxproj` (4 places); Kotlin compiles with `flutter build apk --release` too.
- Android `TextToSpeech` init is async: queue the `prepare` results and answer them in `onInit`; `release` must answer the waiting ones or Dart hangs.
- APK delta: build the base commit in a `git worktree` (copy `android/local.properties`, run `pub get` + build_runner) so both builds are unaffected by edits; compare `unzip -l` entries, zip alignment hides small deltas.
- Timer tap guard (`acceptsTap`) swallows a `reset()` right after a tap: advance the fake clock in tests.

## 2026-12-05 (R19 step 6)
- A notification service that must clear a delivered notification when an item is done needs the "seen" notify time per id (and a cancel before scheduling when nothing is pending); a plain "scheduled" map cannot tell delivered from never-scheduled.
- Two keyed siblings of one enum need distinct key prefixes (`ValueKey('amount-${k.name}')`), or the Column asserts on duplicate keys; a `FormField` needs `autovalidateMode` to clear its error after `didChange`.
- Test overrides cannot be duplicated in one container: give the shared helper (`openStats(now:)`) a parameter instead of overriding again.
- Rounding kg to 0.1 shows 18 g as "0": test fixtures for kg lines use grams in the kilos.
- Moved `formatMass` to `core/utils/mass_format.dart` (also used by the maintenance list); `lib/core/l10n/generated` is untracked, `flutter pub get` regenerates it after ARB edits.

## 2026-12-05 (R19 mockup alignment)
- A row that needs a widget between title and subtitle gets a data field on `EntityRow` (`progress`, `progressColor`) rendered by the shared `SlimProgressBar`, never a forked list; the bar is `ExcludeSemantics` because the subtitle says it in words.
- Year lists "from first to last" create gap years: ask the DB which years have brews (`watchYearsWithBrews`), not a computed range.
- Values with a unit that changes (kg vs g) must be one pre-formatted string (`formatMass`) with a unit-free caption, not a "kg" baked into the l10n string.
- A card that ignores Stats filters must also sit outside the "no brews after filters" early return in `_StatsBody`.
- Fixed-size share card: adding one line overflowed by 2 px; shrink a tile, never let it scroll or scale text.

## 2026-12-05 (R19 review findings)
- "Now"-derived providers: autoDispose + `nowProvider` + `dayTickProvider` (resume and next local midnight); never `DateTime.now` inside a StreamProvider.
- Date range binds in raw SQL always go through `.toUtc()` (`_at`); never `Variable.withDateTime(DateTime(...))`.
- Native init callbacks (Kotlin TTS): try/catch, capture the instance, never leave a queued `Result`; Swift delegates compare `=== self.synthesizer`.
- Read `context.l10n` before any await in code that may outlive the widget; split big files with pure moves (`brew_form` is still 452 lines: next cut is the build children and timer setup).
- Review follow-up: `export` does not import; a moved-out constant needs both `import` and `export` in the original file.

## 2026-12-08 (R20 ratio pill)
- Live ratio is a `RatioPill` (core/ui) right under the Dose + ratio-basis `FieldPair` in `BrewValuesFields`; with no pair it falls back to the pill at the end. `afterOf` hooks for paired fields render after the pill.

## 2026-12-08 (R20 steps 1 and 3)
- Link table of a brew (`brew_lots`): fixtures insert the part next to the brew (`Fixtures.brew(..., parts:)`); raw-SQL helpers (`stats_bulk`) need their own `INSERT INTO brew_lots`. Old-version migration tests that read through latest data classes now check `brewLots` instead of `brews.lotId` (covers `from21To22` end to end).
- `+b.method_id` is also needed on the GROUP BY key of the method group once the query has `COUNT(DISTINCT ...)`: otherwise SQLite scans `brews_method` instead of the `brews_brewed_at` range (query-plan test catches it).
- Export of a link table with non-catalog items: `_checkLinks` skips links whose item table is not `catalogItems`; per-brew rules (positions, sum = dose) live in `_checkBlends`. A v9 fixture with a bad `brews.lotId` now fails as `brewLots` / `brewId|lotId`.
- Interim brew form (before step 4): keeps the stored parts when untouched (a blend is not collapsed by an edit), picking a bag makes it a single part.

## 2026-12-08 (R20 part 2: origins, species)
- Per-origin vs per-coffee catalog kinds is data (`CatalogKind.perOrigin`, `originKinds`); the repository, export registry (`ExportLink.onlyKinds`) and stats SQL all read it, no kind branches.
- A link of a link (origin items -> origin -> coffee) needs importer winners recorded for link tables, and `exportSteps[21]` must mirror the DB step with the deterministic origin id `<coffeeId>:origin`.
- Test fixtures: `Fixtures.link` routes per-origin kinds to the coffee's first origin (made on demand); `linksOf` returns the union. Reuse them instead of writing coffeeCatalogItems rows by hand.
- Stats SQL for origin shares lives in one const (`originShareSql`) mirroring `originShares`; brew-blend shares multiply with it (RB14).
- On macOS use python for multi-line edits; `sed -i` needs an empty-string suffix. Run the full suite in the background (it exceeds the 10-minute tool timeout).

## 2026-12-09 (bag remaining decimals)
- Display and logic must share one precision: `roundGrams` (0.1 g) now lives only in `core/utils/numbers.dart`; `LotStock.remainingGrams` (and so `LotsRepository.remainingGrams`, depletion, brew defaults) already use it, so only the display needed fixing.
- `stockRemaining`'s `remaining` is a String formatted with `formatFieldDecimal(locale, grams)` ("0,4", "12", no ",0"); never `.round()` a bag's grams for display.

## 2026-12-10 (filters in the app bar)
- Filter/sort controls are always app bar actions (sort `swap_vert` first, then filter `tune`); `FilterButton` has no floating variant and `Sizes.smallFabClearance` is gone. Lists without a FAB end with `Spacing.m`.

## 2026-12-10 (R21 B map zoom)
- Pan bounds live in `MapViewController.set value` via `mapClampTranslation` (per axis, centres when smaller), so gestures and buttons share them; `InteractiveViewer` needs `boundaryMargin: EdgeInsets.all(double.infinity)` to allow scale below the covering one.
- Zoom buttons: `Positioned(left/right 0, bottom 0)` + `HandedAlign` puts them at the side's edge in centred modes too; `mapNextZoom` steps min/1/2/4/8.

## 2026-12-19 (R22 steps 1-3: data, export, engine)
- A new `brew_methods` column breaks every migration test pinned to an old target (`newVersion: 13`, `migrateAndValidate(db, 20..22)`): `beforeOpen` seeds built-ins with the latest columns. Pin to `AppDatabase.latestSchemaVersion` and the latest generated schema (`v23.DatabaseAtV23`); reads of dropped columns (`brews.lotId`, process links) then go through `brewLots` / `coffeeOriginItems`.
- `export_migrations` step on rows: a `if (... && x case final T y)` mixes precedence (the `case` binds the whole condition); use a small helper function instead.
- `package:characters` is not a direct dependency: enum-text length checks use plain `.length` like `checkGrinderBurrs`.
- Engine API as the spec; `tuningOf(BrewMethod, BrewStyle)` lives in `dial_in.dart` (config stays free of drift types, pure `tuningForKey` there); `dial_in.dart` re-exports the config. `List<int>.reduce((a, b) => a + b)` through `Iterable<num>` throws at runtime: use `fold<double>`.
- Generic nullable-text normalizer already blanks `brewStyle` / `quickTaste`; no `columnNormalizers` entry needed.

## 2026-12-19 (R22 step 4: UI)
- An `EmptyState` (LayoutBuilder + scroll) inside a `ListView` gets unbounded height: inline a small Column there instead.
- A form that "reads once" (BrewForm) must wait for every provider its start values derive from (suggestion page + flavour keys) before it is built.
- Moving an app-bar icon into the menu breaks tests that tap its tooltip: open `Icons.more_vert` then `tapText`.

## 2026-12-20 (R23 voice waits)
- Voice cues are a pure list (`guideCues`) built once per plan; `GuideVoice` keeps `_said` plus one one-shot `Timer` (injectable `schedule`), cancelled on idle/pause/stop/release. Golden A (16 cues) verified by a throwaway test.
- `guideSayCount` is generated with a String parameter (`l10n.guideSayCount('3')`), not int as in the spec.
- A named constructor parameter cannot be private: a test-injected callback is a public final field (`prefer_initializing_formals`).
- Deleting a pure function breaks its old test file; the tester owns the rewrite, so say so in the hand-off.

## 2026-12-25 (R24)
- A migration step for a new version exists only after `make-migrations`: cut `fromNToM`, run build_runner and make-migrations, restore it.
- A new NOT NULL column with a constant default needs no sync code (`buildSyncRow` and `SyncContentEquality` fill the default), but export step N must set it: `fromJson` needs the key.
- "Finer" is a direction, not a sign: dial arithmetic goes through `GrinderScale.reversed`; anything printed on a dial goes through `withDialText`.
