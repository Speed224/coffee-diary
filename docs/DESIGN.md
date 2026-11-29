# Design

Owner: **Dario**.

## Visual style

**Pending owner choice** among three proposals (2026-11-29). Whatever the choice:
Material 3, a seed color + hand-tuned roles, light and dark schemes, bundled fonts (no network).

## Theme mode
`ThemeMode.light | dark | system`, persisted in settings, applied in `MaterialApp`.

## One-hand layout

- Primary actions sit in the **bottom third** (thumb zone).
- Setting `handedness: left | center | right` controls horizontal placement of **all**
  primary actions (FAB, timer button, save, add). Implemented once in `core/ui`
  (a `HandedAlignment` helper + a custom `FloatingActionButtonLocation`) and reused everywhere.
- Bottom navigation: Diary · Stock · (Brew) · Settings. "New brew" is the primary action.
- Touch targets ≥ 48 dp; the timer button ≥ 120 dp.
- Avoid actions in the top app bar for frequent tasks.

## Localization
- ARB files in `lib/core/l10n/`: `app_en.arb` (template), `app_it.arb`.
- Keys: `featureThing` camelCase, e.g. `brewTimerStart`, `stockLowWarning`.
- Plurals/units via ICU messages. Numbers/dates via `intl` with the current locale.
- Built-in methods and SCA flavor tags are localized through their stable keys.
