# ADR-0026: Charts drawn with `CustomPainter`, no chart package

- Status: Accepted · 2026-11-30 (to be implemented in M8; the M10 map follows the same rules)

## Context
M8 needs one vertical bar chart (consumption per bucket), one range bar (brew-time quartiles per method) and
plain horizontal bars (average score out of 10). They must follow the "Carta" theme in light and dark, be
accessible to screen readers, scale with the text size, and use locale number/date formats. Golden rule 3:
every dependency needs a reason.

## Options
1. **`fl_chart`** (or `syncfusion_flutter_charts`, `graphic`). Many chart types we don't need; own styling
   model to map onto our tokens; per-bar semantics not built in; version churn with Flutter releases.
   Syncfusion also has a commercial license. Rejected.
2. **Own painters.** ~250 lines for the three visuals, full control of semantics, colors, text scaling. Chosen.

## Decision
- `lib/features/stats/ui/charts/`: `ChartStyle.of(context)` (the only place charts read colors and text
  styles — all from `ColorScheme`/`TextTheme`, no hex), `BarChart` (vertical bars, nice-number gridlines,
  label stride so axis labels never overlap, tap to select a bar), `RangeBar` (min–max track, p25–p75 box,
  median tick). Average-score bars are a `FractionallySizedBox`, not a painter.
- Accessibility: painters expose one semantics node per bar through `CustomPainter.semanticsBuilder`
  (label = bucket + value, `onTap` = select); `RangeBar` is decorative (`ExcludeSemantics`) because the row
  text carries the numbers. Text inside painters uses `TextPainter` with `MediaQuery.textScalerOf`.
- Tests are golden-free: semantics nodes, pure layout helpers (nice numbers, label stride, bar rects), and
  phone-size overflow checks in EN and IT.
- Charts stay in `features/stats/` until a second feature needs one (extract on the second use).

## Consequences
- No new dependency, no license review. We own ~250 lines of drawing code and its tests.
- New chart types later cost code; if several are needed at once, revisit with a new ADR.
