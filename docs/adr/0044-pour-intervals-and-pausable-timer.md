# ADR-0044: Pours as intervals, a pausable timer with undo and reset

- Status: Accepted · 2026-12-02 (schema **v13**). Online sync (ADR-0043, parallel branch) takes v14; the timer
  branch merges first.
- Amended 2026-12-03 by ADR-0047 (schema v16): a pour carries optional `grams`, the bloom water has grams, and
  recipes plan the grams of their pours.
- Amended 2026-12-03 by ADR-0049: a guided mode (auto marks from a recipe plan, Next step, Pause as a hold).
- Amends ADR-0013 (timing storage, Stop/Resume) and ADR-0034 (which cue each event plays). Builds on
  ADR-0010/0020 (export, import) and ADR-0011 (timer phases are method data).
- Owner decisions: OWNER_DECISIONS "Brew timer (R8)".

## Context
Until v12 a pour was one tap ("Pour N" marked an instant) and Stop was really a pause, because Resume continued
from the original start (paused time counted). The owner wants pours with a start and an end, the bloom water
separate from the bloom rest, an icon-only big button that always shows the next action, a real Pause, Undo of
the last tap and Reset. Pour durations, gaps, the bloom, the drawdown and the total must be derivable.

## Decision
1. **Data (schema v13, `brews`).**
   - `pours` TEXT replaces `pourMarksMs`: JSON `[{"startMs": int, "endMs": int|null}, ...]`, sorted by start,
     `[]` for none, through `PourIntervalsConverter` (SQL and export share the form). `endMs` null = unknown
     (pre-v13 marks) or open (running timer only, never stored by the timer).
   - `bloomPourEndMs` INTEGER NULL: when the bloom water stopped. The bloom pour and the bloom both start at 0.
   - `totalTimeMs` = the elapsed time at the final pause; `bloomEndMs` unchanged.
   - Rejected: a `brew_pours` child table. A pour still carries no data of its own (no grams), so the ADR-0013
     reasons stand: one row, one export object, merge by `updatedAt`. Two int-list columns (starts, ends) were
     rejected because they can disagree in length.
2. **Invariants** (`checkBrewTiming`, the only place): any mark needs a total; `0 < total ≤ 48 h`;
   `0 < bloomPourEnd ≤ bloomEnd ≤ total` (a bloom pour end needs a bloom end); at most 30 pours with distinct
   starts; `bloomEnd ≤ start < total`; `start < end ≤ total`; a pour never starts before the previous one ends
   (touching is allowed: auto-close). Equalities are allowed because Pause and Start pour close open parts at the
   same instant.
3. **Derived values** (pure getters on `BrewTiming`): `pourDurationsMs`, `gapsMs` (between consecutive pours),
   `bloomMs` (start → bloom end), `drawdownMs` (last pour end → total) and `totalMs`. An unknown end gives null,
   never 0. `timingSegments` turns a timing into the timeline (bloom water, bloom, pours, gaps, tail).
4. **Migration v12 → v13.** A `brews` rebuild: `pours` is computed in SQL from the comma list (each mark becomes
   `{"startMs": mark, "endMs": null}`), `bloomPourEndMs` is null, `pour_marks_ms` is dropped. Export step 12 does
   the same on files; fixture `v12.json` guards it.
5. **Timer state machine** (`BrewTimer`, still on `BrewClock`, ADR-0013 elapsed rule per running span):
   - States: idle, running, paused. Elapsed = time banked by earlier spans + the current span. **Paused time is
     not counted** (a change from Stop/Resume).
   - The big button runs the method's phases as data: with a bloom, Start opens the bloom water, then End pour,
     End bloom; with pours, Start pour / End pour alternate (without a bloom, Start opens pour 1 at 0); with
     nothing left (or at 48 h) the big button is Pause; when paused it is Save.
   - Auto-close: starting a pour closes an open pour, bloom water and bloom at that instant; Pause closes all
     of them and sets the total.
   - **Skip-ahead** (amended 2026-12-02, owner): while the big button is End bloom (bloom water already ended) or
     End pour of a pour after the bloom, a small "Start pour" (`canSkipToPour`, `startPour()`) closes the open
     bloom or pour at that instant and starts the next pour. Not offered for the bloom water. One Undo takes back
     the pour and its auto-close.
   - **Reset is offered only while paused** (amended 2026-12-02): running, the bar shows the big button, the
     skip-ahead (when it applies), Pause and Undo; paused, Save, Resume, Undo and Reset. At most four buttons.
   - **Undo** restores the snapshot taken before the last accepted tap (an auto-close goes with it). Undo of a
     Pause continues as if it never happened (the paused time then counts; that is the "accidental pause"
     case). **Reset** (after a confirm) clears time, marks and the undo history.
   - Loaded times (edit) are paused, not resumable, with nothing to undo; Reset is offered.
   - Every accepted tap (any control) starts the 500 ms guard.
6. **Feedback (ADR-0034 amended).** Edge cue for start, pause, resume; mark cue for pour start/end, bloom end and
   undo; reset is silent (it follows a dialog). Keep-awake: on at start/resume (setting), off at pause/reset,
   after undo it follows whether the timer runs.
7. **Export/CSV.** JSON rows carry `pours` and `bloomPourEndMs`. The brews CSV has `bloomPourEnd (s)`,
   `bloomEnd (s)`, `pours` as text `0:45–1:05; 1:15–1:40` (a pour with an unknown end shows its start only) and a
   derived `drawdown (s)`.
8. **Recipes** store no times, so nothing changes there. The share card shows only the total, unchanged.

## Consequences
- The timer bar becomes a multi-action bar (allowed by OWNER_DECISIONS) of at most four buttons: big button,
  skip-ahead Start pour, Pause, Undo while running; Save, Resume, Undo, Reset while paused; Save before start. Kit: `CrossedIcon` (a slash over a glyph without an "off" variant: the flower),
  `IconActionButton.crossed`, `HandedActionPair.more`, `Sizes.timerPillWidth`.
- The edit-times page has two fields per pour (start, end) plus the bloom water and bloom end.
- Tests drive the fake clock: no real timers.
