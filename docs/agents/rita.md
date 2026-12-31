# Rita — Reviewer memory

Agent definition: [.claude/agents/rita.md](../../.claude/agents/rita.md).
Fold dated notes into rules at each release. Keep under ~60 lines; Carlo prunes it.

## Error handling and data
- `on Object` / `catchError((Object _) {})` swallow programming Errors: ask for `on Exception` plus a test that throws an Exception. Errors that skip `on Exception` (StateError, TypeError, RangeError from `.characters`) need their own probe.
- Repository rule checks throw `ArgumentError`, and `FormPage` catches only `on Exception`: a check the UI validator does not mirror is a silent failed save. Ask for normalising, or a mirrored validator. "Drop blank rows, then check": the validator judges the same filtered list as the repository, and promised normalisation runs first. Probe: a second block left empty, a value meaningful only with 2+ on the first.
- Restore dirty flags in `finally` unless the save completed. Not-found paths reachable from routes throw the same exception type in every repository (`getSingle()` throws StateError).
- Number parsers: probe with a 400-digit line (`double.tryParse` gives Infinity). Every numeric field needs an upper bound.
- Text limits: `maxLength` counts graphemes, Dart `length` counts UTF-16. For every new `max*Length` rule grep `.characters.length` (precedent `recipe_plan_rules.dart`) and probe with 60 emoji.
- Import: probe junk per column (null, '', -1, 1e300, [], {}, bad dates); expect ImportException or a byte-identical re-import. Each import-wide check needs its own refused-file test (untracked test importing edited JSON). An export step's "has data" test must cover every column it moves.
- "One transaction" claims: make `create` throw, then count rows.
- Drift `alterTable` on a parent is safe only with `PRAGMA foreign_keys` off during `onUpgrade`; probe rebuilds with child rows. Migrations must not stop the app opening: keep the old value on a failed convert. Enum retirement: check the old value in every consumer.
- `sink.addStream(s).timeout(..)` then `sink.close()` in `finally` throws StateError: probe stalled bodies with a loopback server that flushes a few bytes and hangs.
- Shared OCR folding applied to both sides turns ordinary words into catalog names ("Ball" -> Bali): fold only the input side or pin with tests. JS `labels[key]` hits the prototype: use `Object.hasOwn`.

## State and invariants
- A state machine guarantees its own invariant: property-test every flag the undo snapshot omits (seeds x steps). Any "end the hold" needs an inverse on Undo; check every status the service can end in against the SnackBar.
- Pinned items in slot reorders (Blooming at 0) must hold both order and slot list; probe source and target, print the whole plan.
- Shared `Future<T?>` pickers conflate "dismissed" and "picked null": require a record return.
- Notifiers that await a save before `state = next` lose overlapping updates.
- "Pre-fill only while blank" breaks when the pre-fill counts as typed: compare with the last loaded value. Fill rules list every input.
- Provenance by content baselines: absent keys are the absent value, or a schema bump flips rows to "edited".
- Pause-lifting hooks trust only the file they were made for. Reactive schedulers settle every due item, not only those scheduled in this process.
- A running write against a location change: `_runOnce` captures the location before its first await; the loop checks `paused` before every iteration.
- Derived "due/now" state in a non-autoDispose `StreamProvider` freezes at the last DB emission: ask for an injected clock (`nowProvider`), autoDispose, and a resume/day tick.
- Grep every new `customSelect` for `Variable.withDateTime(DateTime(` / local edges: text-stored DateTimes compare as strings, so bind `.toUtc()`. Run date tests under `TZ=America/Los_Angeles` and `Europe/Rome`, not only UTC.

## UI, layout and touch
- Forms on a lazy ListView skip validators outside the cache extent: SingleChildScrollView + Column; probe at 360x640 with focus away. Sheets whose bottom field rides on the keyboard fill a 360x640 screen: probe field hit-testability.
- "Constant height" cards: probe every second of the run, EN and IT, text scale 1.0 and 1.3, longest content. A wrapped live value grows (9 g -> 14 g at 1.3).
- `Row(mainAxisSize.min)` children need Flexible; fixed touch targets are never Flexible and stay 48 dp. Fixed-height dense boxes do not grow with text scale: probe at 2.0.
- Chip geometry: a Chip reused across pumps with/without `avatar` animates the avatar drawer; pump a fresh key or settle before measuring. `FittedBox(scaleDown)` hides unreadable shrink: measure the factor. Ahem makes width probes pessimistic: load Roboto.
- `Center(widthFactor: 1)` without `heightFactor` fills the max height in a bounded parent. Probe prefix rects LTR/RTL at x1/x2.
- Tap detection: Material Slider acts at tap-down (100 ms): probe with `startGesture` + `pump(150 ms)` + `up`, long press, double tap. Tap-outside unfocus runs before the tapped control's `onTap`. Android Back hides the keyboard but keeps focus: ask whether that is intended.
- A kit widget that gains a scroll view: check every caller for an unbounded parent. Keyed children moved into one Column become siblings: duplicate keys on identical steps.
- A looping kit animation (marquee) breaks every `pumpAndSettle` on its screen: grep `integration_test/` and `tool/store/screenshots.dart` (`_settle`).
- Margin asserts under `pumpKit` (16 dp) pass with the old value too: assert the exact offset at full width, or mutate the token and expect red. A kit margin change leaves sibling sheets at 16 dp: check every sheet using `HandedActionArea`.
- Grep new widgets for unit literals (`suffixText: 'g'`, `'$x g'`, `suffixText: '%'`): use `unitGramsSuffix` / `unitGramsDecimal` / `unitPercent`. Grep every new ARB key for a use site (a dead key slipped once).
- Unawaited async work that reads `context` (`l10n: () => context.l10n`) runs after dispose: check `mounted` or capture the strings first.
- 2026-12-10 Moving modals to the root navigator (`showSafeSheet` uses `useRootNavigator`): check pops use the sheet's own context, go_router `popRoute` stops at pageless routes (ok in 18.x), the shell's tab-change `popUntil(PopupRoute)` now closes them, SnackBars shown while a sheet is open land under it, and Scaffold body no longer strips `viewInsets`/bottom padding (keyboard avoidance starts working; sheet gains the system inset).

- 2026-12-10 Moving a FAB (lift/location change): grep every `fabClearance` / `clearance(` use; each list under it ends at FAB top + 16 (lift + 88 + inset). Buttons moved into a row that drops them while typing: the field must keep its Element (keyed child; a reversed left-side order matches via the bottom scan). `tester.enterText` refocuses, so assert `focusNode.hasFocus` directly.
- 2026-12-10 Custom `TransformationController` matrices: scale x, y and z alike. `scaleByDouble(s, s, 1, 1)` makes `getMaxScaleOnAxis` (also used inside InteractiveViewer's `_matrixScale`) read max(s, 1) under 1. Clamping in an overridden `value` setter covers pan, pinch and fling.

## Platform, release and assets
- Android: `flutter create` can drop secret rules from `.gitignore` (*.jks, key.properties, *.p12, *.p8, *.mobileprovision): diff against main. Manifest checks: `aapt2 dump xmltree` of the fresh APK; `^uses-permission:` misses `uses-permission-sdk-23`.
- Exported `activity-alias` accepts explicit intents: the guard is the decoder plus the user's tap; native path checks are exact, not `startsWith`. Native compile check: `./gradlew --offline -q :app:compileReleaseKotlin`.
- Native channels with async init (TTS): every callback in try/catch, capture the instance in the init lambda, never leave a pending `Result` after `result.error`.
- Release gates: every signed APK needs the certificate check (AAB no). `for x in $(...)` fails open: capture to a variable first. Signed `workflow_dispatch` from any branch needs a protected environment.
- Network Security Config pin on `<application>`, no expiration or debug overrides; grep "only X opens connections" misses SecureSocket, RawSocket, NetworkImage.
- Renaming an asset in one CI job: trace producer, artifact path, merge-multiple and `gh release create`. Generated assets: pin the source SHA, rebuild twice, `cmp`.
- 1Password `op://` references allow only ASCII letters, digits, `-`, `_`, `.`, spaces: use IDs for other names. Do not run `op` in review; flag it for the owner.
- Values copied across repos need a guard per copy (hex swatches, catalog labels, decoder vectors). Two decoders of one format (Dart + JS): differential fuzz; check URL prefixes (case, port, userinfo, `..`, spaces). QR cap (280 bytes) probed with the real alphabet.
- Android Auto Backup restores `files/` with device-local state: ask for exclusions in `fullBackupContent` and `dataExtractionRules`. "Cannot repeat" claims must hold against OS restores.
- Native "is something there?" probes fail closed: a null or empty cursor, size 0, or an NSFileCoordinator error counts as "found, unknown". SAF find-then-`createDocument` trusts one child query: check the created document's display name.

## Workflow habits
- Reproduce CI in a clean clone under the scratchpad; diff `ci.yml` against the spec snippet. Probes: an untracked `zz_rita_probe/` under the package root, deleted afterwards; wrap runs in `timeout`; kill only your own PIDs.
- Mutation-test wiring and each new test: mutate a scratch copy back to the base commit; expect red (`git clone --local` into the scratchpad, copy ignored `*.g.dart` and l10n output). Test-first tests that pin already-right logic pass on base: report which test really catches the bug. A new screen-to-widget argument is often tested only at widget level: delete the screen line and expect red.
- "The chosen item is used" flow tests that assert `contains(id)` over all ids always pass: ask for the exact id.
- Accepted deviations change the ADR consequences and the spec AC/DoD too. Milestone reviews are one round; minor findings are fixed and verified by Tommaso's tests. Check every claim in a hand-off against the actual diff before approving.
- To probe "phase survives a parent rebuild", change state inside one app (ValueNotifier); a re-pumped `MaterialApp` restarts AnimatedTheme lerps.
- 2026-12-09 "Show X everywhere" fixes: grep every key with the same meaning, not only the changed one (`stockRemaining`, `lotRowGramsLeft`, `brewLotLeftAfter`, `unitGramsDecimal` in `LotChoiceRow`). A placeholder type change leaves the old workaround branches behind (remove sheet `left == left.roundToDouble()`). `x.round()/10` vs `roundToDouble()/10`: -0.0 becomes 0.0 (NumberFormat prints "-0"), NaN/Inf throw.
- 2026-12-10 Removing a FAB from a full-screen route (not under the shell's NavigationBar): its list clearance often hid the system inset too. A ListView with explicit `padding` does not add `MediaQuery.padding`, so ask for `+ MediaQuery.paddingOf(context).bottom` (precedent `FloatingActionScaffold.clearance`). Also grep DESIGN.md and specs for the removed variant/token (`floating`, `smallFabClearance`).
- 2026-12-10 Run `dart format --output=none --set-exit-if-changed` on the changed files: analyze and tests pass while CI's format step fails (R21 `handed.dart`).

## R22 suggestions (2026-12-19)
- Text enums with a fallback (`brewStyle`, `quickTaste`, `burrType`): every form that edits the row must carry the unknown stored text through (precedent `GrinderDraft.keepBurrType`); `parseX(stored)` → null → save writes null and loses a newer app's value. Grep every `Draft.of` for a parsed enum.
- Unit literals inside sentences ("{seconds} s", "{ey} %", "{temp} °C", "{value} mg/L") wrap the unit alone onto a new line: ask for U+00A0 between placeholder and unit. The `suggest*` keys have it; the `unit*` keys do not.
- "Apply one change to copied values" helpers: when two stored fields mean the same thing (grindClicks + grindSetting text), changing one leaves a contradiction in the saved row. Probe with both set.
- Dial-in engine: steps sized by a personal slope ("aim at the band centre") can be big for a low-confidence, no-taste reading; check every rule that reaches the slope against the spec's "agrees with the taste" wording.
- A page provider that reads a second stream with `.value ?? const []` (coffee views, flavour keys) computes once without it: the first frame (and any screen that reads it once, like a pre-filled form) can show a different result than the settled page.

## R23 voice waits (2026-12-20)
- One-shot `Timer` coaches: check that cues are consumed before the first `await` (an event update and a timer update at the same instant must not both speak), that every status path cancels before it awaits, and that early returns in the running path (`guide == null`) cannot leave a scheduled timer.
- A `dart:async` Timer that replaces ticker-driven events changes where the effect runs: Tickers stop in the background and under a covering route (TickerMode), Timers do not. Ask the owner whether it should speak or play there.
- TTS overlap: read the native `speak` (Android `QUEUE_FLUSH`, iOS `stopSpeaking(.immediate)`) before judging "does the countdown cut or queue"; the ADR must say which tail is lost.
- Grep PRODUCT.md and ARCHITECTURE.md for wording a superseding ADR replaces ("3 s before each step", old function names). Spec string tables vs the ARB (`plural int` vs `select String`): record the deviation in the spec.

## R24 ready-made grinders (2026-12-25)
- An entity-to-engine mapper (`scaleOf`) hides unwired fields: engine tests build `GrinderScale` by hand, so dropping `reversed` or `notation` from the mapper stayed green. Mutate every mapper line; ask for one test through the stored row.
- `trialOf` falls back to the free-text setting as a dial value: on a grinder with a dial notation, text "6" is a printed number, not 6 clicks. Check every new per-click fact against text-only brews.
- A new optional widget argument for display (`GrindHintChips.grinder`) with a null default fails silently: ask for one screen-level assertion.

## R25 Save above the keyboard (2026-12-31)
- Save reachable while typing: grep `hasFocus|onFocusChange|onEditingComplete|onSubmitted` for fields that commit on blur. The tap-outside unfocus lands after the button's `onTap`, so such a field would lose its last edit (none today; every field reports through its controller).
- Compact timer bar: beside two 48 dp buttons the time cell gets a third of the flex space (56 dp at 360 dp). Probe idle, loaded, h:mm:ss and running for all four hands with Roboto, and read the `FittedBox` factor.
- A field moved in a form leaves its old place in ARCHITECTURE.md and the ADR even when DESIGN, PRODUCT and OWNER_DECISIONS are updated: grep the hook name (`afterOf`).

## Migrations and pruning (2026-12-31)
- Migration wrapper: run old and new `app_database.dart` from every `schemaAt(N)` on a file database (`createBackgroundConnection`) with child rows, and diff full dumps.
- drift's `createAll` is not re-runnable (indexes lack `IF NOT EXISTS`): check `onCreate` for atomicity as well as `onUpgrade`.
- Folding dated notes can widen their scope ("on `suggest*` only" became "always"): grep each folded "always/never/only".
- 2026-12-31: Riverpod 3 retries an `Exception` but not an `Error`: failure tests with `StateError` miss the
  `AsyncLoading`-with-error state real database errors go through.
- File-swap recovery (ADR-0064): enumerate old files x new files x kill step of the undo itself, not only of the move;
  ask what an unreadable marker does; a "save a copy" must finish a pending undo first.
- Rules in an ordered list: swap neighbours in a scratch copy; unchanged tests may not pin the order.
- `sqlite3` bump: diff its `hook/build.dart` too (3.9.5 changed the Android and iOS linker flags, changelog silent).
- Regenerated drift files: compare old and new with whitespace and trailing commas removed.
- material_ui 1.13+ closes a dragged sheet with `maybePop`: a `PopScope` inside a sheet now blocks the swipe.
- Native channel tests: compare the arguments with what Dart sends (`file_transfer_test.dart`); extras hide defaults.
- SAF guards: "still loading" and "renamed on create" matter for the folder as well as the file; open the source before
  a `"wt"` target.
- Pure-move refactors: check ordered blocks, not only a line multiset, and grep who still imports the old file.
- Release review: read every check on the release commit; `native.yml` can be red while `analyze-and-test` is green.
- Tests that poll for a reply: a "no answer" value makes `!= "ok"` pass; ask for the exact status.
- After library updates, dry-run `release.yml` on `main` before the tag: it holds the only iOS release build.
