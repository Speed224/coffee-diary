# Sergio — Developer memory

Agent definition: [.claude/agents/sergio.md](../../.claude/agents/sergio.md).
Append dated bullets. Keep it under ~200 lines; Carlo prunes it (pass 2026-12-04: merged by theme, milestone diaries dropped).

## Model
- Running on Sonnet. Escalate to Opus after 2 quality rejections by Rita in a milestone (none recorded yet).

## Shell and tooling
- The sandbox refuses heredocs and compound commands mixing git, flutter or python: write scripts with the Write tool into the scratchpad and run them, or use Edit.
- macOS `sed -i` needs `''`; BSD sed has no `\b`. Use python or perl for multi-line edits. Python `open(dst,'w')` truncates before reading when src == dst: compute first.
- Shared checkout with parallel agents: never `git stash`, bare `git commit`, `dart format lib` or `pkill`. Commit with explicit paths or a temporary index (`GIT_INDEX_FILE` + `read-tree HEAD` + `update-index --cacheinfo` + `commit-tree` + `update-ref`). For shared ARB/docs, stage HEAD + own hunks as a blob (`git hash-object -w`). Format only own paths.
- Fresh worktree: `dart run build_runner build -d` and `flutter gen-l10n` before `flutter analyze` (otherwise ~1500 bogus errors). Run `gen-l10n` after the last ARB edit.
- Run `flutter test` with `timeout`, `--timeout 60s` and a scratch log; never pipe into `tail` (nothing shows until the end). A failing widget test can hang on teardown ("Cannot close sink"): kill only your own `flutter_tester`/`dartvm` PID (`pgrep -fl '[f]lutter_tester'`). One `flutter test` process per worktree (races on `build/native_assets`). Full run ~1 min; five dirs exceed the 120 s tool limit: background them.
- `flutter build apk --debug` first run ~6 min; a stale GeneratedPluginRegistrant or a failing rerun during another agent's run usually passes on rerun.
- Probes (throwaway tests, timing, screen walks, font metrics) live in the scratchpad or an untracked file that is deleted afterwards; never leave them in the shared tree.
- Logs in the scratchpad: prefix with the agent or worktree name.
- Native checks: `aapt2 dump permissions|xmltree|resources` on a `--release` APK (debug keeps INTERNET); `apksigner verify --print-certs`; `unzip -lv` for entry sizes. `adb` is at `~/Library/Android/sdk/platform-tools/adb`; always pass `-s <serial>`. Use `PATH=/opt/homebrew/opt/llvm/bin:$PATH` for the NDK readobj gate.

## Schema and migrations (drift)
- Bump checklist: `latestSchemaVersion`, `fromNToM` step + `exportSteps[N]` (identity or real), `build_runner`, `dart run drift_dev make-migrations` (as CI, nothing else; `flutter pub run drift_dev schema steps` with a guessed path overwrote the steps file once). If `onUpgrade` no longer compiles, cut it temporarily, regenerate, restore, rerun: the second run must be clean.
- Test constants to update: writer header `"schemaVersion"`, migration_test aliases (`v7.`, `DatabaseAtVn`, `migrateAndValidate(db, N)`), `newerVersion`, serializer key sets, `everything()` values, the export fixture + loop entry, the `schemaVersion` test. Add a `migration_vN_vN+1_test` with raw old-schema rows.
- A type used by a column converter must be imported by `app_database.dart` itself, or the generated part fails at test compile time while analyze is clean.
- Table rebuild: `TableMigration(columnTransformer: {...})` computes a new column from an old one (the transformer wins over `newColumns`). A new NOT NULL column with a default still makes the data class constructor require it: grep `Foo(` in tests.
- Dropping a column keeps indexes: `m.dropColumn` after a raw-SQL fill, no rebuild.
- Seeds: "seed once" rows go in `onCreate` + the migration step only (never `beforeOpen`, never the export step, or a merge resurrects deleted rows). Raw SQL with a fixed column list. A constructor flag keeps `createTestDb()` empty.
- Parallel branch owns the next version: write against a placeholder step, then after merging take theirs for generated files, delete your snapshot, restore the step under its real number.
- Once the DB seeds in `beforeOpen`, `migrateAndValidate` loops work only for the latest schema.
- drift data classes compare Set/List fields by identity: compare `fields`/list parts separately. Records holding lists also compare by identity.
- Dates are ISO-8601 text (ADR-0007): raw inserts write `toIso8601String()` of UTC. `DateTime.parse('2026-02-21')` is local: force UTC for zone-less imports.
- sqlite3 needs the variable count to equal the highest `?N`: add optional variables only when the SQL mentions them. Bind params with a running `?n`.
- Custom DDL: `customUpdate(..., updateKind: UpdateKind.insert)` returns the affected row count (`ON CONFLICT DO NOTHING` tells if it inserted); typed `write`/`insertAll` reject `RawValuesInsertable`, generic writes use `update(table)..where(...)..write(RawValuesInsertable<T>)`.
- Triggers for failure tests: `CREATE TRIGGER ... BEFORE INSERT ... SELECT RAISE(ABORT, 'boom')` makes a mid-transaction failure without a production hook.
- Export table `columnNormalizers` run on import and sync alike: normalise "empty = none" there, not only in the repository.

## Data model rules
- Repositories: validating methods must be `async` so `expectLater(... throwsA)` sees a failed Future. Use one not-found exception type (`NotFoundException`); flag every spec deviation in the hand-off.
- Numeric input: upper bound, reject non-finite (`double.tryParse` of 309+ digits is Infinity; `.round()` throws `UnsupportedError`). `RangeError.checkValueInInterval` is int-only.
- Shared rules (recipe/method, pour plan) are pure functions used by repository and import checks.
- Derived values linked to two sources must re-run on both (e.g. water = pour grams + timer marks). Keep a value the form filled itself, and empty it when the rule no longer gives one.
- "Fill only while blank" must remember what the form loaded (`_loaded`), or the second fill is refused.
- Built-in defaults: "untouched built-in" = content equal to the previous defaults, never a timestamp; new built-in fields need a step for every built-in.
- A new `AppSettings` field: constructor default, `_boolOf`, copyWith, toJson, ==, hashCode, `nonDefaultSettings` (test/helpers/transfer.dart), old-backup test (key removed -> default). View prefs are plain settings; grouped prefs are one class serialized as flat prefixed keys.
- A setting whose meaning changes is migrated in `normalizeSettings` (both load and import). Renamed enum values: one alias map in `fromJson`.
- A "variant of a side" setting is two derived getters (`leftSide`, `alignment.x`); no `== Handedness.x` outside `handed.dart`.
- Optional JSON item keys left out when null keep old files readable without a rewrite.
- A delete refusal that needs data throws a subclass carrying it (`CoffeeInUseException(brewCount)`).
- Ids in go_router paths must avoid `/`; `:` is safe.
- Stats: one shared filter provider, every stats query is a family `(range, filter)`; periods are data (`StatsPeriod`); bucket lists go in the query-plan test.
- Dates for stats and reminders: `DateFormat.yMMMd('en')` gives "Nov 30, 2026"; mapper tests need `initializeDateFormatting`.
- Equal-value rules: "Etiopia" and "Etiópia" are duplicates (`foldForSearch`), stored labels stay as typed.
- Merge: compare `updatedAt` at millisecond precision (export's); floor device values. Reset local data = fresh-install comparison via `exportText(db) == exportText(createTestDb(...))`.
- Synced reference data: one table + content baselines (`SyncContentEquality` on decoded maps, absent key = absent value, never string compare) + deterministic local ids. Reshaping a synced table migrates `sync_records` baselines too, through one upgrade function. An FK cascade can delete dismissed state: keep a tombstone while it holds anything.
- Dataset records reuse the export field names and the import path (`normalizeRow` -> `fromJson` -> `checkRow`).

## Backup, files and Drive
- Backup pause (ADR-0041): only the explicit, confirmed user action lifts a safety pause. Imports and their undo never do. Ask "what if the imported data is junk?" before wiring any auto-resume. A hold lifted by an import needs Undo to re-hold (`importPlan(onUndone:)`).
- Strict save for safety flags: `pause()` chains a `_store.save` that throws; the caller deletes nothing if it fails. Check the flag at the top of every loop iteration.
- Undo is a swap (snapshot current data first) so it can itself be undone. Snapshots are taken before the change; helpers that clear state must not clear history.
- A service that `async*` emits state can drop a state between yield and subscribe: use a controller that subscribes in `onListen`.
- Service code: catch `Exception` only; clear `running` in `finally`; rerun only when the change generation moved.
- ZIP reader keeps raw central-directory name lengths; never re-encode a decoded name. Writes never overwrite (`normalize` fails if dest exists).
- Byte-identical round trips need deterministic writers (fixed key order, rows by PK, injected clock).
- Downloads: `followRedirects=false`, `<to>.part` then rename, byte count vs size. A stalled body: make the source stream fail (`Stream.timeout(onTimeout: addError)`), never `await sink.close()` after `addStream(...).timeout` (the sink stays bound, StateError).
- Drive (ADR-0037/0053): one `_withToken(at, run)` wrapper (silent token, 401 clear + retry once) for every call. `put()` never PATCHes a same-named file the ref did not know. Revisions: only Keep Forever blobs download directly; fall back to pin -> download -> unpin on 403 (unpin in `finally` only if the pin succeeded). `chooseLocation` returns `(state, existing)`.
- A `drive_restore.dart` and `backup_location_section.dart` may import each other (legal in Dart): keep helpers in the file that owns the flow. One `importPlan(context, ref, plan)` serves picker, guard and Drive list; one `driveFailureText` maps failures.
- The temp `drive-restore/` folder lives until the whole import ends (photos are read at apply time).
- Device-local state (`backup_state.json`) is excluded from Android Auto Backup and device transfer (`backup_rules.xml` + `data_extraction_rules.xml`; `getApplicationSupportDirectory()` is `domain="file"`). iOS `isExcludedFromBackup` is still open.
- Native file writes: validate the `dir` argument on both platforms; heavy encoding goes to the background queue; require READ+WRITE persistable grants; delete temp copies (iOS Inbox, staging).
- Native channel results: reply on the main thread (iOS); Android keeps MainActivity as the single `onActivityResult` dispatcher, each channel claims its own request codes (check collisions in the codebase first).
- Android launch: ignore the launch extra on recreate (`savedInstanceState != null`) and `FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY`; always `setIntent` with the cleaned intent. Static shortcuts start with NEW_TASK|CLEAR_TASK: handle warm and cold paths.
- One no-UI trampoline serves shortcut and App Link (exported `activity-alias`); the class stays unexported; it forwards with fixed flags and no data URI. `flutter_deeplinking_enabled=false` keeps Flutter's `go` deep linking away.
- Channel value: `{action, link}` on Android, plain string on iOS; `parseLaunchRequest` accepts both.
- Links: slice the raw string after the first `#` (Uri.fragment is not the payload). The decoder never throws.
- iOS scene apps: take quick actions through a `FlutterSceneLifeCycleDelegate` (`registrar(forPlugin:)?.addSceneDelegate`), since `FlutterSceneDelegate` does not declare `scene(_:willConnectTo:)`.
- Native files must be added to `ios/Runner.xcodeproj/project.pbxproj` by hand (PBXBuildFile, PBXFileReference, group, Sources). Pick an unused id prefix (checked by grep) and `plutil -lint` after. InfoPlist.strings needs a PBXVariantGroup + `knownRegions`.
- Release manifest: `tools:node="remove"` on INTERNET in main works (release keeps ACCESS_NETWORK_STATE only). ML Kit's `datatransport` pulls INTERNET and ACCESS_NETWORK_STATE; the CI gate checks permissions, not components.
- Release R8: keep rules in `android/app/proguard-rules.pro` for reflection-built ML Kit components (test `test/tool/release_keep_rules_test.dart`). Test native features on a `--release` APK, not only debug.
- Network: one allowed file per client (guard test); HTTPS policy as a pure function; a fake fetcher in `testOverrides` so no widget test reaches the network. Dart `HttpClient` ignores NSC cleartext/pins and ATS: HTTPS-only and redirect rules live in Dart. TLS tests use a loopback `HttpServer`. Do not initialize `TestWidgetsFlutterBinding` in tests that need a real `HttpClient` (its HttpOverrides answers 400).
- Every release-safety invariant in Android XML gets a static Dart test.
- A `flutter_local_notifications`-style plugin was rejected for an own channel (ADR-0014 precedent). Keep-awake via own MethodChannel.
- Sync and import: `catch` every error at the top of a user action with a generic "failed, nothing changed" message.
- 2026-12-04 (folder guard): generalize a Drive-only type with a neutral interface the Drive type implements (`FoundBackup` <- `DriveBackupVersion`, `FolderBackup`); records are covariant, so `Future<DriveChoice?>` still satisfies `Future<BackupChoice?>`. Per-location sheet text = a texts record built by one function (`foundBackupTexts`, like `forgetTexts`), never a bool in the widget. Folder detection belongs at pick time, before the native side creates the file; an empty file left by an earlier pick is not a backup. iOS bookmarks of the same folder can differ: the guard showing is the safe side. Guard flow now lives in `backup_guard.dart`, temp dir `backup-restore/`.
- 2026-12-04 (Rita + emulator on the folder guard): a safety rule tied to one entry point leaks through the other ones: the SnackBar Undo re-held, the persistent "Undo the last import" row did not, and the folder backup was overwritten. Put such state next to the thing it guards (a marker beside the undo snapshot, read by the one `_undo`), not in a callback of one caller. Native detection must fail closed (unknown metadata = a backup; 0 bytes means empty only on local storage; a provider-renamed create means the name was taken). Layout tests under `pumpKit` (16 dp padding) cannot catch a margin regression: pump bare and use `closeTo`.

## Widgets and forms
- FormPage: no lazy ListView (validators of off-screen fields skip); no per-screen saving/discard/try-catch. `FormPage` seeds dirty from `controller.dirty` in `initState`; clears dirty before `onSave` and restores it in `finally` unless the save completed (Error too). Hints that must stay visible are `helperText`.
- Keyboard: FormPage hides the default Save while `viewInsets.bottom > 0`; `resetViewInsets()` after tests. Keyboard tests must cover every timer state the bar can show, including loaded (edited) brews.
- First tap only ends editing: `FirstTapEndsEditing` (`RawGestureDetector` around the body); an override of `EditableTextTapUpOutsideIntent` in an `Actions` above the fields; the first tap is blocked only while the soft keyboard shows (read `View.of(context).viewInsets.bottom` in build, live in the recognizer). Material `Slider` acts at tap-down (100 ms): share a "blocked pointer is down" state. Test with `startGesture` + `pump(150 ms)` + `up`.
- Focus: a sheet opened while a field is focused refocuses it on close; `TextFieldTapRegion` around custom actions keeps "keyboard stays".
- Controllers needing `Localizations.localeOf` are created in `didChangeDependencies` (`??=`), disposed with `?.`. `late final x = TextEditingController(text: ref.read(...))` in a ConsumerState: initialize in `initState` (a lazy init in dispose throws "unmounted"). Controller listeners fire on focus and selection: never mark dirty from them.
- Two-way derived fields: one `_writing` guard around programmatic writes.
- Numeric controllers prefill with `NumberFormat('0.00', locale)` so they round-trip through `parseDecimal`. `NumberFormat('0')` rounds halves away from zero, as `double.round()`.
- Time fields: `TextInputType.number` + `DurationInputFormatter` (datetime shows `/`); the parser reads digits through the same `formatDurationDigits`. Auto-format only when the old text is in auto form and the edit appends at the end. Return `newValue` unchanged when the text is unchanged.
- Emoji validation by structure (flag = 2 regional indicators; keycap = `[0-9#*]` + VS16 + 20E3; else pictographs, skin tones, ZWJ, VS16, tags only). `Extended_Pictographic` regex: `// ignore:` on the string line.
- Icon-only buttons: `IconActionButton(tonal:)`, `IconFab`, `AddFab`, `FloatingActionScaffold` (one scaffold for a lone floating action); disabled FAB colours in one `_fabColors`. `IconButton.filled(tooltip:)` puts the tooltip on the button node. `Tooltip` in material_ui is not Flutter's: `find.byTooltip` matches only via semanticsTooltip. `find.byTooltip` finds Tooltip, not IconButton: use `find.ancestor(...)`.
- A FAB has no disabled look; "saving" = `onPressed: null` + grey (`IconFab`). Form FAB: `noAnimation`, `SizedBox.shrink()` slot (never null).
- Bottom bars: `SafeBottom` / `showSafeSheet` (no raw `showModalBottomSheet`); `ActionBarFrame` frames `HandedActionArea` only when not already framed. Every `Align`/`Center` in a `bottomNavigationBar` needs `heightFactor` or a bounded parent (a Center expanded to 585 dp).
- A widget in a Scaffold slot reads the slot's MediaQuery (`Builder`), not the outer one; test with non-zero top AND bottom `FakeViewPadding`.
- Handed nav: `Directionality(ltr)` around NavigationBar; tests read tab positions via `getTopLeft().dx`. Physical order via `HandedActionPair`/`HandedButtonBar` (stack, never squeeze); `OverflowBar` in cards with handed alignment.
- Search at a shell tab's bottom: the shell's `bottomNavigationBar` accessory, key the nav, `ModalRoute.isCurrentOf` for the keyboard case.
- Dialogs that close themselves push their own `DialogRoute` and `removeRoute` it (never `pop()`). Record menus go on the root navigator (`useRootNavigator`).
- Lists: many sections = ONE `SliverList.builder` (a SliverList always builds its first child; 700 rows rebuilt on every push). Lazy children need `scrollUntilVisible` before tapping; scroll to each asserted text. Keyed children moved into one Column become siblings: duplicate keys.
- Empty states caused by filters say so and offer "Clear filters".
- Long hints: `HelpHint` + `HelpButton` + `HelpSheet`; `SettingTile(help:)`.
- Settings: `SettingTile(enabled:)` for dependent rows; a master switch is a derived getter (`activeReminderMinutes`) read by every consumer.
- Reorder: `SliverReorderableList.onReorderItem` (onReorder is deprecated); drag proxy needs `Material`; keep the moved order locally until the stream catches up. `ReorderHandle` gives Move up/down as custom semantics actions (ExcludeSemantics handles are an a11y hole).
- Shared drag list in `core/ui/reorder_list.dart`.
- Filter sheets that apply live need no OK.
- Radio group per tile + `toggleable` (a RadioGroup never reports a tap on its current value).
- Sheet cap `constraints.maxHeight = 85%`; test with 40 options at 360x640.
- Shared kit padding changes every height budget under it: run the full suite, update budgets on purpose with a comment and a DESIGN line.
- SnackBars: `snackOn` only (persist false; 6 s with an action). Capture l10n, messenger and ProviderContainer when creating the callback. `removeCurrentSnackBar()` before tapping under a SnackBar. Errors are dialogs, never SnackBars behind sheets.
- Route params (`?methodId=`) are validated against rows. Routes needing `extra` use `redirect`, never `state.extra!`.
- Pushing a route from a test: `unawaited(GoRouter.of(ctx).push(...))` then `pumpAndSettle`.
- A pushed form that must carry typed text: pass it (`WaterPrefill.carrying`) or confirm the discard.
- Catalog duplicate checks include built-in labels; repositories check customs only (the locale is in the UI).
- Shared CSV/UI header labels must match in both locales (audit `csvColumn`).

## Text, l10n and copy
- ARB edits by script: load + dump `json` with `indent=2, ensure_ascii=False` round-trips byte-for-byte; keep EN and IT key sets identical; remove keys with their last use (`gen-l10n`, then analyze finds stale getters).
- Same word, different meaning per screen: new key, never change the shared one. A word or icon with two meanings is a bug.
- Untranslated-word audit: IT values equal to EN (Python over both ARBs); only names, units, "Blooming" remain.
- Unused-key scan in every pass; tooltips audited against what they do.
- Italian: "emoji" is feminine; the owner's own word wins ("Blooming"); the UI says "estrazione", not "preparazione".
- Store copy and screenshots: no third-party brand names; synced waters renamed for store shots.
- Degree sign: labels print `º` (U+00BA) too; unit lists need both.
- Science copy hedges ("mostly", "often", "about").
- Labels: `ICU select` messages need `other{}`; apostrophes as typographic ’ in ARB text.

## Tests (how this codebase behaves)
- `pumpAndSettle` never returns while a timer ticks (brew timer) or a spinner animates or real I/O runs: `pump(Duration)` / `untilTrue` / `untilIdle`. Real file I/O in fake zone: use sync variants or `tester.runAsync`.
- Waits: `untilIdle` pumps cost real time: bound loops with a Stopwatch, not an iteration count.
- `enterText` does not rebuild: pump before pageBack. `typeInto` ends editing: `endEditing(tester)`.
- Override a provider only once per rig (Riverpod asserts): pass fakes through `testOverrides(...)` / `pumpCoffeeDiary(...)`. One rig (one database) per test.
- Override `worldMapProvider` in widget tests; the real `rootBundle` load never settles.
- `find.bySemanticsLabel` misses `CustomPainter.semanticsBuilder` nodes: walk `tester.getSemantics`. `Text.rich`: `findRichText: true`.
- Tests on a 360x640 view with `viewInsets` for keyboard cases.
- Real decodable PNG (generate with zlib), not magic bytes. `Image.file` errors resolve only in real async time: use `file: null` for fallbacks.
- Captures: `captureShareCard` awaits `endOfFrame`; start `runAsync(capture)`, pump, then await. Sanity-check PNGs (background share and other pixels); transparency via `instantiateImageCodec` alpha.
- Fonts: tests draw with Ahem (~1 em per glyph). Layout checks load Roboto (`test/helpers/real_font.dart`); a silent font fallback hangs.
- Tap detection: `tester.tap` holds 0 ms; Slider needs `startGesture` + `pump(150 ms)`. Double-tap recognizers delay single taps 300 ms.
- Tap guards are on the fake clock: advance it before tapping, or taps are silently rejected.
- Fixture tests: print every suggestion once, eyeball, then pin. A shared lexicon with a roaster changes other fixtures.
- Mutation-check each new test on old code; a reverted lib can hang 10 min: run with `timeout 100`.
- Export fixtures from an old version run every export step: a mutation on an old base is overwritten. Build from the newest fixture first with a valid control case.
- Fake `tester.view.viewInsets = FakeViewPadding(bottom: 300)` for "rides on the keyboard"; `resetViewInsets()` after.
- Platform channel mocks must accept `String?` (haptics pass null); `TimerFeedback` awaits platform channels.
- Probe fonts/sizes sweeps: `takeException()` per pump over fractional view sizes to find device-only layout bugs.
- Suite numbers: full suite ~1 min; 1061 tests in rc.18.

## Maths, parsers and algorithms
- Parser tuning is data (`needsContext`, `outranks`, bare-word penalties in `label_keywords.dart`). Fold with raw offsets (`foldedTokens`). Fuzzy matching only from 6 letters (4–5 letters: confusions only when the token looks misread).
- OCR confusions: multi-letter pairs (`rn`, `vv`, `cl`) before single swaps. OCR drops the degree sign: a lone `c`/`oc`/`0c` after a number is a unit.
- Thousands dot plus decimal comma needs its own regex alternative.
- Map hit order (ADR-0028): dot body -> shaded containing country -> dot slop -> any containing country. Probe all anchors at 1x.
- Pure-Dart parser files import no Flutter or drift; l10n-dependent builders are separate files.
- `num.clamp(lo, hi)` throws when lo > hi, in release too. `map.h * (frame / map.h)` can round a hair under frame: cap with `math.min<double>`.
- `Align` inside bottomNavigationBar fills the body unless `heightFactor: 1`.
- `ref.read(autoDisposeProvider.future)` can dispose while loading: hold `ref.listenManual`.
- Riverpod cycles assert even for lazy `ref.read`: invert (dependee exposes a Stream).
- Timers: elapsed = max(monotonic, wall) with a monotonic origin moved back by the gap; plan-driven events fire at planned instants, Undo re-fires what the clock passed.
- Stats SQL: `+b.method_id` keeps the range on `brews_brewed_at`; dates are ISO text, compare lexicographically.
- Charts: integer axes use an even max.
- Riverpod: a provider nobody watches keeps a stale `.value` after invalidate; tests read `.future`.

## Repo facts worth remembering
- ADR numbers: next free number in `docs/adr/`; ids of accepted specs stay as written.
- Owner decisions live in `docs/OWNER_DECISIONS.md`; a new rule that overrides an earlier owner decision is expressed as data and checked against the earlier one first.
- Android/iOS build gates are run only when native code or config changed (AGENTS speed rules).
- Scratchpad is shared: use `sergio-` prefixed names.
- 2026-12-04 (R17 S1/S2): a child-table sum next to an existing join goes in a correlated `subqueryExpression(selectOnly(...))`, never a second join; drift tracks the subquery's table, so `watchAll` re-emits on `lot_withdrawals` writes (pinned by a test). A new export table needs: registry entry (parents first), `exportReferences`, `exportSteps[N-1]: _same`, a fixture of the previous version, a line in `everything()` (round-trip), and a `columnNormalizers` entry when the repository normalises a value (reason trim).
- 2026-12-04 (R17 S3): a change with its own Undo goes through `resolveDepletion(message:, undo:)` so there is one SnackBar; a coffee whose bags are all archived is not listed in Stock, so widget tests of archived bags seed one active + one archived. Widget flows use the real app (`pumpCoffeeDiary`) and a seeded db, not mocks.
- 2026-12-04 (Rita R17, 4/5): never validate text length with `.length` when the field counts characters (sheet maxLength): use `.characters.length` in the shared rule and test with emoji (100 pass, 101 fail). A save path must catch `ArgumentError` too (not an `Exception`), or the sheet closes with no message. Units/"g" in widgets come from `unitGramsDecimal` / `unitGramsSuffix`, never a literal.
- 2026-12-05 (R18 S1/S2): a nullable date-only column = column + `fromNToM` addColumn + `dateOnlyColumns` + `exportSteps[N-1]: _same` + previous-version fixture (`vN.json` copied from the older one, plus a row of the new shape) + key lists in serializer test and `everything()`. Tests that asserted `"schemaVersion":<N>` after a re-export need the new N. A derived date from an instant (`openedDateOf`) is tested with a local `DateTime(...).toUtc()` so it crosses midnight in any zone.
- 2026-12-05 (R18 S3/S4): a widget with a looping marquee on screen cannot use `pumpApp` (it ends in `pumpAndSettle`): `pumpWidget(testApp(..., settings:, db:))` + `pump(duration)`. `hasRunningAnimations` stays true while a marquee rests (the controller repeats); assert the row's `animate` flag instead. Assert a row's semantics with `contains`: the PickerField label is merged in front.
