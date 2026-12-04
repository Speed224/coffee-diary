# Rita — Reviewer memory

Agent definition: [.claude/agents/rita.md](../../.claude/agents/rita.md).
Append dated bullets. Keep it under ~80 lines; Carlo prunes it (pass 2026-12-04: merged by theme, milestone-dated entries folded in).

## Error handling and data
- `on Object` / `catchError((Object _) {})` swallow programming Errors: ask for `on Exception` plus a test that throws an Exception. Errors that skip `on Exception` (StateError, TypeError, UnsupportedError) need their own probe.
- Restore dirty flags in `finally` unless the save completed.
- Number parsers: probe with a 400-digit line (`double.tryParse` gives Infinity). Every numeric field needs an upper bound.
- Text limits: `maxLength` counts graphemes, Dart `length` counts UTF-16. Probe each limit with emoji.
- Not-found paths reachable from routes use the same exception type in every repository (`getSingle()` throws StateError).
- Import: probe junk per column (null, '', -1, 1e300, [], {}, bad dates); expect ImportException or a byte-identical re-import. "One transaction" claims: probe with a repository whose `create` throws, then count rows.
- Drift `alterTable` on a parent table is safe only with `PRAGMA foreign_keys` off during `onUpgrade`; probe rebuilds with child rows.
- Migrations that call strict converters on stored text can stop the app opening: require a catch that keeps the old value.
- Enum retirement: check the old value in every consumer.
- `sink.addStream(s).timeout(..)` then `sink.close()` in `finally` throws StateError: probe stalled bodies with a loopback server that flushes a few bytes and hangs.
- Shared OCR folding applied to both sides turns ordinary words into catalog names ("Ball" -> Bali): fold only the input side or pin with tests.
- JS `labels[key]` hits the prototype (`constructor`): use `Object.hasOwn`.

## State and invariants
- A state machine guarantees its own invariant: property-test every flag the undo snapshot omits (seeds x steps); mode flags kept out of the snapshot break Undo across modes.
- Pinned items in slot reorders (Blooming at 0) must hold both order and slot list; probe source and target, print the whole plan.
- Shared `Future<T?>` pickers conflate "dismissed" and "picked null": require a record return.
- Notifiers that await a save before `state = next` lose overlapping updates.
- "Pre-fill only while blank" breaks when the pre-fill counts as typed: compare with the last loaded value. Fill rules list every input (fields, timer marks, loads).
- Derived values from two sources re-run on both (timer and grams).
- Provenance by content baselines: absent keys are the absent value, or a schema bump flips rows to "edited".
- Pause-lifting hooks trust only the file they were made for, not any replaced file.
- Reactive schedulers settle every due item, not only those scheduled in this process.
- Any "end the hold" needs an inverse on Undo; check every status the service can end in (e.g. `exists`) against the SnackBar the UI shows.

## UI, layout and touch
- Forms on a lazy ListView skip validators outside the cache extent: SingleChildScrollView + Column; probe at 360x640 with focus away.
- Probe "constant height" cards every second of the run, EN and IT, text scale 1.0 and 1.3, longest content. A wrapped live value grows (9 g -> 14 g at 1.3).
- `Row(mainAxisSize.min)` children need Flexible; fixed touch targets are never Flexible and stay 48 dp.
- `FittedBox(scaleDown)` hides unreadable shrink: measure the factor. Ahem makes width probes pessimistic: load Roboto.
- Tap detection: Material Slider acts at tap-down (100 ms): probe with `startGesture` + `pump(150 ms)` + `up`, long press, double tap.
- Tap-outside unfocus runs before the tapped control's `onTap`. Android Back hides the keyboard but keeps focus: ask whether that is intended.
- Sheets whose bottom field rides on the keyboard fill a 360x640 screen: probe field hit-testability.
- A shared bottom-margin helper or kit size change affects every bottom bar: run the full suite.
- Edge fades (ShaderMask) also fade cards that end inside the band: count "fully visible" against the fade start.
- A kit widget that gains a scroll view: check every caller for an unbounded parent (a ListView child).
- Opacity-faded text: contrast computed on the lerped colours, light and dark.
- Keyed children moved into one Column become siblings: duplicate keys on identical steps.

## Platform, release and assets
- Android: `flutter create` can drop secret rules from `.gitignore` (*.jks, key.properties, *.p12, *.p8, *.mobileprovision): diff against main.
- Manifest checks: `aapt2 dump xmltree` of the fresh APK; `^uses-permission:` misses `uses-permission-sdk-23`.
- Exported `activity-alias` accepts explicit intents: the guard is the decoder plus the user's tap; native path checks are exact, not `startsWith`.
- Static shortcuts: the launcher starts the intent as the publisher app (NEW_TASK|CLEAR_TASK): a non-exported trampoline is fine.
- Native compile check: `./gradlew --offline -q :app:compileReleaseKotlin`.
- Release gates: every signed APK needs the certificate check (AAB no). `for x in $(...)` fails open: capture to a variable first. Signed `workflow_dispatch` from any branch needs a protected environment.
- Network Security Config pin on `<application>`, no expiration or debug overrides; grep "only X opens connections" misses SecureSocket, RawSocket, NetworkImage.
- Renaming an asset in one CI job: trace producer, artifact path, merge-multiple and `gh release create`.
- Generated assets: pin the source SHA, rebuild twice, `cmp`. Check generated demo data in real output (dates, stock >= 0).
- 1Password `op://` references allow only ASCII letters, digits, `-`, `_`, `.`, spaces: use IDs for other names. Do not run `op` in review; flag it for the owner.
- Values copied across repos need a guard per copy (hex swatches, catalog labels, decoder vectors).
- Two decoders of one format (Dart + JS): shared vectors are not enough: run a differential fuzz; check URL prefixes (case, port, userinfo, `..`, spaces: JS trims, Dart does not).
- QR cap (280 bytes) probed with the real alphabet (`%XX`, `~`, `,`, `*`, `+`).
- Android Auto Backup restores `files/` with device-local state: "after a reinstall" guards keyed on local state can be skipped. Ask for exclusions in `fullBackupContent` and `dataExtractionRules`.
- "Cannot repeat" claims must hold against OS restores (token survives a reinstall through the non-interactive AuthorizationClient call).
- 2026-12-04: native "is something there?" probes must fail closed. A null or empty cursor, a provider's size 0, or an
  NSFileCoordinator error must count as "found, unknown", never as "absent".
- 2026-12-04: SAF find-then-`createDocument` trusts one child query. Cloud providers return partial lists
  (`EXTRA_LOADING`) and auto-rename ("(1)") or duplicate names: check the created document's display name.
- 2026-12-04: a race of a running write against a location change: check that `_runOnce` captures the location
  before its first await, and that the loop checks `paused` again before every iteration.

## Workflow habits
- Reproduce CI in a clean clone under the scratchpad; diff `ci.yml` against the spec snippet.
- Mutation-test wiring and each new test: mutate a scratch copy back to the base commit; expect red. Property tests with more seeds amplify.
- Probes: an untracked `zz_rita_probe/` under the package root, deleted afterwards. Wrap runs in `timeout`; kill only your own PIDs.
- Accepted deviations change the ADR consequences and the spec AC/DoD too.
- Milestone reviews are one round; minor findings are fixed and verified by Tommaso's tests.
- Lesson: check every claim in a hand-off against the actual diff before approving.
- 2026-12-04: margin asserts under `pumpKit` (which pads 16 dp) pass with the old value too: assert the exact
  offset at full screen width, or mutate the token and expect red. Fake hooks that no test sets (`readError`) mean
  a failure path is untested.
- 2026-12-04: a kit margin change (edge-safe 24 dp) leaves sibling sheets' text at 16 dp: check every sheet that
  uses `HandedActionArea` so the hint and button edges still line up.
- 2026-12-04 (R17): a new free-text limit repeated the UTF-16 `length` bug (`checkWithdrawal`) while the field's
  `maxLength` counts graphemes; the RangeError skipped `on Exception` and the sheet closed with nothing saved.
  For every new `max*Length` rule, grep for `.characters.length` (precedent `recipe_plan_rules.dart`) and probe
  the UI path with 60 emoji.
- 2026-12-04 (R17): grep new widgets for unit literals (`suffixText: 'g'`, `'$x g'`): the kit has
  `unitGramsSuffix` and `unitGramsDecimal`. The ` · ` join is the project convention, not a rule-5 issue.
- 2026-12-04 (R17): "the chosen item is used" flow tests that assert `contains(id)` over all ids always pass:
  ask for the exact id.
- 2026-12-04: `InputDecoration.prefixIcon` forces min 48x48 and stretches a fixed-size child; a `Center(widthFactor: 1)`
  without `heightFactor` fills the max height (whole field in a bounded parent). Probe prefix rects LTR/RTL at x1/x2.
