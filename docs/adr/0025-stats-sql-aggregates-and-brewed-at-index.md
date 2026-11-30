# ADR-0025: Statistics as live SQL aggregates over local-calendar buckets, `brews_brewed_at` index

- Status: Accepted · 2026-11-30 (to be implemented in M8)

## Context
F8 needs consumption per week/month/year, average scores per coffee/method/origin/roaster, brew-time
distribution per method and the cost of the coffee brewed, filtered by period, for users with thousands of
brews. Dates are ISO-8601 UTC text (ADR-0007). Buckets must follow the **local** calendar (a brew at 00:30
on Monday in Rome belongs to Monday's week), and weeks start on the locale's first day.

Measured on a 20,000-brew SQLite 3.54 fixture (MacBook, `sqlite3 .timer`): 53 weekly buckets via a range
join took **31 ms without** an index on `brewedAt` and **2 ms with** it; the grouped average query over all
brews took 34 ms (it reads every row in range anyway). Phones are roughly 5–10× slower.

## Options
1. **Load brews into Dart and aggregate there.** Simple, but moves every row through FFI and allocates one
   object per brew on every change; grows linearly with the diary.
2. **SQL with `strftime(…, 'localtime')`.** Uses SQLite's idea of the device time zone; untestable on CI
   (time zone of the runner), and wrong for weeks starting on Sunday vs Monday without more SQL.
3. **Dart computes the bucket edges (local midnights → UTC), SQL aggregates within them.** Chosen.
4. Precomputed/stored aggregates. Rejected: derived data in the DB must be kept in sync and would be
   exported (golden rule 4 asks for data, not caches).

## Decision
- `StatsRange` (pure Dart) holds ascending local edges built with `DateTime(y, m, d)` constructors (DST
  safe). Queries bind them as `Variable<DateTime>` in UTC, so they compare as the stored text does.
  Consumption = one query with a `VALUES` CTE of `(index, start, end)` rows `LEFT JOIN`ed to `brews` on the
  range; empty buckets come back as zero.
- One private grouped-query builder serves totals, per-coffee, per-method, per-origin and per-roaster rows
  (key/label SQL fragments are constants on the `StatsGroup` enum — configuration, not code branches): brews,
  grams, rated count, `AVG(overall)`, priced brews, `TOTAL(dose × price / weight)`.
- Brew-time quartiles = nearest-rank via window functions (`ROW_NUMBER`/`COUNT OVER (PARTITION BY method)`,
  ranks `(n+3)/4`, `(n+1)/2`, `(3n+3)/4` in integer arithmetic); no math extension needed.
- Streams use `customSelect(..).watch()` with `readsFrom`, so the tab updates live after a brew is saved.
- **Index `brews_brewed_at` on `brews(brewedAt)`** → schema **v7** with an empty-data step; export
  `schemaVersion` 7 and `exportSteps[6]` identity (ADR-0010, ADR-0020). It also serves the diary's
  `ORDER BY brewedAt`.

## Consequences
- Stats cost is proportional to brews in the period, read through the index; no extra storage beyond the index.
- A schema bump for an index only: a v7 export is refused by a v6 app (same rule as every bump).
- Custom SQL lives only in `StatsRepository`, tested on the in-memory DB, with an `EXPLAIN QUERY PLAN` test
  that the range uses `brews_brewed_at`.
- Nearest-rank median of an even count is the lower middle value (documented; fine for brew times).
