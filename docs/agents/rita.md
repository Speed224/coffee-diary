# Rita — Reviewer memory

Agent definition: [.claude/agents/rita.md](../../.claude/agents/rita.md).
Append dated bullets. Keep it under ~60 lines; Carlo prunes it.

## Error handling and data
- `on Object` / `Future.catchError((Object _) {})` swallow programming Errors; ask for `on Exception` plus a test that throws an Exception. Restore dirty flags in `finally` unless save completed.
- Number parsers: `double.tryParse` of 309+ digits gives Infinity (jsonEncode and `round()` fail). Reject non-finite values; every numeric field needs an upper bound. Probe with a 400-digit line.
- Text limits: `maxLength` counts graphemes, Dart `length` counts UTF-16. Probe each limit with emoji.
- Not-found paths reachable from routes must use the same exception type in every repository (`getSingle()` throws StateError).
- Import: probe junk per column (null, '', -1, 1e300, [], {}, bad dates); expect ImportException or byte-identical re-import. Own ZIP readers: keep the raw name length (bit 11 names).
- Drift `alterTable` on a parent table is safe only with `PRAGMA foreign_keys` off during `onUpgrade`; probe rebuilds with child rows.
- Migrations that call strict converters on stored text can stop the app opening: ask for a catch that keeps the old value.
- Enum retirement: check the old value in every consumer. Grep `markDirty()` in init paths (lost calls skip the discard prompt).

## State and invariants
- A state machine must guarantee its own invariant: property-test every flag the undo snapshot omits (seeds x steps), and each mode's Undo.
- Pinned items in slot reorders (Blooming at 0) must leave both the order and the slot list; probe source and target, print the whole plan.
- Shared `Future<T?>` pickers conflate "dismissed" and "picked null": require a record return.
- Notifiers that await a save before `state = next` lose overlapping updates.
- "Pre-fill only while blank" breaks when the pre-fill counts as typed: compare with the last loaded value. Fill-the-target rules must list every input (fields, timer marks, loads).
- Provenance by string-compared content baselines flips synced rows to "edited" when a schema adds a column: treat absent keys as the absent value.
- Pause-lifting hooks must trust only the file they were made for, not any replaced file.
- Reactive schedulers: settle every due item, not only those scheduled in this process.

## UI, layout and touch
- Forms on a lazy ListView skip validators outside the cache extent: use SingleChildScrollView + Column; probe at 360x640 with focus away.
- Keyboard-only compact bars: probe 360x640 with viewInsets, EN+IT longest labels, every timer state, three handedness values. New layouts must extend `HandedActionPair`.
- Probe "constant height" cards every second of the whole run (+5 s), EN and IT, text scale 1.0 and 1.3, longest content. `Row(mainAxisSize.min)` children need Flexible; fixed touch targets must not be Flexible and stay at 48 dp.
- `FittedBox(scaleDown)` hides unreadable shrink: measure the factor. Ahem makes width probes pessimistic: load Roboto. Fonts: a silent fallback hangs ~5 min; make loaders fail loudly in `setUpAll`.
- Tap detection: Material Slider acts on tap down (100 ms); `tester.tap` holds 0 ms and misses it. Probe with `startGesture` + `pump(150 ms)` + `up`, long press, double tap.
- `Semantics(excludeSemantics: true)` around an InkWell drops the tap: probe `hasAction(tap)`. A HelpButton inside a SwitchListTile title merges into the switch.
- Tap-outside unfocus runs before the tapped control's `onTap`; a field that had focus is the only one that unfocuses. Android Back hides the keyboard but keeps focus: ask whether that is intended.
- Sheets whose bottom field rides on the keyboard fill a 360x640 screen; probe field hit-testability.
- Icon-only kit buttons: a new use for a non-Save/Add action breaks OWNER_DECISIONS R6 ("every other button keeps its text").
- A shared bottom-margin helper or kit widget size change affects every bottom bar: run the full suite.
- Edge fades (ShaderMask) also fade cards that end inside the band; count "fully visible" against the fade start.
- Lists that merge per-section slivers: cross-section repeated ids give duplicate keys; drop keys from stateless children.
- Opacity-faded text: compute contrast as lerp(page, text, op) on lerp(page, fill, op) in light and dark.

## Platform, release and assets
- Android: `flutter create` can drop secret rules from .gitignore (*.jks, key.properties, *.p12, *.p8, *.mobileprovision): diff against main.
- Manifest checks: `aapt2 dump xmltree` of the fresh APK; `^uses-permission:` misses `uses-permission-sdk-23`. Exported activity-alias accepts explicit intents: the guard is the decoder plus the user's tap; native path checks must be exact, not `startsWith`.
- Static shortcuts: the launcher starts the intent as the publisher app (NEW_TASK|CLEAR_TASK), so a non-exported trampoline is fine; MainActivity stays exported.
- Native code: `./gradlew --offline -q :app:compileReleaseKotlin` gives a fresh artifact.
- Release gates: every signed artifact needs the certificate check (APK yes, AAB no). `for x in $(…)` fails open; capture pipelines to a variable first. Signed `workflow_dispatch` runs from any branch: ask for a protected environment.
- Network: Network Security Config pin on `<application>`, no expiration or debug overrides; grep "only X opens connections" misses SecureSocket, RawSocket, NetworkImage.
- Rename of an asset in one CI job must be traced through producer, artifact path, merge-multiple and `gh release create`.
- Generated assets: pin the source SHA, rebuild twice, `cmp`. Check generated demo data in real output (dates vs purchase date, stock >= 0).
- 1Password `op://` references allow only ASCII letters, digits, `-`, `_`, `.`, spaces: use IDs for other names. Do not run `op` in review; flag it for the owner.

## Workflow habits
- Reproduce CI in a clean clone under the scratchpad; diff ci.yml against the spec snippet.
- Mutation-test wiring and each new test: mutate a scratch copy to the base commit, rerun, expect red. Copy property tests with more seeds to amplify.
- Probes: untracked `zz_rita_probe/` under the package root, deleted afterwards. Wrap runs in `timeout`; pathological sizes hang for minutes; kill only your own PIDs.
- Two decoders of one format (Dart + JS): shared vectors are not enough; run a differential fuzz. Check URL prefixes (case, port, userinfo, `..`, spaces: JS trims, Dart does not). Use `Object.hasOwn` for lookups.
- Values copied across repos need a guard per copy (hex swatches, catalog labels).
- Accepted deviations change the ADR consequences and the spec AC/DoD too.

## Learnings (dated, by milestone)
- 2026-11-30 (M6): An all-data row (Undo last import) is a one-tap Replace: every all-data path confirms; "nothing to undo" throws Exception, not StateError.
- 2026-12-03 (rc.12): Shared OCR folding applied to both sides turns ordinary words into catalog names ("Ball" to Bali). Matchers running in build cost ~1.8x; cache them per review.
- 2026-12-03 (R12): Mode flags kept out of the undo snapshot break invariants once Undo crosses them (guided Pause, then Undo x2 leaves no bloomEnd).
- 2026-12-04 (R14): Keyed children moved into one Column become siblings: duplicate keys on identical steps. A wrapped live value grows (9 g to 14 g at 1.3).
- 2026-12-04 (R15): JS `labels[key]` hits the prototype (`constructor`); `replace` consumes characters, unlike Dart lookarounds. Web replicas of app widgets drop app rules: recompute contrast.
- 2026-12-04 (R15): Import "one transaction" claims: probe with a repository whose `create` throws, then count catalog rows. QR cap (280 bytes) must be probed with the real alphabet (`%XX`, `~`, `,`, `*`, `+`).
- 2026-12-04 (R16): `sink.addStream(s).timeout(..)` then `sink.close()` in `finally` throws StateError ("bound to a stream"), an Error that skips every `on Exception`: probe stalled bodies with a loopback server that flushes a few bytes and hangs.
- 2026-12-04 (R16): A hold lifted by an import must come back with Undo (Undo restores the pre-hold data, then the next backup overwrites the remote). Check every status the service can end in (e.g. `exists`) against the SnackBar the UI shows ("Backup saved" while held).
- 2026-12-04 (R16): Android Auto Backup (no `allowBackup="false"`) restores `files/` with device-local state: "after a reinstall" guards keyed on local state can be skipped.
- 2026-12-04 (R16, round 2): Check "cannot repeat" claims against OS restores: Auto Backup brings back `backup_state.json` and the non-interactive AuthorizationClient call returns a token after a reinstall, so the next change PATCHes Drive with stale data. Ask for exclusions in `fullBackupContent` and `dataExtractionRules`.
- 2026-12-04 (R16, round 2): When a kit widget gains a scroll view (EmptyState), check every caller for an unbounded parent (a ListView child). For each new error path, probe the Error types that `on Exception` misses.
