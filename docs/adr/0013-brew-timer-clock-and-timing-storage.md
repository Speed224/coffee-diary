# ADR-0013: Brew timer — wall-clock start with a monotonic guard; timing stored on the brew row

- Status: Accepted · 2026-11-30 (to be implemented in M4)
- Builds on ADR-0009 (brews, depletion), ADR-0010 (row JSON) and ADR-0011 (timer phases are method data).
- Replaces the *planned* `brew_marks` table and `brewMarks` export array listed in ARCHITECTURE (never built).

## Context
F4: one big button starts the timer, ends the bloom (methods with `bloom`), marks pours (methods with
`pours`) and stops. Marks are editable afterwards, and a brew can be logged without the timer (cold brew
takes hours). The phone may be locked or the app sent to the background while the timer runs. When
keep-awake is off, the device can suspend. What we store must be exportable and mergeable (M6).

## Options for measuring elapsed time
- **A. A ticking counter** (`Timer.periodic` adds 100 ms). It drifts and stops while the app is suspended.
- **B. `Stopwatch` only** (monotonic). It ignores clock changes, but on Android and iOS the monotonic
  clock does not advance while the device sleeps, so a locked phone under-counts.
- **C. Wall-clock start only** (`DateTime.now() - startedAt`). It counts through sleep, but a clock change
  (NTP sync, the user setting the time) can move it backwards or forwards. Time zones do not matter (UTC).
- **D. Both: elapsed = max(monotonic elapsed, wall-clock elapsed). (chosen)**
  - Sleep: the wall clock wins. A clock set backwards: the monotonic clock wins. Nothing ticks in the
    background; the display recomputes from the clock on every frame it shows.
  - Cost: a clock set *forwards* while timing over-counts by that jump. It is rare, and the total is
    editable.

## Options for storing marks
- **A. A `brew_marks` child table** (`brewId, atMs, kind`), as planned.
  - Con: a table, a join, an export array and a merge rule for one small list, and the bloom end
    would live in two places (`bloomEndMs` and a `bloomEnd` mark).
- **B. Columns on `brews`: `totalTimeMs`, `bloomEndMs` and `pourMarksMs` (a list of ints through a
  text converter, like `brew_methods.fields`). (chosen)**
  - Pro: a brew and its marks are one row: one write, one export object, and merge follows `updatedAt`
    with no link-row rule. Stats can still query `totalTimeMs` and `bloomEndMs` in SQL.
  - Con: no SQL over single pours (no feature needs one). If pours later carry data (grams per pour),
    a new ADR moves them to a table with a migration.

## Decision
- **Clock:** `BrewClock` interface (`DateTime now()`, `Duration monotonic()`); the app uses
  `DateTime.now()` and one started `Stopwatch`. A run stores the wall-clock start (UTC) and the monotonic
  start. Elapsed while running = `max(mono − mono0, wall − wall0)`, never negative.
- **State is not a counter:** the timer state is the start pair, the marks and the total. The UI redraws
  with a `Ticker` while it is visible; backgrounding needs no handling.
- **Storage on `brews`:** `totalTimeMs int?`, `bloomEndMs int?`, `pourMarksMs` text (comma-joined
  ascending ms, `''` = none; JSON form = array of ints) via a converter that shares its list mechanics
  with `BrewFieldSetConverter`. All times are ms from the start.
- **Invariants** (`checkBrewTiming`, the repository backstop): `0 < totalTimeMs ≤ 48 h`;
  `0 < bloomEndMs < totalTimeMs`; pours strictly ascending, distinct, each `> (bloomEndMs ?? 0)` and
  `< totalTimeMs`, at most 30; any mark requires a total. Phases the method does not have are dropped on
  create (as `BrewValues.only`), and kept on edit when already stored (spec m4 §2.4).
- `brews.brewedAt` = the wall-clock start of the timer run, else the save time.
- The running timer lives in memory only. If the OS kills the app process mid-run, the run is lost
  (deferred; keep-awake keeps the app in the foreground during a normal brew).

## Consequences
- ARCHITECTURE: `brews` gains `pourMarksMs`; `brew_marks` and the `brewMarks` export array are removed.
- Timer tests drive a fake `BrewClock` (advance wall and monotonic separately) — no real waiting.
- The converter refactor touches M3's `BrewFieldSetConverter`; its SQL and JSON forms must not change
  (the M3 tests guard them).
