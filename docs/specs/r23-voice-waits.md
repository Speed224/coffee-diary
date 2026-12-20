# R23 — Voice coach: spoken waits and 3-2-1 countdown (spec, rc.32)

Owner: **Arturo** · Owner decision 2026-12-20, option B (`docs/OWNER_DECISIONS.md` → "Voice coach — spoken waits",
binding) · Branch `feat/voice-waits` · **ADR-0062** (supersedes ADR-0056 decision 5 and spec r19 BT15) · No schema
change · No export change · No new dependency, no permission, no platform code.

How each golden rule applies:
- **Offline:** unchanged (offline voices only, ADR-0056).
- **Reuse:** one cue builder for every method; the instruction text still comes from `guideStepInstruction` (the now
  card's function). No branch on the brew method: the only inputs are the plan's step kinds and times. Immersion
  plans (pour, steep, press) get the same rules as pour-overs.
- **Lightweight:** pure Dart plus one `dart:async` `Timer` in `GuideVoice`. Net: `guideAnnouncements` is replaced.
- **Exportable:** no persisted field. The `guideVoice` setting is unchanged.
- **Localized:** EN + IT (§4).
- **One-hand / Metric:** n/a (seconds and minutes spoken).

## 0. Decisions (prefix VW)

"Owner" = binding owner decision. "CD" = coordinator/architect decision (listed for the owner to confirm).

| # | Decision | Source |
|---|---|---|
| VW1 | When a pour (or the Blooming water) ends, the voice says how long to wait until the next step: "Aspetta 30 secondi". | Owner |
| VW2 | Before a step the voice counts "Tre", "Due", "Uno" at -3 s, -2 s, -1 s (`stepLead`), then says the step **at its start** ("Versa 105 grammi"). The step is no longer read 3 s early. | Owner (B) + CD (exact times) |
| VW3 | The last wait (the next step is "Fine percolazione") is "Aspetta la fine della percolazione" / "Wait for the drawdown to finish", whatever its length. No countdown before "Fine percolazione" (its time is an estimate); it is said at its time as today. | Owner (phrase) + CD (no countdown) |
| VW4 | A step without an end (an action, a note: swirl, stir, steep, press, flip) says its wait right after its instruction, in one utterance: "Lascia in infusione. Aspetta 3 minuti e 40 secondi". | CD |
| VW5 | **Minimum 6 s** (`minSpokenWait`): a gap shorter than 6 s between two cue points gets neither the wait nor the countdown; the next step is said at its time. At 6 s the wait phrase has ~3 s before "Tre". | CD |
| VW6 | Spoken durations: under 60 s in whole seconds ("37 secondi"); from 60 s rounded to 5 s, in minutes and seconds ("1 minuto e 10 secondi", "2 minuti"). No hours. | CD |
| VW7 | The wait spoken is the **time left** at the moment it is said (next step's shifted start − elapsed), so it is right after Next step too. | CD |
| VW8 | Nothing is ever said twice: pause stops speaking, resume continues with the next cue (an interrupted phrase is not repeated); Undo never rewinds the voice; Reset starts over. | CD (as ADR-0056) |
| VW9 | A cue that arrives ≥ 1 s late (catch-up after the app was in the background, a skip over a countdown) keeps its instructions but drops its wait phrase and its count. | CD |
| VW10 | Same voice switch (top bar + Settings), no new setting. The Settings hint text changes (§4). Timer haptics/sounds (ADR-0034) are unchanged. | Owner |
| VW11 | The voice says "Aspetta" (owner's script) while the guided screen's card keeps "Attendi" (`guideWait`). | Owner script; **owner to confirm** the two words may differ |

## 1. Cue timeline (pure, `lib/core/brew/guide_speech.dart`)

Times are planned (unshifted) ms. Next step adds `guideShiftMs` to every pending cue alike, so the list does not
depend on the shift and is built once per plan.

1. **Order.** Steps sorted by `startMs`, stable (as today).
2. **Groups.** A step whose start is at most `stepLead` (3 s) after the previous step's start joins its group
   (chained, as today's BT15 rule). A group's time is its first step's start. A group is an **end group** when it
   holds `drawdownEnd`.
3. **Points** = every group time, every water step's `endMs`, and **Start** (0) when no group is at 0. A water end
   at the same time as a group start belongs to that group's point.
4. **Say cue at a point p** (one utterance):
   - `steps` = the group's steps if p is a group, else empty;
   - **wait** when all three hold: the next point q (first point > p) is a group; no water step is open at p
     (`start <= p < end`); `q − p >= minSpokenWait`. Then `drawdown = true` if q is an end group, else
     `waitUntilMs = q`.
   - A say cue with no steps and no wait is not emitted.
5. **Count cues** before every group q that is not an end group and is not at 0, when `q − p >= minSpokenWait`
   with p the latest point before q: `count = k` at `q − k·1000` for `k = stepLead.inSeconds … 1`.
6. A water end with no group is not announced by itself (no countdown to a pour end): its wait phrase (or the
   following countdown) is the cue to stop, together with the timer's existing haptic.

Golden case A — the classic plan of `test/core/brew/guide_speech_test.dart` (Blooming 0–10 s 45 g, swirl 10 s,
pour 45–65 s 105 g, pour 75–95 s 100 g, swirl 100 s, Fine percolazione 180 s); 16 cues:

| at | cue | spoken (IT) |
|---|---|---|
| 0:00 | say [bloom] (Blooming open: no wait) | Blooming, versa 45 grammi |
| 0:07 / 0:08 / 0:09 | count 3 / 2 / 1 | Tre / Due / Uno |
| 0:10 | say [swirl], wait until 0:45 | Ruota. Aspetta 35 secondi |
| 0:42 / 0:43 / 0:44 | count 3 / 2 / 1 | Tre / Due / Uno |
| 0:45 | say [pour] (pour open: no wait) | Versa 105 grammi |
| 1:05 | say [], wait until 1:15 | Aspetta 10 secondi |
| 1:12 / 1:13 / 1:14 | count 3 / 2 / 1 | Tre / Due / Uno |
| 1:15 | say [pour] | Versa 100 grammi |
| 1:35 | — (5 s to the swirl: below 6 s, silent) | |
| 1:40 | say [swirl], drawdown (no countdown: 5 s after 1:35) | Ruota. Aspetta la fine della percolazione |
| 3:00 | say [drawdownEnd] (no countdown: end group) | Fine percolazione |

Golden case B — immersion (pour 0–20 s 240 g, steep 20 s, press 4:00, no Fine percolazione): 0:00 say [pour];
0:17/18/19 count; 0:20 say [steep] wait until 4:00 ("Lascia in infusione. Aspetta 3 minuti e 40 secondi");
3:57/58/59 count; 4:00 say [press]. Nothing after the last step.

Golden case C — Start point (no Blooming; pour 10–30 s, Fine percolazione 1:30): 0:00 say [] wait until 0:10
("Aspetta 10 secondi"); 0:07/08/09 count; 0:10 say [pour]; 0:30 say [] drawdown; 1:30 say [drawdownEnd].

Golden case D — thresholds (pour 0–10 s, then pour 15–25 s, or 16–26 s; nothing else): with 15 → 0:00 say [pour],
0:15 say [pour] only (5 s gap: no wait, no count); with 16 → 0:00 say [pour], 0:10 say [] wait until 0:16,
counts 0:13/14/15, 0:16 say [pour]. Nothing after the last pour's end.

Golden case E — action inside a pour (pour 45–65, swirl 55, pour 75–95): count 0:52/53/54 before the swirl;
0:55 say [swirl] **without** wait (the pour is open); 1:05 say [] wait until 1:15.

## 2. What is due now (pure)

```dart
/// Shortest gap between two cue points that gets a wait phrase and a countdown (VW5).
const Duration minSpokenWait = Duration(seconds: 6);

/// A cue this late keeps its instructions but loses its wait and count (VW9).
const Duration staleCue = Duration(seconds: 1);

// No @immutable: lib/core/brew stays pure Dart (no Flutter/meta import); the class is final-fielded and const.
/// One planned voice cue of a guided plan, at its unshifted time (ADR-0062).
class GuideCue {
  /// Instructions and/or a wait.
  const GuideCue.say(this.atMs, this.steps, {this.waitUntilMs, this.drawdown = false}) : count = null;
  /// One countdown number (3, 2, 1).
  const GuideCue.count(this.atMs, int this.count)
      : steps = const [], waitUntilMs = null, drawdown = false;
  final int atMs;
  final List<RecipeStep> steps;   // said first, joined
  final int? waitUntilMs;         // planned start of the next step: "Wait <time left>"
  final bool drawdown;            // "Wait for the drawdown to finish"
  final int? count;
  // ==, hashCode (steps by value), toString like "0:10 say[swirl] wait→0:45" for table tests
}

/// The cues of [g] in time order (§1). Unshifted; build once per plan.
List<GuideCue> guideCues(GuidedPlan g, {Duration lead = stepLead, Duration minWait = minSpokenWait});

/// What one utterance says. [waitMs] is the time left; [count] is alone.
typedef GuideSpeech = ({List<RecipeStep> steps, int? waitMs, bool drawdown, int? count});

/// The cues due at [elapsedMs]: those from index [said] whose `atMs + shiftMs <= elapsedMs`.
/// Returns what to say (null: nothing), the new [said], and when the next cue is due (shifted ms, null: none).
({GuideSpeech? speech, int said, int? nextAtMs}) guideSpeechAt(
  List<GuideCue> cues, {required int elapsedMs, required int shiftMs, required int said});
```

`guideSpeechAt` rules:
- `steps` = the steps of every due say cue, in order (catch-up reads them all, as today).
- Only the **last** due cue may add a wait or a count, and only when it is less than `staleCue` late:
  a say cue adds `drawdown`, or `waitMs = waitUntilMs + shiftMs − elapsedMs`; a count cue adds `count` only when
  `steps` is empty. Older due count cues are dropped.
- `speech` is null when it would say nothing. `nextAtMs = cues[said].atMs + shiftMs` (new `said`), or null.

`guideAnnouncements` and its result type are **deleted** (no other caller).

## 3. Text (`lib/core/brew/guide_text.dart`) and driving (`guide_voice.dart`)

```dart
/// Whole seconds to say for [ms]: rounded to the second; from 60 s rounded to 5 s (half up) (VW6).
int guideSpokenSeconds(int ms);   // 6000→6, 59499→59, 59500→60, 62000→60, 63000→65, 220000→220

/// "37 seconds", "1 minute", "1 minute and 10 seconds" in the app language.
String guideSpokenDuration(AppLocalizations l10n, int ms);

/// The utterance of [s]: instructions (`guideStepInstruction(..., spoken: true)`) joined with ". ", then the wait
/// phrase; or the count word alone.
String guideSpeechText(AppLocalizations l10n, GuideSpeech s, {required String Function(double) grams});
```

`GuideVoice` (`lib/features/brew/ui/timer/guide_voice.dart`):
- New optional constructor parameter `Timer Function(Duration, void Function()) schedule = Timer.new` (tests pass a
  recorder). Fields: cached `List<GuideCue>` keyed on `identical(timer.guide, _plan)`; `_said` (renames `announced`,
  getter `said`); `Timer? _next`.
- `update(timer)`: idle → `_said = 0`, cancel `_next`, stop if on. Paused → cancel `_next`, stop if on. Running →
  `guideSpeechAt` **before any await**, store `_said`, cancel `_next`, then if the voice is on and `nextAtMs != null`
  schedule `max(0, nextAtMs − elapsed)` → `update(timer)`. Then (on, ready, still running) speak
  `guideSpeechText`. Voice off: no schedule, cues are consumed on events (silent, as today).
- `stop()` and `release()` cancel `_next`. `forget()` unchanged.
- `brew_form.dart` / `brew_voice.dart`: no change expected (update stays wired to every event and to the toggle).

## 4. Strings (EN · IT)

| Key | EN | IT |
|---|---|---|
| `guideSayWait` (`{time}` String) | Wait {time} | Aspetta {time} |
| `guideSayWaitDrawdown` | Wait for the drawdown to finish | Aspetta la fine della percolazione |
| `guideSayCount` (`{count}` String: '3', '2', '1') | `{count, select, 3{Three} 2{Two} 1{One} other{{count}}}` | `{count, select, 3{Tre} 2{Due} 1{Uno} other{{count}}}` |
| `guideSpokenSeconds` (`{count}` int) | `{count, plural, =1{1 second} other{{count} seconds}}` | `{count, plural, =1{1 secondo} other{{count} secondi}}` |
| `guideSpokenMinutes` (`{count}` int) | `{count, plural, =1{1 minute} other{{count} minutes}}` | `{count, plural, =1{1 minuto} other{{count} minuti}}` |
| `guideSpokenMinutesSeconds` (`{minutes}`, `{seconds}` String) | {minutes} and {seconds} | {minutes} e {seconds} |
| `settingsGuideVoiceHint` (value change) | Reads guided recipe steps aloud with the phone’s offline voice: it says how long to wait and counts 3, 2, 1 before each step. | Legge ad alta voce i passi delle ricette guidate con la voce offline del telefono: dice quanto aspettare e conta 3, 2, 1 prima di ogni passo. |

Count words are spelled out so engines never read "1" as an article. Each key has an `@` description.

## 5. Tests (lean, ~12)

`test/core/brew/guide_speech_test.dart` (rewritten, table-driven, no TTS):
1. Golden A: `guideCues(classic)` equals the 16 cues of §1 (compare `toString` lists).
2. Golden B, C, D (both variants), E: one table, one test.
3. Chained join: steps 3 s apart are one say cue; 3.001 s apart are two (no count between: gap < 6 s).
4. `guideSpeechAt` table: on time (wait = time left, rounded), 1 s late (wait and count dropped, steps kept),
   catch-up over three cues (steps joined, older counts dropped), shift −9 s mid-wait (skip: due at once, wait
   recomputed), `said` passed back → nothing repeated, `nextAtMs` shifted, end of list → null.

`test/core/brew/guide_text_test.dart` (new):
5. `guideSpokenSeconds` table (§3 examples).
6. `guideSpeechText` EN + IT: "Ruota. Aspetta 35 secondi", "Lascia in infusione. Aspetta 3 minuti e 40 secondi",
   "Wait 1 minute", "Aspetta la fine della percolazione", "Tre", "Swirl. Wait for the drawdown to finish".

`test/features/brew/timer/guide_voice_test.dart` (update the 5 existing tests, add 2), fake scheduler + `FakeSpeech`:
7. A run over golden A speaks the IT sequence of §1 in order; each scheduled delay equals the next cue's distance.
8. Pause mid-countdown: `stop`, schedule cancelled; resume → next number, the interrupted phrase is not repeated.
9. Voice off: no schedule, nothing spoken, `said` still advances; `release()` cancels the pending timer.

Run `flutter test test/core/brew test/features/brew/timer` while working.

## 6. Task split (file ownership; no file has two owners)

| Who | Files | Done when |
|---|---|---|
| **Dario** | `lib/core/l10n/app_en.arb`, `lib/core/l10n/app_it.arb`, `lib/core/l10n/generated/*` (`flutter gen-l10n`) | §4 keys with descriptions; `flutter analyze` clean |
| **Sergio** | `lib/core/brew/guide_speech.dart`, `lib/core/brew/guide_text.dart`, `lib/features/brew/ui/timer/guide_voice.dart` | §1–§3; `guideAnnouncements` gone; golden A by hand on the phone (Italian voice) |
| **Tommaso** | `test/core/brew/guide_speech_test.dart`, `test/core/brew/guide_text_test.dart`, `test/features/brew/timer/guide_voice_test.dart`, `test/helpers/fake_speech.dart` if needed | §5 green; suite count stays lean (net ≤ +4 tests) |
| **Arturo** (docs pass) | `docs/ARCHITECTURE.md` (layout line `guide_speech.dart`, "Voice coach" rule → ADR-0062) | after merge review |

Order: Dario first (the generated getters are tiny), then Sergio, then Tommaso.

## 7. Acceptance

- Golden A–E hold exactly; the voice never names a pour's duration and never counts down to a pour end.
- No method name or `BuiltInMethod` appears in the new code.
- Pause/resume/Next step/Undo/Reset follow VW7–VW9; no phrase is said twice.
- Voice off = no `Timer` scheduled; leaving the screen leaves no pending timer.
- Settings hint updated in EN and IT; no hard-coded strings.

## 8. For the owner to confirm (not blocking)

1. VW5: 6 s minimum gap (shorter waits are silent, no countdown).
2. VW6: under a minute exact seconds, over a minute rounded to 5 s.
3. VW3: no countdown before "Fine percolazione"; the drawdown phrase also for AeroPress-like plans whose last step
   before "Fine percolazione" is "Premi".
4. VW4: actions (Mescola, Lascia in infusione, …) also say the wait right after the instruction.
5. VW2: the step instruction now comes at the step's start, after "Uno" (no longer 3 s early).
6. VW11: voice "Aspetta" vs card "Attendi".
7. Plans without a "Fine percolazione" step say nothing after their last step.
8. **Coordinator decision (R23 review), to validate:** on Android the coach keeps counting and speaking when the app
   is in the background or another screen covers the guided screen, because it runs on a `dart:async` `Timer`, not
   on a widget ticker. iOS suspends the app in the background, so on return the late cues follow VW9 (instructions
   kept, stale waits and counts dropped). Kept because it is useful while brewing with the phone locked.
