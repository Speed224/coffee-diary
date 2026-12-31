# Sergio — Developer memory

Agent definition: [.claude/agents/sergio.md](../../.claude/agents/sergio.md).
Fold dated notes into rules at each release. Target ~60–80 lines; Carlo prunes it (pass 2026-12-05: merged by theme, R-diaries folded into rules).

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
- FormPage: no lazy ListView (off-screen validators skip); `helperText` for hints that must stay visible; keeps Save and Close keyboard above the open keyboard (R25).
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

## Rules from R19 to R25 (folded 2026-12-31)
Data:
- Migration tests that read rows through the latest data classes target `AppDatabase.latestSchemaVersion` and the latest generated schema, never a fixed old version (`beforeOpen` seeds with the latest columns).
- A step for a new version exists only after `make-migrations`: cut `fromNToM`, run build_runner and make-migrations, restore it. The whole upgrade runs in one transaction (`_upgradeSteps`): never open a step that must survive a later failure.
- A new NOT NULL column with a constant default needs no sync code, but export step N must set it (`fromJson` needs the key). A new FK into a synced target needs `SyncUse(...)` on it (guard `sync_targets_test`).
- Export links with non-catalog items: `_checkLinks` skips them; per-brew rules live in `_checkBlends`. A link of a link needs importer winners for link tables; the export step mirrors the DB step with the same deterministic ids (`<coffeeId>:origin`).
- Per-origin vs per-coffee catalog kinds is data (`CatalogKind.perOrigin`). Origin shares in SQL live in `originShareSql`, mirroring `originShares`.
- `+b.method_id` is also needed on the GROUP BY key once the query has `COUNT(DISTINCT ...)`, or SQLite leaves the `brews_brewed_at` range.
- Raw-SQL date binds go through `.toUtc()` (`_at`). "Now" providers: autoDispose + `nowProvider` + `dayTickProvider`, never `DateTime.now` in a StreamProvider. Years with data come from the DB (`watchYearsWithBrews`).
- `roundGrams` (0.1 g, `core/utils/numbers.dart`) is the one precision for logic and display; show bag grams with `formatFieldDecimal`, never `.round()`. Masses: one `formatMass` string.
- `if (a && x case final T y)`: the `case` binds the whole condition; use a helper. Reducing an `Iterable<num>` view of ints throws at runtime: `fold<double>`. A typed `typedef` for rows avoids `dynamic`.
- "Finer" is a direction, not a sign: dial arithmetic goes through `GrinderScale.reversed`, anything printed on a dial through `withDialText`.

Forms and UI:
- Unknown stored enum text (newer app) survives an untouched save through a "touched" flag (`keepBurrType`, `keepBrewStyle`).
- Rebuilding a value object (`StatsFilter(...)`) drops new fields silently: use `withX`.
- A shared sheet or row that needs one more thing gets a parameter or data field (`createErrorText`, `EntityRow.progress`), never a fork. `showPickSheet` searches only `labelOf`: put searchable text there.
- Setting `controller.text` never marks dirty: chip taps call `markDirty`. A form that reads its start once waits for every provider it derives from.
- `EmptyState` inside a `ListView` gets unbounded height: use a small Column. Two keyed siblings of one enum need distinct key prefixes. A `FormField` clears its error after `didChange` only with `autovalidateMode`.
- A card that ignores the Stats filters sits outside the "no brews after filters" early return.
- Map pan bounds live in `MapViewController.set value` via `mapClampTranslation`; `InteractiveViewer` needs an infinite `boundaryMargin` to zoom below cover.
- Read `context.l10n` before any await in code that may outlive the widget.

Native, timers and tests:
- Channel recipe: Dart interface + channel class (swallow Platform/MissingPlugin) + provider + fake in `test/helpers`; Swift files enter `project.pbxproj` by hand (4 places). Android TTS init is async: queue results, answer them in `onInit` and `release`, try/catch every callback; Swift delegates compare `=== self.synthesizer`.
- A notification service must keep the "seen" notify time per id: a "scheduled" map cannot tell delivered from never scheduled.
- Voice cues are a pure list built once per plan (`guideCues`); `GuideVoice` keeps `_said` plus one one-shot `Timer`, cancelled on idle, pause, stop and release.
- The timer tap guard swallows a `reset()` right after a tap: advance the fake clock. Give a shared test helper a parameter instead of overriding a provider twice.
- APK size delta: build the base commit in a `git worktree` and compare `unzip -l` entries.
- `export` does not import: a moved-out constant needs both in the original file. Deleting a pure function breaks its test file: say so in the hand-off.
