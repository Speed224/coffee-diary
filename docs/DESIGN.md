# Design

Owner: **Dario**.

## Visual style — "Carta" (owner decision 2026-11-29)

Specialty layout (big timer numerals, primary action in the thumb zone), **neutral surfaces
with accents**: colors of proposal C1 "Carta", shapes of proposal C3 "Crema".
Material 3 with hand-tuned `ColorScheme` roles (roles not listed below are filled from
`ColorScheme.fromSeed`). M1 uses the platform font; a bundled font may come later.

### Color roles

| Role | Meaning | Light | Dark |
|---|---|---|---|
| `surface` (background) | warm paper | `#FAF7F2` | `#16120F` |
| `surfaceContainer` (cards, sheets) | raised paper | `#FFFDF9` | `#201A16` |
| `onSurface` | espresso ink, primary text & big numerals | `#2B1E18` | `#F1E9E2` |
| `onSurfaceVariant` | secondary text | `#8A7B72` | `#9C8D84` |
| `outline` / `outlineVariant` | hairlines, neutral chip borders | `#CDBFB5` | `#4A3B33` |
| `primary` | **coffee-cherry red — the one main action per screen** | `#A8323A` | `#E0676D` |
| `onPrimary` | text on primary | `#FAF7F2` | `#2A0C0E` |
| `tertiary` | **coffee-plant green — positive/info: bloom, stock ok, flavor tags** | `#4D6B3F` | `#AFCB9F` |
| tertiary outline | green chip border | `#9DB58E` | `#5D7A50` |
| `secondary` | coffee brown, secondary emphasis | `#5C463B` | `#D5C3B8` |
| `error` | Material default for the scheme | — | — |

Rules: red is reserved for the primary action and the active nav item; never use it for
decoration. Green never means "action". Brown/ink carries structure and text.

### Shapes (from C3)

| Element | Shape |
|---|---|
| Buttons (all variants), FAB, timer button | stadium / pill |
| Chips (tags, marks) | stadium |
| Cards, sheets | 16 dp radius |
| Text fields | 12 dp radius |

## Theme mode
`ThemeMode.light | dark | system`, persisted in settings, applied in `MaterialApp`.

## One-hand layout

- Primary actions sit in the **bottom third** (thumb zone).
- Setting `handedness: left | center | right` controls horizontal placement of **all**
  primary actions (FAB, timer button, save, add). Implemented once in `core/ui`
  (a `HandedAlignment` helper + a custom `FloatingActionButtonLocation`) and reused everywhere.
- Bottom navigation: Diary · Stock · (Brew) · Settings. "New brew" is the primary action.
- Touch targets ≥ 48 dp; the timer button is a large pill, ≥ 72 dp tall and ≥ 160 dp wide.
- Avoid actions in the top app bar for frequent tasks.

## Localization
- ARB files in `lib/core/l10n/`: `app_en.arb` (template), `app_it.arb`.
- Keys: `featureThing` camelCase, e.g. `brewTimerStart`, `stockLowWarning`.
- Plurals/units via ICU messages. Numbers/dates via `intl` with the current locale.
- Built-in methods and SCA flavor tags are localized through their stable keys.

## Component kit (`lib/core/ui/`)
- `tokens.dart` (Spacing, Radii, Sizes) and `theme.dart` (`AppTheme.light()/dark()`, one `_build`;
  hex values live only there; `AppColors` extension holds `tertiaryOutline`).
- `handed.dart`: `Handedness.alignment` / `.fabLocation`, `HandedFabLocation`, `HandedActionArea`.
  A primary action is a FAB at `handedness.fabLocation` or a child of `HandedActionArea`; nothing else.
- `setting_tile.dart` (`SettingTile<T>`: switch for `bool`, otherwise choice sheet),
  `choice_sheet.dart` (`showChoiceSheet`), `section_header.dart`, `empty_state.dart`.
- Switch and Radio use `secondary` (brown) when selected; red stays for the main action and active nav.
- Use `context.l10n` from `core/l10n/l10n.dart`. Never `AppLocalizations.localizationsDelegates`:
  use `[AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates]`.
