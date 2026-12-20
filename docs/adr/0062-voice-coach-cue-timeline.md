# ADR-0062: Voice coach cue timeline (spoken waits, 3-2-1 countdown) and its own one-shot timer

- Status: Accepted · 2026-12-20 (to be implemented in rc.32; spec `docs/specs/r23-voice-waits.md`)
- **Supersedes ADR-0056 decision 5 ("when it speaks") and its "Timing limit" note.** The rest of ADR-0056
  (channel, offline voices only, audio, manifest) stands. Supersedes spec r19 BT15 (read 3 s before each step).
- Builds on ADR-0049 (guided plan, `stepLead`, Next step shift) and ADR-0034 (timer cues stay as they are).

## Context
Testers: the coach says "Versa 105 grammi" but never how long to wait. Owner, 2026-12-20, option B
(`docs/OWNER_DECISIONS.md` → "Voice coach — spoken waits"): when a pour ends the voice says the wait ("Aspetta 30
secondi"), before the next step it counts "3, 2, 1" and then says the step; the last wait is "aspetta la fine
della percolazione". Same voice switch.

ADR-0056 §5 made the coach speak only on timer events (`stepSoon`, `stepDue`, taps), with no ticker of its own.
A countdown needs three utterances one second apart at times when the timer fires no event (the timer's lead cue
is one event at -3 s, and none at all when the step is < 4 s after the previous event).

## Options
- **A. New timer events `countdown(n)`.** The timer would learn about the voice's countdown; every
  `TimerEvent` consumer (haptics, sound, dirty flag) would have to ignore them. Rejected: mixes the voice into the
  state machine.
- **B. Call the voice from the timer bar's per-frame ticker.** Ties the coach to a widget's ticker and computes
  60 times a second for 1 Hz work. Rejected.
- **C. The coach keeps one `dart:async` one-shot `Timer` to its next cue (chosen).** After each `update` it
  schedules the next cue time (from a pure cue list), cancels it on pause, reset, stop, release, and reschedules
  on every update (so Next step and Undo are honoured). The scheduler is injectable for tests.

## Decision
1. **What and when is data, computed once per plan:** `guideCues(GuidedPlan)` (pure, `core/brew/guide_speech.dart`)
   returns a time-ordered list of `GuideCue`s (say: instructions and/or a wait; count: 3, 2, 1) at unshifted plan
   times. Next step moves every pending cue by `guideShiftMs`, so the list never depends on the shift.
   `guideSpeechAt(cues, elapsedMs, shiftMs, said)` (pure) says what is due now. Rules: spec r23 §1–§2.
2. **Driving:** `GuideVoice.update(timer)` is still called on every timer event; in addition, while the run is
   running **and the voice is on**, it holds one one-shot `Timer` to the next cue (`Timer Function(Duration,
   void Function())` injected, default `Timer.new`). Off: no timer, cues are consumed silently on events (as today).
3. **Text** stays in one place (`core/brew/guide_text.dart`): the instruction function of the now card plus a
   spoken-duration function and a cue-text function.
4. No new setting, no new dependency, no persisted field, no platform change: the channel's `speak` (flush) is
   enough, a countdown digit cuts the tail of a still-running utterance.

## Consequences
- The step instruction is now said **at** the step's start (after "1"), not 3 s before. The Settings hint changes.
- An utterance longer than the room before the countdown (a long note plus a wait, ~6 s) loses its tail to "3":
  accepted, the note stays on the now card.
- Undo never rewinds the voice (as in ADR-0056); Reset starts over.
- One more `Timer` per guided screen while the voice is on; `release()` cancels it, so widget tests have no
  pending timers.
