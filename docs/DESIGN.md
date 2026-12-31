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
| `AppColors.warning` / `warningOutline` | amber, "needs attention" (low stock chip) | `#8A5A00` / `#D1A45A` | `#E5B867` / `#8A6A2E` |

Blend bar (R20): `AppColors.splitColors`, five colours in order of first appearance (light `#A8323A #B7791F #4D6B3F #4F7A94 #7A5A48`, dark `#E0676D #E5B867 #8FB07E #6FA0BC #D6BBA9`): app palette, not label colours, each at least 3 : 1 on the page (light 3.4 to 6.2, dark 5.6 to 10), neighbours differ in hue.

Favourites (R19): the star is `secondary` brown, never amber (amber = attention).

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
- Setting `handedness: left | centerLeft | centerRight | right` controls horizontal placement of **all**
  primary actions (FAB, timer button, save, add). Implemented once in `core/ui/handed.dart`
  (`HandedLayout` extension + `HandedFabLocation`) and reused everywhere.
  **Rule (owner, round 5):** a handedness is a **side** (`leftSide`: left, center-left) plus an **anchor**
  (`alignment.x`): left -1, center-left -0.2, center-right +0.2, right +1 (`handedCenterShift`). The side
  decides everything that is "layout" (secondary on the primary's inner side, column edge `crossAxis`,
  nav order, `OverflowBar` direction); the anchor decides only where the group sits, as a fraction of the
  free space beside it (Align / FAB location: 0 %, 40 %, 60 %, 100 %). So center-left is exactly the left
  layout shifted toward the middle (a 56 dp FAB centres at ~42 % of a 360 dp screen), center-right the
  right layout. A stacked `HandedButtonBar` centres its buttons in the centered modes.
  **One FAB height (owner, R21):** every floating primary action sits at the Diary tab's height: its bottom edge
  `inset + Sizes.navBar (80) + 16` above the screen bottom. The shell (which has the bar) uses
  `HandedLayout.fabLocation` (`HandedFabLocation(x)`, lift 0); every pushed page has no bar and lifts by
  `Sizes.navBar` (`pageFabLocation` = `HandedFabLocation(x, lift: Sizes.navBar)`, through `FloatingActionScaffold`).
  **Stock** has no floating buttons: its bottom row is search field · camera · + inside the tab's bar, toward the
  hand's side (mirrored for left). In the centered modes that row keeps the side's edge (+ at `Spacing.edgeSafe`,
  not the 40 / 60 % anchor, which would leave the field about 90 dp wide); the Diary +, Save etc. keep the anchor. Old `center` (rc.8 and earlier) reads as center-left (`AppSettings.fromJson`, used
  by the settings table and by import); export writes the new names. Center-left follows the left side, so
  action pairs (`HandedButtonBar`) take the left order: compared with the
  old center they may be swapped (owner: the old Center was "the left layout moved to the centre"). Settings labels: Left, Center-left,
  Center-right, Right / Sinistra, Centro-sinistra, Centro-destra, Destra (a choice sheet row each).
- Bottom navigation: Diary · Stock · Stats · Settings (Stats since M8). The shell FAB depends on the tab:
  Diary "New brew", Stock "Add coffee", Stats and Settings none. Detail and form screens are full screen
  (no tab bar) and bring their own handed FAB (lifted by `Sizes.navBar`, see "One FAB height") or `HandedActionArea`.
  The bar follows handedness: a right-hand layout reverses the order; the centered modes keep their
  side's order and pack the destinations in a middle band with equal empty space at both outer edges (`Handedness.navSideInset`, fed
  through the bar's own SafeArea so its background stays full width). Each centered destination is
  `Sizes.navCenterItem` (72 dp) or the widest label (selected style, label scale clamped to 1.3, labels may
  shrink to 85 %) plus `Spacing.s`; on 360 dp in Italian with large text it falls back to the full width.
  Switching tabs shows, hides and moves the FABs with no animation (`FloatingActionButtonAnimator.noAnimation`,
  the slot is an empty box on tabs without an action).
- **Page transitions** keep the platform look (predictive back on Android, Cupertino slide and back swipe
  on iOS) but run 280 ms on push and 220 ms on pop (`PageMotion` in `core/ui/page_transitions.dart`, set in
  the theme; the 450-500 ms defaults felt slow to the owner).
- Touch targets ≥ 48 dp; the timer button is a large pill, ≥ 72 dp tall and ≥ 160 dp wide.
- **Icon-only Save and add** (owner, round 6): every Save shows only the floppy disk (`saveIcon`,
  `Icons.save_outlined`) and every add only "+" (`addIcon`), with no text; the localized name ("Save",
  "Add bag", "New brew") is the tooltip (long press) and the screen-reader label. Kit widgets in
  `core/ui/icon_action_button.dart`: `IconActionButton(icon, label, onPressed, tonal, style)` /
  `IconActionButton.save(onPressed)` (a filled button, ≥ 48 dp, inside bars), `IconFab(icon, label, onPressed, small)` (Stock's camera button is the small one) /
  `IconFab.save(onPressed)` (a regular FAB, grey `surfaceContainerHighest` / `disabledColor` without `onPressed`), `LabelFab(label, onPressed)` (an extended FAB that keeps its text, same grey when disabled) and `AddFab(label, onPressed)` (an `IconFab` with "+"; the shell's tab buttons too). 48 dp buttons keep the standard 24 dp icon; the 72 dp timer pill (icon-only Save
  and the labelled pills) uses `Sizes.pillIcon` (32 dp) through its button style, so it does not look sparse.
  Other actions keep their labels (Fill, Continue, Merge, Clear filters, Add another side, dialog buttons). The
  share card's save-to-gallery button is icon-only (`save_alt`, tooltip "Save the card"). The brew detail's Rate FAB is icon-only too (owner, round 7):
  `IconFab(icon: rateIcon, label: "Rate")`, the star every Rate action shows. The star means only Rate (the
  first rating); editing a rating is the pencil (`Icons.edit_outlined`), in the detail header and the diary menu
  alike (R8 consistency).
- **Timer bar** (M4, `features/brew/ui/widgets/brew_timer_bar.dart`, spec m4 §4.3; **R8 2026-12-02**, ADR-0044):
  pinned at the bottom of the brew form in an `ActionBarFrame` (`surfaceContainer` with a top hairline). Top to
  bottom: elapsed time (`displayMedium`, tabular figures), the timeline or a caption ("Blooming"/"Brewing" while
  nothing is marked, "Tap to enter times" when not running), then a handed **multi-action row** of icon-only
  buttons (tooltip = name = semantics), outer to inner:
  - the **big button** (`Sizes.timerPillWidth` 112 × 72 dp, 32 dp icon) always shows the NEXT action from the
    method's phases: Start timer = flower `Icons.local_florist` with a bloom, else play `Icons.play_arrow`;
    End pour = crossed drop `Icons.format_color_reset` (also the bloom water); End bloom = crossed flower
    (`CrossedIcon(Icons.local_florist)`); Start pour = drop `Icons.water_drop`; Pause `Icons.pause` when nothing else
    is left (methods without pours: play → pause → Save); once paused it is Save (floppy). It is bloom green
    (`tertiary`) while its action concerns the bloom (Start of a bloom method, End pour of the bloom water, End
    bloom);
  - then 48 dp tonal buttons, outer to inner, at most four buttons in all: Save before start; while **running**
    a small **Start pour** (drop, skip-ahead: shown while the big button is End bloom or End pour of a pour after
    the bloom, never for the bloom water; it closes the open bloom or pour at that instant and starts the next
    pour), **Pause** (two bars) and **Undo last tap** (`Icons.undo`); while **paused** **Resume** (play), Undo and
    **Reset timer** (`Icons.restart_alt`, confirm dialog "Reset the timer?"). Reset is offered only while paused
    (owner, 2026-12-02): a running brew is paused first.
  Timer buttons set `enableFeedback: false` (sound follows the setting, ADR-0034). At 360×640 the bar is ≤ 210 dp
  tall and the four buttons fit in IT, left hand (tested, with the skip-ahead shown).
- **Brew detail and diary** (M5): an unrated brew's handed FAB is Rate (the star alone, tooltip "Rate",
  round 7); a rated brew has no FAB and edits
  its rating from an edit icon button (tooltip "Edit rating") at the end of the "Rating" `SectionHeader`
  row (owner, round 4); Edit brew, Remove rating and Delete move to the app-bar menu (the shared record menu: `RecordActionsButton` over
  `brewActions(detail: true)`, the same list the diary rows use). A rated diary row shows `8/10` as a neutral `StatusChip` on the
  trailing side; an unrated row shows a star button ("Rate") there.
- **Coffee detail bag sort** (owner, round 4): with two or more bags an icon-only sort button (tooltip "Sort
  bags") opens the Stock sort sheet (`StockSortSheet.bags()`, same sheet as the Stock list's
  `StockSortSheet.coffees()`): roast date (default, ascending = use order), purchase date, grams left, price
  per kg; bags without the value go last. Remembered in `StockView` like the Stock list's sort.
- **Reminder delay** (R8): Settings > Notifications "Remind me after" is a `StepSliderField` (1-60 min, no clear button), greyed while the master switch is off.
- **Rating reminder** (M5, ADR-0017): in the foreground the prompt is a SnackBar "How was {name}?" with a
  "Rate" action (10 s), never a system banner. The system notification ("How was the coffee?" /
  "{coffee} · {method}") uses a monochrome small icon `ic_stat_reminder` (Material Symbols "coffee",
  Apache-2.0) on Android. Settings has a **Notifications** section (`notifications_section.dart`, after
  Brewing): the master switch `AppSettings.notifications` (default on, exported; off = no notification and no
  in-app prompt, scheduled ones cancelled, via `activeReminderMinutes`), the rating reminder delay (disabled
  while the switch is off) and the warning row "Notifications are off" (amber icon) when reminders are on but
  the OS blocks notifications. Turning reminders on (switch or delay) asks for the permission.
- **Backup & export** (M6, `features/settings/ui/data_screen.dart`, spec m6 §5.2): Settings ends with a
  "Data" section holding one navigating row "Backup & export" whose subtitle is the backup status
  (`backupStatusText`, one function for row and page), in `colorScheme.error` when the last backup failed (`BackupState.failing`; "Waiting for internet" for an
  offline Drive backup is neutral, never red — F2).
  The page (`/settings/data`, full screen) is a plain list in three sections — Export (backup ZIP, brews
  CSV), Restore ("Import a backup"; "Undo the last import" only while a snapshot exists), Automatic backup (one row per
  destination: "Cloud backup" = Google Drive, Android with Play services only, and "Backup to a folder";
  under the active one the switch, "Back up now" with status, "Disconnect Google Drive" / "Stop using this
  folder"; picking the other destination confirms first — owner request 2026-12-01). Export first asks Share / Save to in
  a pick sheet. Every long action runs under the blocking progress dialog; results are SnackBars (import
  results carry Undo). Error text uses `colorScheme.error`; no other status colors. Icons (R8 consistency):
  export backup `exportIcon` (`upload_file`), import `importIcon` (`file_open`), both in `share_or_save.dart`;
  archive icons mean only Archive.
- **Reset local data** (owner request 2026-12-02, ADR-0041, `reset_flow.dart`): the data page ends with a
  "Start over" section and one destructive `ActionTile` (icon and title in `colorScheme.error`). Step 1 is a
  sheet laid out like the import sheet: title, what is deleted and that backups are not touched, the backup
  status line and, in error colour, "last backup failed" or "latest changes not in the backup"; then handed
  actions: primary **Back up now** (or **Save a copy** without a location), **Save a copy**, **Continue without
  backup**. A successful backup or copy goes straight to step 2, a failed or cancelled one shows the sheet again.
  Step 2 is `showConfirmDialog(acknowledge:)`: deleted / kept lists, a checkbox that enables the red **Delete
  everything**, Cancel focused. After the reset the app opens the Diary with "Local data deleted. Automatic
  backup is paused…". While paused, Settings shows "Automatic backup paused" as the Backup & export subtitle with
  **Import a backup** (the data page's `importBackupTile`, same name and icon) and **Resume automatic backup** (confirm: the next backup replaces the file) under it;
  the data page shows Resume first in its backup section, and Back up now asks before replacing the file.
  An import (merge or replace) or its undo never resumes: the Resume row stays until the user confirms it
  (ADR-0041 amendment 2026-12-03).
- **Import sheet** (M6, `import_sheet.dart`): title, "Made on {date} · app {version}", counts joined by
  ` · `, the merge hint and a handed primary **Merge** (`HandedActionArea`), then the replace hint and a
  secondary **Replace all data** in error color that always confirms (destructive dialog). Scrollable at
  360×640. Import errors are a dialog: title, reason, and a small table/row details line when known.
  `BackupSummary(plan)` (same file) is that "Made on" + counts block, shared with the Drive sheet.
- **Found backup sheet** (R16, `found_backup_sheet.dart`, pure `FoundBackupSheet`, `showFoundBackupSheet`; Drive and
  device folder, the location-dependent title, Replace hint and confirm come from `foundBackupTexts`): built like the
  import sheet. Title, "Saved on {date} · {size}" (`formatBytes`, decimal KB/MB), `BackupSummary` (or the problem
  text in error color when the file is unreadable: then only Replace shows), handed primary **Restore this backup**
  + hint, then secondary **Replace it with this phone's data** in error color + hint; Replace always confirms in a
  destructive dialog above the sheet. Dismissing is Cancel (no button): the backup stays on hold. Empty Diary: the
  `EntityListPage.emptyAction` slot holds a `TextButton` link ("Already have a backup? Restore it"), never a FAB.
  The "Restore from Google Drive" row shows whenever Drive is available; its subtitle says "Connect Google Drive and
  pick a backup" until connected.
- **Coffee photo and label reading** (M7, spec m7 §5; kit widgets `PhotoField`, `PhotoThumb`, `PhotoViewerPage`
  are listed under Component kit):
  - **Stock tab:** a small secondary button (camera icon, tooltip "Add coffee from photo") beside the
    "Add coffee" + in the bottom row: search field · camera · + (`_ShellAction.secondary` in `app/app_shell.dart`,
    passed to `StockSearchBar(actions)`); nothing floats over the list, which ends `Spacing.s` above the bar.
    Without coffees the row has no field and no frame; the buttons stay where they are.
  - **Coffee form:** the first child is the photo area (4:3, full width, ≤ 220 dp). Empty → tap asks camera or
    gallery (pick sheet); with a photo → a pick sheet menu: View photo, Take a photo, Choose from gallery, Read
    the label, Remove photo. A new coffee's first photo opens the review at once; on a saved coffee a new
    photo only changes the photo.
  - **Review "Check the label"** (`features/scan/ui/scan_review_screen.dart`, full-screen dialog, close = skip):
    a sides row (thumbnails + "Add another side" while fewer than 3), a hint line, then one `ChipsField` per
    field in form order (chips selectable/deselectable with `allowNone`; new values carry a + icon, never
    preselected; a helper line on fields the form already has), then a collapsed "All text read" with the
    "Add this text to the notes" switch (off). The primary **Fill the form** floats with its label (`LabelFab`
    in a `FloatingActionScaffold`, owner, round 7: no bar for a single action; the water review too);
    empty and failed states show an `EmptyState`, keep the sides row and the button reads **Continue**.
    Scrollable at 360×640 with 12 flavor chips.
  - **Known names (R9, ADR-0046):** a roaster or coffee name the user already has, read with OCR typos, shows
    as a normal chip with the stored spelling. The water review adds a Name and a Brand chip row when the label
    is a known water, and on a new water the same match card as coffees (`ScanMatchCard<T>`, one widget): the
    title "You already have “X”. Update it with these values?", **Update this water** (edit icon, hand side)
    and **New water** (hides the card). Update opens that water's edit form with the chosen values; nothing is
    saved before its Save.
  - **Coffee detail:** the photo on top only when the coffee has one (tap → full-screen viewer, black in both
    themes, pinch zoom); no placeholder. **Stock cards:** a small `PhotoThumb` as the leading tile when the
    coffee has a photo. Brew screens and pickers show no photo.
  - **Camera denied (iOS):** a confirm dialog with "Open Settings"; the gallery keeps working. Other photo
    problems are SnackBars.
- **Stats tab** (M8, spec m8 §3; kit under "Statistics kit"): the only control is `StatsFiltersButton`, a small
  icon-only `FilterButton` (`Icons.tune`) in the app bar actions, top right (owner 2026-12-10: never floating; rc.7
  had no full-width bar either). Grey (`surfaceContainerHighest` / `onSurfaceVariant`) with nothing on; `primaryContainer` with a
  count badge when the period is not 12m or a method/roaster/process filter is on; the tooltip names the period
  ("12m · Filters"). It opens `StatsFiltersSheet` (period as one scrolling chip row 1d 3d 7d 1m 3m 6m 9m 12m All,
  method, roaster, process; applied as they change). The list ends with `Spacing.m`. The origins map
  page uses the same button and sheet, plus "Colour by" (map only).
  Content top to bottom: summary tiles, Consumption, [origins card, M10], Average score, Brew time, Spending.
  Card switches (Grams/Brews, group by) are chips in the card header. With no brew at all the tab shows an
  `EmptyState` and no filters button.
- Avoid actions in the top app bar for frequent tasks. Exception: filter (`Icons.tune`) and sort (`Icons.swap_vert`)
  icon buttons live in the app bar, top right, on every screen (owner, 2026-12-10).

## Localization
- ARB files in `lib/core/l10n/`: `app_en.arb` (template), `app_it.arb`.
- Keys: `featureThing` camelCase, e.g. `brewTimerStart`, `stockLowWarning`.
- Plurals/units via ICU messages. Numbers/dates via `intl` with the current locale.
- Number and unit are joined by U+00A0 in new strings, so a unit never wraps alone (shared `unit*` keys still use plain spaces: separate chore).
- Italian uses "sacchetto" for a bag and "scorta" for stock; ICU apostrophes are written as ’.
- Built-in methods and SCA flavor wheel terms (111 keys, grouped by wheel category in pickers; own tags under "Added by you") are localized through their stable keys: methods via the
  `brewMethodName` select, brew fields via `brewField` ("Coffee in cup" / "Caffè in tazza" is the UI name of `beverage`, R10), method
  icons via `methodIconName` (M3). Flavors are the SCA wheel keys in the `catalogFlavor` select (all three
  tiers, wheel order); pickers group them under the label of their root key (`catalogGroupLabel`), custom
  values under "Added by you" (`catalogCustomGroup`) (M5, ADR-0016). Italian keeps V60, Chemex, AeroPress and
  Hoop; bloom is "Blooming" (the owner's word, also in Italian), the yield is "Caffè in tazza" (R10, was "Resa").

## Component kit (`lib/core/ui/`)
- `tokens.dart` (Spacing, Radii, Sizes) and `theme.dart` (`AppTheme.light()/dark()`, one `_build`;
  hex values live only there; `AppColors` extension holds `tertiaryOutline`).
- `handed.dart`: `Handedness.alignment` / `.fabLocation`, `HandedFabLocation`, `HandedActionArea`.
  Inline secondary buttons (Clear times, Read the label, Show all, Open map, the privacy website link, Clear
  filters) sit on the hand's side of their row
  (coordinator, round 7): `HandedAlign(child)` puts them at the side's edge (`Handedness.sideAlignment`: left or
  right, the centered modes keep their side), never a per-screen `Align`.
  A primary action is a FAB at `handedness.fabLocation` (shell) / `pageFabLocation` (pushed pages) or a child of `HandedActionArea`; nothing else.
  `HandedActionArea` at the bottom of a page is an `ActionBarFrame` bar: `surfaceContainer` with a 1 dp
  `outlineVariant` top border (both themes, no added height), so its actions read as separate from the page
  (owner, round 4). **A bar only holds several actions** (owner, round 7): Save alone is never a bar but the
  floating `IconFab.save` (see `FormPage`), and any other lone action a labelled `LabelFab` (the label review's
  Fill / Continue). `floating_action_scaffold.dart` (`FloatingActionScaffold(appBar, body, action,
  bottomNavigationBar)`) is the one scaffold for a lone floating action: handed location, no animation, hidden
  while the keyboard is open; scrolling bodies end with `FloatingActionScaffold.clearance(context)`. Inside a sheet (a `SafeBottom`) or another frame (the brew timer bar) it stays
  bare.
- `help_hint.dart`: **long explanations go behind a "?"** (owner, round 7). `HelpButton(tooltip, onPressed)` is the
  one "?" (`help_outline` `IconButton`, 48 dp; the water judgement uses it too); `HelpHint(short, title, body)` keeps
  one short muted line visible (when useful) and opens `title` + `body` in a safe sheet (`HelpSheet(title, children)`,
  also the water judgement sheet's layout); tooltip "More info". Used for the preset water values, the rating's taste
  details, the label review hint and the automatic backup switch (`SettingTile(help:)`). Warnings about data loss
  (the import sheet's merge / replace hints) stay fully visible.
- `setting_tile.dart` (`SettingTile<T>`: switch for `bool`, otherwise choice sheet; `help` puts a long explanation
  behind a "?" next to the subtitle),
  `section_header.dart` (optional `trailing` action at the row end), `empty_state.dart`.
- `choice_sheet.dart`: one private sheet behind `showChoiceSheet<T>` (radio, returns `({T value})?`;
  any tap closes it with that row, the current choice too) and
  `showMultiChoiceSheet<T>` (checkboxes, returns a non-null `List<T>`: the ticks when the sheet closes in any way,
  F1 OF7; no Done button, drag handle, the selection lives in a holder the sheet writes on every change; the last row
  clears the bottom safe area).
  `searchable` adds a case- and accent-insensitive filter (`foldForSearch`, `core/utils/fold.dart`, the one fold
  for every typed-text match: "e" finds "è"); `onCreate` shows the `Add "text"` tile when no label folds to the
  text (single mode pops with the created value, multi mode selects it) and switches the hint from
  `catalogSearchHint` ("Search") to `catalogSearchOrAddHint` ("Search or add"). When `searchable`, search sits in
  the thumb zone: the field is at the bottom with the Add tile right above it,
  the list scrolls above, the sheet shrinks as the filter narrows, no autofocus. A failing `onCreate`
  keeps the sheet open and shows `commonSaveError` as the search field's `errorText` (inside the sheet,
  cleared on the next keystroke; a SnackBar would hide behind the modal).
- `search_field.dart`: **every search sits at the bottom, in the thumb zone** (owner, round 7). `SearchField(hint,
  onChanged, controller, errorText)` is the one search field (search glyph, keyboard search action; matching
  stays with the caller): the choice sheet's last row and, framed as a bar, `BottomSearchBar(hint,
  onChanged, controller, actions = [], search = true)` (an `ActionBarFrame`, one row: field then `actions`, inner to
  outer, toward the hand's side, mirrored for left; `search: false` drops frame and field, the actions keep their
  place; 56 dp row, 88 dp bar). Stock's row is the shell's bar accessory for that tab (`_Destination.bottom`:
  `StockSearchBar(actions)`, the text in `stockQueryProvider`) between the tab and the navigation. While typing
  in it the bar alone rides on the keyboard with the field spanning the row; camera, + and the navigation step
  aside until the keyboard closes.
- `form_page.dart` (`FormPage`): the one scaffold for edit forms. `FormPage(title, onSave, children,
  guardDiscard = false, controller, appBarActions = [])`; `appBarActions` are extra app-bar buttons (R19: the guided
  brew's voice toggle; each >= 48 dp and named); children go in `SingleChildScrollView` + `Column` (spacing `Spacing.m`)
  so every field is mounted and `validate()` covers all. **Save floats** (owner, round 7, replaces round 4's framed
  save bar): `IconFab.save` at `handedness.pageFabLocation` (lifted by `Sizes.navBar` above the system inset, so it
  sits at the shell FAB's height; no animation), no bottom bar; the scroll content ends with
  `FloatingActionScaffold.clearance` (168 dp + the bottom inset) so the FAB never covers the last field. Save validates, is disabled (grey) while `onSave` runs, always resets
  the flag, and shows `commonSaveError` on `Exception`.
  `onSave` navigates on success.
  **While the keyboard is open Save rides on it** (owner, R25; replaces rc.5's "Save hides"): `KeyboardSaveBar`
  (`keyboard_save_bar.dart`, a dense `HandedActionArea`) holds the Save pill at the hand's side and, on its inner
  side, the tonal `CloseKeyboardButton` (`keyboard_hide_outlined`, `commonCloseKeyboard`), which only ends the
  editing, so Save never reads as "confirm this field". The floating Save is back when the keyboard closes. Custom
  `actions` (the brew timer bar) stay in `bottomNavigationBar` (so snackbars float above it) and show the same two
  buttons in their own compact row: before the start beside Start, while paused instead of Resume, Undo and Reset;
  while the timer runs only its controls. Both bars are padded by `viewInsets.bottom` because Scaffold never lifts
  the bottom bar above the keyboard; the body is sized by max(bar, inset) so nothing double-resizes.
  **First tap ends editing** (owner, round 6; reverses round 5's "one tap acts"): while a text field has focus
  and the soft keyboard is visible, the first tap on the form body outside that field only unfocuses it (the
  keyboard closes); the tapped control (another field, a picker, a chip, a switch, a slider, a row) does not act,
  and the next tap works normally. Only while the keyboard shows (the window's `viewInsets.bottom > 0`, read
  live from the `View` because Scaffold strips the inset from the body's MediaQuery): after Android Back hides
  it the field keeps focus, and a tap then acts at once and still unfocuses (no tap is eaten with nothing
  visible to close; a hardware keyboard never blocks). A long press acts on the first try (it wins before the
  finger lifts). The slider is covered too: Slider moves on tap-down at the press timeout, before the arena is
  decided, so `FirstTapEndsEditing.endingEditing(context)` is true from a blocked PointerDown until the tap is
  decided and `StepSliderField` ignores changes meanwhile (a control with the same tap-down behaviour does the
  same).
  `FirstTapEndsEditing` (`core/ui/first_tap_ends_editing.dart`) wraps the body: a recognizer that joins the
  gesture arena only for pointers that go down outside the focused field's outer `TextFieldTapRegion` and claims
  the pointer when it lifts, so the controls under it lose; a drag is claimed earlier by the scroll view, so
  scrolling still works. Taps inside the focused field (caret, selection) are untouched. Exceptions act on the
  first tap and end the editing too, because they live outside the body: Save, the custom `actions` (every
  brew timer bar button) and the app bar Back; a tap there unfocuses when the finger lifts
  (`EditableTextTapUpOutsideIntent` override) just before the button acts, so a closing sheet or dialog never
  refocuses the last field (which reopened the keyboard). Save cannot double-submit (`_saving`). Scrolling dismisses the keyboard
  (`onDrag`), because the iOS number pad has no Done key. `NumberField` and `DurationField` use
  Done (the ✓ key closes the keyboard, R25), or Next at the start of a `FieldPair`, where it moves to the field beside
  (`FieldPair.inputAction`: Dose → Water grams, pour start → end); single-line text fields keep the default Done (unfocuses);
  multi-line notes keep Enter for new lines (Back closes). Covered by `form_page_keyboard_test.dart` (300 dp
  keyboard at 360x640; the first-tap tests run on Android and iOS). `guardDiscard` adds a PopScope prompt (`commonKeepEditing`); dirty is set by
  `Form.onChanged` or `FormPageController.markDirty()` (for catalog pickers etc.), cleared during save.
- `duration_field.dart`: `DurationController` (`duration` returns the stored value while the text still equals its
  `m:ss` form, so sub-second marks survive) and `DurationField` (`m:ss`, `h:mm:ss` or digits only, validates
  format and `maxBrewTime`, then the optional `validator`; hint key `durationHint`, "316 = 3:16"). Number keyboard
  (rc.13: the datetime keyboard showed `/` and hid `:`); `DurationInputFormatter` reads digits like a stopwatch
  entry and adds the colons while typing (`316` -> `3:16`, `10000` -> `1:00:00`; one or two digits are seconds),
  takes `.` `,` `:` as typed separators (`3,16` -> `3:16`), keeps the caret at the end and refuses an edit past
  6 digits or 48 h. `parseBrewDuration` reads digits the same way (`formatDurationDigits`). F1: `icon` (prefix) and
  `accent` paint label, icon and outline in `tertiary` / `AppColors.tertiaryOutline` (bloom); the theme's
  border width and the focused state are kept, only the colors change.
- `step_slider_field.dart` (F1, `StepSliderField(label, value, scale: GrindScale, format, onChanged, semanticsLabel?)`):
  label left, value right (`titleMedium`, tabular, `–` when null) with a clear button while set, then `[-] Slider [+]`
  (48 dp buttons, tooltips `commonDecrease` / `commonIncrease` / `commonClear`). One division per step up to 500
  steps, above that continuous and snapped by `scale.snap`; every change is snapped and followed by
  `HapticFeedback.selectionClick()`. Null: thumb at the middle in `outlineVariant`; the first drag, tap or +/- sets a
  value (+/- from null sets the middle). +/- are disabled at the ends. Semantics: the slider node carries the
  formatted value (`–` when unset) with increase and decrease. No keyboard. It takes a `GrindScale` because that is
  its only use; extract a generic numeric slider on a second use.
- `handed.dart` also has `HandedActionPair(primary, secondary?, more = [], inner?)`: a row with the secondary on the inner side of
  the primary (left of it for a right-hand layout, right of it for a left-hand one), `Spacing.m` apart, physical order (no RTL
  mirroring); `more` (R8: the timer's Undo and Reset) follow the secondary inwards; `inner` (e.g. the compact bar's elapsed time) sits beyond the secondary at natural size; the
  primary has flex 2 so its label scales first. Used by the timer bar; M9's share preview reuses it.
- `HandedButtonBar(primary, secondary)` (`handed.dart`) is the pair for cards and sheets: an `OverflowBar` with the
  pair at the hand's anchor (a fitting row is as wide as its buttons) and the secondary on the inner side, stacking (primary at the bottom, same edge) instead of
  squeezing when the row does not fit, e.g. the scan match card at 360 dp in Italian. Filter and choice sheets have no OK/Done (R8).
- `marquee_text.dart` (`MarqueeText(text, style, animate)`, R18): one line; plain when it fits; scrolls only when
  it overflows and `animate` (2 s rest, 32 dp/s to the end, 1.5 s rest, back; 16 dp fade on the hidden side; RTL mirrored); with `animate: false`
  or `MediaQuery.disableAnimations` it ends with "...". Phase survives parent rebuilds, ticker follows `TickerMode`,
  semantics read the text once. Use `animate` so only the selected sheet row and the closed field move.
- `picker_field.dart` (`PickerField`, `content` = a widget instead of the text (counts as filled), `hintText` = text in
  the empty field (label floats), `DateField` forwards `hintText`/`helperText`; `enabled: false` = disabled look, no tap, no clear button, `prefix` = a widget before the value, e.g. the method icon): read-only input-look field that runs `onTap`; base of `DateField`
  (date-only UTC values, never `toLocal()`) and `CatalogField`. `number_field.dart` (`NumberField`):
  accepts `,` or `.`, validates required / number / range (grams, threshold and price are one widget); `hintText` and `helperText` are forwarded, use `helperText` for
  default-value hints so they stay visible when the field is labelled. `readOnly` (R20) = a computed value
  (the blend's Dose): no keyboard, focus or selection, faint ink fill (4 %), full-ink text, checks still run.
  `PickerField.clearTooltip` renames the clear button ("Remove from the blend"). `BrewValuesFields.computedLabels`
  (`Map<BrewField, String>`) makes those numeric fields read-only under the given label.
- `split_bar.dart` (`SplitBar(parts: [(label, value)], semanticLabel)`, R20): an 8 dp bar, one stadium segment per
  part with a value, sized by it, 2 dp gaps, colours `AppColors.splitColors` by index; under it a `Wrap` legend
  (10 dp swatch + "Etiopia 67 %", whole percents from `blendPercents`, so they add up to 100). One semantics node
  ("Blend: ..."). Empty when fewer than 2 parts have a value; a part without value keeps a "0 %" legend entry.
- `coffee_origin_fields.dart` (`CoffeeOriginFields(controller, index, showPercent, shareHint, onRemove)`, R20 part 2,
  in `features/stock/ui/widgets`): one card per origin of the coffee form. Top row: split colour dot (only with 2+
  origins), country (`CatalogField`), percentage `NumberField` (1 to 100, `Sizes.percentField` 104 dp, the effective
  share as hint "≈ 35 %", label "Share" / "Quota": short so it never truncates in 104 dp, same pattern as the brew Grams field), then the "Remove origin" `remove_circle_outline` button (48 dp; never a plain X: the country field already has its clear X inside, and two X side by side get confused. Rule: a button that removes a whole row/block uses `remove_circle_outline`, an X only clears a field's value; the brew blend bag row has just the field's clear X, so no change there) on the hand's side (left hand: first). Under it a
  `Wrap` of `CatalogField` chips (`CatalogFieldStyle.chip`: outlined with the value, or "+ Process" when empty;
  `inkChip` = filled with `inverseSurface` for the species), then Region and `AltitudeFields`. `CoffeeOriginController`
  (a `ChangeNotifier`) holds region, altitude, percent texts and the catalog ids per origin kind; it notifies on id
  changes so the form can mark dirty. The section header "Origins", the bar, the species mix and "Add an origin" are
  the form's, not the card's. Region stays a text field (free text), not a chip.
- `confirm_dialog.dart` (`showConfirmDialog`, false on dismiss; `destructive` uses the error color; `message` optional; `cancelLabel` defaults to Cancel; `acknowledge` adds a checkbox that must be ticked before confirm works and focuses Cancel, for what cannot be undone).
- `status_chip.dart` (`StatusChip(label, tone)`): tones positive (green), warning (amber), danger (error),
  neutral (ink), plus two filled kinds (R18): secondary (brown tint, roaster) and primary (brand-red tint, roast date);
  fill = the colour at `StatusChip.fillAlpha` (0.10, text >= 4.5:1 on surface and surfaceContainer, light and dark,
  tested). Stock mapping: low warning, finished and archived neutral, overdrawn danger. Optional `icon`
  (leading, text colour; inside the label, no avatar: size = text scaler x font size, `Spacing.xs` gap, symmetric
  horizontal padding so it sits as far from the start border as the text from the end one; dense/compact chips grow
  with large text) and `semanticsLabel`. `TaggedLabel(label, tag)`: a one-line label with a tag after it
  (both ellipsize; under `Sizes.taggedLabelRow` the tag moves below), used by `EntityRow.tag` and the sheets'
  `tagOf`.
- Source tags (R8, ADR-0043, owner Q4): every non-built-in row in pickers and lists shows a dense neutral
  `StatusChip`: the source name (with `Icons.link_off` when no longer at the source) or "Yours"/"Personale";
  built through `sourceTagChip` / `watchSourceTags` (`core/sync/source_tag.dart`), never by hand. The Sync
  button is a plain app-bar `IconButton(Icons.sync, tooltip)` (`SyncButton`); `runWithProgress` shows the live
  step (`status`) and a Cancel button (`onCancel`).
- Catalog (`lib/core/catalog/`): `catalog_labels.dart` holds the single `switch` kind to ARB getter
  (built-in key not translated falls back to the raw key); `catalog_field.dart` wraps the sheets with
  search and "add custom". Catalog values are ICU `select` messages (`catalogOrigin`, `catalogProcess`,
  `catalogRoastLevel`, `catalogVariety`, `catalogFlavor`); the keys are stable and never renamed.
- `HandedFabLocation(x, {lift})`: the float position raised by `lift` (SnackBars and sheets still push it higher).
  `Sizes.fabClearance` (88) is the list padding under a FAB above the navigation bar (Diary).
  `FloatingActionScaffold` is the one scaffold of every pushed page with a floating action (`EntityListPage`, the
  coffee detail, forms, reviews, Rate): location `pageFabLocation`; `clearance(context)` = 88 + `Sizes.navBar` + inset.
  `Sizes.navBar` (80) is also the theme's `NavigationBarThemeData.height`. `floatingActionButtonLocation` is set only
  by `AppShell` and `FloatingActionScaffold`.
- `filter_button.dart` (`FilterButton(count, tooltip, onPressed)`): the one filters button, always an app bar `IconButton`. Icon only
  (`Icons.tune`); grey with no filter, `primaryContainer` + count `Badge` with some. Sort is an app bar
  `Icons.swap_vert` button placed before it.
- Checkbox, Switch and Radio use `secondary` (brown) when selected; SegmentedButton selected state is a
  brown tint. Red stays for the main action and active nav.
- Use `context.l10n` from `core/l10n/l10n.dart`. Never `AppLocalizations.localizationsDelegates`:
  use `[AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates]`.
- `choice_sheet.dart` also has `leadingOf` (both sheets: a leading widget, an `Icon` or a `MethodIconView`; the
  radio or checkbox moves to the trailing side; was `iconOf` with `IconData` until R11) and `showPickSheet<T>` (same sheet, no current value: plain tiles with no radios, nothing inserted;
  radios would show a `null` option as checked next to a null group value). Used for the catalog
  replace flow, in M4 to pick a recipe and in F1 for the backup location. `subtitleOf` (pick sheet only) adds a
  wrapping second line per tile (null = none). Tests close a tall sheet with `handlePopRoute()`: at 360x640 the
  sheet fills the screen, so a tap at the corner hits the sheet, not the barrier.
- Popup, `MenuAnchor` and dropdown menus are themed once in `theme.dart` (`popupMenuTheme`, `menuTheme`,
  `dropdownMenuTheme`): `Radii.card` shape, `surfaceContainer`, no tint. Never override them locally.
- `waiting_page.dart`: a screen that waits for data returns `WaitingPage(of: [values])`, empty while loading and
  `LoadError` when one failed. Never a bare `Scaffold(appBar: AppBar())`; lists show `LoadError` in their body.
- `entity_list_page.dart` (ADR-0012): `EntityListPage(title, sections, failed, emptyIcon, emptyTitle,
  emptyMessage, addLabel, onAdd, inUseMessage)` with `EntitySection`, `EntityRow`, `EntityAction`,
  `EntityConfirm`. It knows no entity: screens map data to sections. Null `sections` = spinner, `failed` =
  `commonLoadError`, no rows = empty state, add = handed icon-only `AddFab` ("+", `addLabel` as tooltip). A row menu appears
  only with actions. When a tap opens a detail the menu has Edit; when a tap already edits (equipment, catalog
  values, bags, online sources) it has none (round-2 record menus). Every action runs the same way: optional confirm, then `on InUseException` shows
  `inUseMessage` and `on Exception` shows `commonSaveError`, as a SnackBar on the page itself (never from
  inside a sheet). Actions need no try/catch of their own.
  `archiveAction(archived, l10n, onToggle)` (`core/ui/record_actions.dart`) is the one "keep it but hide
  it from pickers" action: Archive / Unarchive with the archive icons, for grinders, waters and brew methods
  (built-in ones too) and bags (their own labels via `archiveLabel` / `unarchiveLabel`); archived rows sit in an "Archived" section (R8 consistency, replaces the methods' Hide/Show).
- `name_form_page.dart` (`NameFormPage`): a `FormPage` (`guardDiscard`) with a required name, an optional
  `nameError(trimmed)` check, optional notes, `children` between name and notes and an optional
  `FormPageController` (chip fields call `markDirty`); `onSave(name, notes)` gets the trimmed name and null for
  blank notes.
  Optional `notesController` (the caller owns the notes text, e.g. to append a label reading) and `onInvalid`
  (passed to `FormPage.onInvalid`: called when Save finds an invalid field, so a form can open the collapsed
  section that holds it; the water form's "Other minerals", R4).
- `field_pair.dart` (`FieldPair(a, b)`): two fields side by side, equal widths, `Spacing.m` apart, top-aligned (an
  error under one does not shift the other). Grinder ranges and water values use it; a long label (IT "Residuo
  fisso a 180 °C") goes full width instead.
- `chips_field.dart` (`ChipsField<T>`): label above a `Wrap` of `FilterChip`s (`multiple`) or `ChoiceChip`s
  (`scroll`: one sideways row that opens on the selected chip, e.g. the stats periods);
  `locked` chips are selected and disabled; `iconOnly` shows the icon with `labelOf` as tooltip and semantic
  label; a chip with an icon shows no checkmark. Colors come from the chip theme (scheme roles), so light and
  dark follow the theme; not visually verified on device.
  `allowNone` (single mode): tapping the selected chip calls `onChanged({})` (the review uses it so a proposed
  value can be rejected); `iconOf` may return null for a chip with no avatar (it then shows the checkmark), the
  review gives only "new value" chips the `Icons.add` avatar.
- `photo_field.dart` (M7): `PhotoField(file, addLabel, semanticLabel, onTap)` is the photo area of the coffee form
  and detail: 4:3, full width, at most 220 dp, `Radii.card` corners, image decoded at display size
  (`cacheWidth` = width x pixel ratio). No file, or an unreadable one, shows `surfaceContainerHigh` with a camera
  icon and `addLabel`. The whole area is one tap target (semantic button).
- `photo_thumb.dart` (M7): `PhotoThumb(file, size = 56, onTap?, semanticLabel?)` is the small square picture (Stock
  card leading, review sides row). With `onTap` the hit area is at least 48 dp even if `size` is smaller; a missing
  file shows a neutral icon box.
- `photo_viewer_page.dart` (M7): `PhotoViewerPage(file, semanticLabel?)` is the full-screen viewer: black in both
  themes, `InteractiveViewer` 1x-5x, double tap toggles 2.5x / reset, close button top-start in the safe area (its
  tooltip is the Material "Close" string, so it follows the device language). Images are decoded at screen size.
- Photo strings (`photo*`, `stockAddFromPhoto`, `scan*` in the ARB files): friendly and short; the camera-denied
  dialog says what to do (Settings or gallery), the "nothing found" empty state says how to get a better photo.
  The label word lists are data in `features/scan/data/label_*.dart` (EN, IT, ES, PT, FR, DE), not ARB strings:
  `fieldKeywords` (field headings), `boilerplateWords` (marketing, weight, legal, storage text that is never a
  name; add a word there when a bag line wrongly becomes a roaster or coffee name), `originNegativePhrases`,
  `roasterWords`, and the per-key aliases (origins and demonyms, process, roast, variety, flavor notes). Add
  words in natural spelling (folded on load); `label_data_test.dart` guards keys and cross-field clashes.
- Equipment (`lib/core/equipment/`): `method_labels.dart` has the only enum-to-ARB/icon switches
  (`methodLabel`, `sortMethods`, `brewFieldLabel`, `methodIconLabel`, `methodIconValueLabel`); icon glyphs are
  data on `MethodIcon` (ADR-0048);
  `brew_values_format.dart` has `brewValuesSummary` (`18 g · 36 g · 1:2 · 93 °C · Niche 15`);
  `sortMethods(list, l10n, {lastUsed})` puts used methods first (latest first), then the old order, and
  `MethodField(lastUsed, enabled)` passes it (locked while the timer runs); `BrewValuesFields(extraFields, helperOf, afterOf)` also
  shows fields a stored brew has but the method lacks (R19 `afterOf(field, values)`: a widget right after that field's
  control, used by the brew form's grind-hint chips; the recipe form passes none); `MethodField` (required, no "Not set") and `GrinderField` (searchable, create on the spot) show active items
  plus the current one; `BrewValuesFields` holds the only `switch (field.input)` that builds *controls*; `brewFieldValueText` in
  `brew_values_format.dart` holds the only one that builds *display text* (different output type, no
  shared body worth extracting, and both are exhaustive so a new `BrewInput` fails to compile in both). The
  `BrewValuesController`
  owns the text controllers (`load` formats with `0.#` in the locale, `toValues` parses).
- Bags (`lib/core/stock/lot_field.dart`): `LotField(selectedId, onChanged, dose, counted)` (shows grams left after the brew, or a warning) over `lotChoicesProvider`:
  "No bag" first, then active bags plus the current one (`sortLotChoices`: last brewed first, never used last,
  then coffee A-Z, roast date newest first), searchable. R18: each bag is a `LotChoiceRow` (`lib/core/stock/lot_choice_row.dart`,
  plain values: name, roaster, gramsLeft + low, roastDate, openedDate, notes, animate, semanticLabel, R19 favorite) in the sheet
  (`showChoiceSheet(titleOf: (o, selected) => ...)`, `labelOf` stays the search text) and the field (`PickerField.content`):
  name on a marquee line, a Wrap of dense chips (roaster brown, grams green with a warning icon when low, roast red tint
  "tost. 12 nov", opened outlined; year only outside this year), free notes on a marquee line. R19: `favorite` puts a `FavoriteStar` after the name (name in an `Expanded` marquee, the star never scrolls). No colour dot. `resolveDepletion` shows one SnackBar with the count and one Undo for all auto-archived bags.
- Timer bar: `BrewTimerBar(timer, save, onEvent, onEditTimes)` redraws with a `Ticker` that runs only while the
  timer runs and sets state only when the shown second changes. R8 (2026-12-02): every button is icon-only
  (`timerActionButton` over `IconActionButton`, `crossed` for the End bloom flower); see the Timer bar entry above
  for the sequence. While the keyboard is open (`viewInsets.bottom > 0`) the bar becomes one 72 dp row: elapsed
  time (tap to edit when not running), the 84 × 54 dp big button and up to two small buttons (skip-ahead and
  Pause, or Pause and Undo when there is no skip-ahead), ordered by handedness
  (`HandedActionArea(dense: true)`). It drops Save (before start and when paused; Resume then takes the outer
  slot) and Reset there, and keeps every timer control, so a running timer stays reachable.
  A timer tap while a form field has focus acts at once and ends the editing (round 6; before, it kept the
  keyboard open).
- `crossed_icon.dart` (R8): `CrossedIcon(icon)` paints a glyph with a diagonal slash (top left to bottom right,
  2/24 of the size, a cleared band on both sides) for glyphs without a Material "off" variant; size and colour
  follow `IconTheme`. No image asset. `IconActionButton(crossed: true)` uses it.
- `favorite_star.dart` (R19): `FavoriteStar({size})` is the small filled `Icons.star_rounded` in `secondary` after a
  favourite coffee's name (size = the line's font size x text scaler, semantics "Favourite"); `FavoriteToggle(value,
  onChanged)` is the 48 dp app-bar `IconButton` (`star_border` off, brown `star` on, tooltip "Add to / Remove from
  favourites"). Contrast >= 3:1 on `surface` and `surfaceContainer` in both themes (test). `brewAgainIcon` (`Icons.refresh`,
  next to `rateIcon` in `icon_action_button.dart`) is the "Brew again" glyph everywhere.
- `brew_timeline.dart` (F1, `features/brew/ui/widgets/`): `BrewTimeline(segments, bloomOpen, captionVisible = true,
  stripHeight = 6, nowMs, labelOf)` over `timingSegments`. Strip: one stadium per segment (`CustomPaint`, `timelineRects`: widths
  proportional to the durations, 2 dp gaps, at least 3 dp, the space a short segment borrows comes off the long ones).
  R19 pour timeline (guided, `nowMs` set): finished segments `tertiary`, the one holding now `tertiary` at half,
  those to come `outline` at 0.35, gaps and the tail `outlineVariant`; the now line is `onSurface` (espresso ink,
  not red), 2 dp wide, 3 dp above and below the strip (padded inside the box only with `labelOf`; otherwise the height is the strip's). `labelOf(segment)` adds
  one `labelSmall` tabular row above the strip (the grams of a pour; `onSurface` for the segment holding now, else
  `onSurfaceVariant`), centred on its segment and clamped to the strip; `timelineLabelSlots` drops a label that
  would overlap the previous kept one (4 dp gap), unless it is nearer now, then the kept one goes. The row (one text
  line, scaled) exists only with `labelOf`. Without `nowMs` (manual timer) the colours below apply.
  Colors (R8): bloom water `tertiary`, the rest of the bloom `tertiary` at half strength, pours alternate `secondary` (odd) and
  `outline` (even; half strength when the end is unknown, pre-v13 data), gaps and the tail (drawdown, end or now)
  `outlineVariant`. Caption: the last two closed segments (gaps left out) plus the tail as
  splits (`Bloom water +0:10`, `Blooming +0:35` counted from the start, `Pour 2 +0:30`, `Total 2:20 (+0:40)` once finished
  where `+0:40` is the drawdown, `Total 3:00` when there is none, `Pour 2 1:15` for an unknown end, `+0:12` while running),
  joined ` · `, `bodyMedium` tabular, one line scaled
  down by `FittedBox`, `tertiary` while the bloom is open else `onSurfaceVariant`. At most three parts. Semantics: a
  single label with every segment and split, gaps as "Wait +0:10" (comma joined), the visual is excluded. Compact bar: caption off, 3 dp.
  `TimelinePainter` is public only so tests can read its colors.
- `times_block.dart` (F1): `TimesBlock(bloom, pours, poursFooter, total)` is the ONE layout for a brew's marks: an outlined
  card headed "Times"/"Tempi", the bloom first (tertiary, flower icon), one "Pours"/"Versate" group label, rows labelled
  only 1, 2, 3..., a divider, then the total on a filled `surfaceContainerHighest` band, bold ("Total"/"Totale").
  R8 (2026-12-02): the brew detail shows Blooming with "Water until 0:10", each pour as `0:45–1:05` with
  "+0:20 · Wait 0:10" (duration, gap before it), and the total with "Drawdown 0:40"; unknown ends show only the
  start and no duration. The edit-times page has "Bloom water" and "Blooming" fields, two `DurationField`s per pour
  ("1 start" / "End", the duration as helper) and the total with the drawdown as helper; overlaps, an end before the
  start and a bloom water after the bloom end are inline errors. The bloom is called "Blooming" in EN and IT everywhere.
  R10 (ADR-0047): `title`, `icon` and `poursLabel` parametrize the block, so the same card is the "Pours"/"Versate"
  block (water-drop icon, no inner caption) of the brew form after the timer and of the recipe form. Grams kit in
  `core/ui/pour_grams_field.dart`: `PourGramsField` (0–5000 g, one decimal, "Grams"/"Grammi", suffix g) and
  `PourGramsRow` (label, then time and split under it, wrapping; the field `Sizes.pourGramsField` = 104 dp wide at
  the end), driven by one `PourGramsController` (`core/brew/pour_grams_controller.dart`: bloom + ordered entries;
  add, remove, reorder for the plan). The
  brew form block lists Blooming ("Water until 0:10") and each pour `0:45–1:05` with a grams field, and the total
  poured (bold) once every part has grams; the edit-times page puts a grams field beside the bloom water and under
  each pour's start/end pair. The water field's helper says "Pours add up to 240 g" when it differs; an empty
  "Coffee in cup" says "≈ 224 g" (an estimate, never filled). The recipe block: "Blooming water" grams, "Pour N"
  rows with a drag handle and a remove icon, the icon-only `+` (Add pour) at the start, "Planned total" bold. The
  brew detail adds "100 g" first in each pour's split, the bloom water grams after "Water until", and the line
  "Retained by the grounds: 35 g (2.1 g per g)" / "Trattenuta dal caffè: 35 g (2,1 g/g)" after the ratio.
- Guided recipes (R12, ADR-0049; mockup accepted by the owner 2026-12-03):
  - `recipe_step_icon.dart`: `RecipeStepKind.icon` (one glyph per kind: Blooming flower, Pour drop, Swirl
    `rotate_right`, Stir blender, Press `compress`, Flip `swap_vert`, Steep hourglass, Drawdown ends flag, Note
    `notes`) and `.label(context)` (the `recipeStepKind` select by enum name, no switch). Skip is `Icons.skip_next`.
  - `step_row.dart`: `StepRow(icon, time, label, semanticsLabel, onTap, onDelete, grams?, error?)` is the editor row
    `icon · time or window · label · grams` + Delete (`remove_circle_outline`, 48 dp, tooltip Delete); the row is one
    merged button node ("Pour 1, 0:45 to 1:05, 105 grams"), `error` is a red line under it. The caller puts the rows,
    the icon-only `+` (tooltip "Add step", in `HandedAlign`) and the planned total / end rows in a `TimesBlock`
    (`title: Steps`, `poursLabel: false`); no new frame.
  - `guide_cards.dart`: `GuideStepCard(level, main, title?, detail?, icon?, until?, progress?, estimate?, total?,
    semanticsLabel?)` is the one step card in four `GuideLevel`s (R13, owner 2026-12-03). `now` is the highlighted card
    (`surfaceContainerHighest`, 1.5 dp `primary` outline): small title ("Now · pour 1 of 2"), big `headlineSmall`
    instruction ("Pour 105 g"), "until 1:05", progress bar, `titleLarge` estimate and a small muted total line; only
    title + main form the live-region node (until is not in it). `past`, `near` and `far` are one compact line (icon, `main`, optional
    `detail` such as "Wait until 1:15" / "Attendi fino a 1:15"): width 88 / 92 / 82 % of the column, text
    `bodyMedium` / `titleMedium` / `bodyLarge`; only the frame fades (fill and border alpha 0 / 1 / .55), the text
    stays `onSurface` / `onSurfaceVariant` at full colour (>= 4.5:1). Past has no fill and a check, the others a
    `surfaceContainerHighest` fill with an `outlineVariant` border. Compact levels are readable but not announced.
    The now card keeps one height in every phase: until, bar, estimate and total keep their lines when empty.
  - Guided brew view (R14, owner 2026-12-04: timer on top, more cards): the big elapsed time and the timeline strip
    are fixed at the top; `FormPage(expand: true)` gives the view the page's height (no scrolling) and the rest is
    one list around the now card: above it every step done (newest nearest, `past`), below it every step to come
    (`near` first, then `far`), in two `Expanded` halves (flex 2 : 3) with the now card between them, so the now
    card sits at a fixed place. Each half is a `CustomMultiChildLayout` in a `ClipRect` that stacks the cards
    from the now card and shows only those that fit whole (the others are moved out of the box): no cut cards, no
    fade, full text contrast. No animation; equal steps are plain siblings (no keys). At 360x640 (Roboto) mid-run it
    shows two done and two to come; a tall phone shows more.
  - The now card has one height in every phase, language and text scale (148 dp at scale 1, 178 dp at 1.3, tested
    every second to 3 s past the plan end in EN, IT, 1.0 and 1.3 with a long note): title (one line, ellipsis) with
    "until 1:05" at its right, the main line in `titleLarge` bold (two lines reserved, ellipsis), the bar, and one
    line with the estimate and the small total (each `FittedBox` scale-down inside a fixed line height). Empty
    lines keep their place; past the plan "+0:12 over the plan" takes the estimate place (not in the live label).
    `GuideProgress.done` / `.upcoming` hold the data. Compact cards use 4 dp vertical padding.
  - The guided bar reuses the timer buttons: icon-only big Pause, Next step (`skip_next`, tooltip "Next step") and
    Undo, by handedness; the elapsed time and the timeline strip stay in the view, not the bar. The recipe lists show
    "Guided"/"Guidata" as a `StatusChip` beside the source tag. Strings: `recipeGuided*`, `recipeStep*`, `guide*`
    (Italian: Versa/Versata, Attendi fino a, Percolazione, "Blooming" as the owner says it).
- `score_bar.dart` (M5): `ScoreBar(value, onChanged?, clearable, height, semanticLabel)` is 10 numbered segments
  (`secondary` fill with `onSecondary` text, others `surfaceContainerHighest` with `onSurface`), 4 dp gap, ends
  rounded `Radii.field`. Tap sets, a horizontal drag sweeps, every change fires `HapticFeedback.selectionClick()`;
  1 is always on the left (not mirrored). `clearable`: tapping the selected segment gives null. Null `onChanged`
  = read-only (no gestures, no slider semantics). Semantics: slider with value `ratingScoreOutOf`, increase and
  decrease actions (with their values), hint `ratingTapToClear`. Segments are ~33 dp wide at 360 dp and the bar is
  48 dp tall (56 dp `Sizes.scoreBarLarge`): the whole bar is one hit area, so a tap lands on the nearest segment.
  `ScoreField(label, value, onChanged, clearable, validator, large)` is a `FormField<int>` (label left, value
  `7/10` or `–` right, error below; `large` = `headlineMedium` tabular value and 56 dp bar). It follows an outside
  `value` change without marking the Form dirty.
- `choice_sheet.dart` `groupOf`: optional on all three sheets; a `SectionHeader` is inserted whenever the group of
  consecutive options changes (null = none), order is the caller's, headers follow the search filter.
  `catalogGroupLabel` (in `catalog_labels.dart`) gives built-ins the label of their wheel root and customs
  `catalogCustomGroup`; `CatalogField` passes it for kinds with `builtInParents`.
- `EntityRow.trailing`: a widget before the row menu (diary: `StatusChip` score `8/10` or a star "Rate" button).
  `EntityRow.leading` is a widget too (`const Icon(waterIcon)`, or `MethodIconView` for methods and brews, R11).
- **Method icons** (R11, ADR-0048): a library of 30 Material icons (`MethodIcon`, glyph on the enum, names in the
  `methodIconName` select) or one emoji. Always drawn by `MethodIconView(value, size:, color:)` (core/equipment):
  an `Icon`, or the emoji as untinted text in the same square box. The method form's "Icon" `PickerField` shows
  the icon and its name ("Emoji" for an emoji) and opens the icon sheet (`method_icon_field.dart`): the library
  grid (tooltips with names; the current one filled tonal; a tap picks and closes, no OK) and, at the bottom, the
  "Emoji" field for the system keyboard (one emoji, inline "Use a single emoji" / "Usa un solo emoji"; a valid
  one applies live, Done or dismiss closes).
- `catalog_chips.dart` (`CatalogChips(items)`): positive `StatusChip`s in catalog order; the coffee header and the
  rating section use it.
- Rating screen (M5, `features/rating/ui/rating_screen.dart`, `FormPage`, handed Save, discard guard): brew title
  (`titleMedium`) + subtitle (`onSurfaceVariant`), large overall `ScoreField` (56 dp, `Sizes.scoreBarLarge`; 1 always
  on the left, never mirrored), flavor `CatalogField` grouped by wheel category, collapsible "Taste details" (open
  when the rating has any) with five clearable `ScoreField`s, notes. Opened from the detail FAB, the diary star, the
  notification and the in-app prompt. `Sizes.scoreBarCompact` (24 dp) is the read-only bar in the detail.
  Reminder: in M5 an in-app prompt is a 10 s `SnackBar`
  with a "Rate" action; the Android notification small icon is `ic_stat_reminder` (monochrome coffee cup).
- `action_tile.dart` (M6): `ActionTile(icon, title, subtitle?, error, navigates, onTap)` is the one settings-style
  row for navigation and actions (replaced the private `_navTile`). `navigates` adds a chevron, `error` paints the
  subtitle in `colorScheme.error` (status line of a failed backup), `destructive` paints icon and title in it (Reset local data), null `onTap` = disabled look. Subtitles wrap
  (no truncation), rows are at least 48 dp. `SettingTile` has `subtitle` for `bool` rows (choice rows keep the value
  label as subtitle).
- `progress_dialog.dart` (M6): `runWithProgress<T>(context, message, task)` shows a modal, non-dismissible dialog
  (spinner + message, back blocked, live region for screen readers), closes it in `finally` and rethrows the task's
  error. Every export, import and backup action uses it; no screen builds its own spinner dialog.
- `DateField` opens the picker for a stored date before 2000 (`firstDate` is year 2000 or the stored day, whichever is
  earlier); data is never clamped (M2 L6).
- Status colors: success stays neutral text (SnackBar), problems use `colorScheme.error` (ActionTile `error`,
  error dialogs, the destructive Replace button); amber `warning` is only for "needs attention soon" (low stock,
  notifications off). A backup error is `error`, not `warning`.
- Data page and import sheet (screens are Sergio's, S3): the data page is a `ListView` of `SectionHeader` +
  `ActionTile`/`SettingTile`; the import sheet is title, `importMadeOn`, counts joined by ` · `, the merge hint and a
  handed primary Merge (`HandedActionArea`), then the replace hint and a secondary Replace in the error color. Errors
  show in a dialog (never behind a sheet). Strings: `data*`, `export*`, `import*`, `backup*` in the ARB files
  (`importErrorUnreadable/NotBackup/Newer/TooLarge/Invalid/BrokenLink/Failed` map 1:1 to `ImportProblem`;
  `importErrorDetails` adds table and row). `csvColumn` (S1) has both locales, tested non-empty per key; its
  headers use the UI's words, units apart (R8 consistency: "Water temperature (°C)", "Blooming end (s)"; IT
  "Torrefazione", "Grado di macinatura", "Fine acqua del blooming (s)", "Versate", "estrazione" not "preparazione").


- F1 strings (D1): grinder form and list (`grinderClick*`, `grinderRpm*`, `grinderRange*`, `grinderClickRange` and
  `grinderRpmRange` joined ` · `, `unitClicks` plural over a decimal `num`, `unitRpm`, `fieldPricePerKg`), splits
  (`brewSplit*`), kit tooltips (`commonDecrease`, `commonIncrease`, `commonClear`; `commonDone` is gone), timer setting
  hints (`settingsTimerHapticsHint`, `settingsTimerSoundHint`) and the backup destination rows (`backupCloud*`,
  `backupFolder`, `backupSwitch*`, `backupTargetFolderHint`, `backupLocationHintIos`; the F1 sheet is gone). "Coffee Diary" (folder name) and "Google Drive" are never translated.
  Italian: "scatti", "giri/min", "passo", "Versata", "Fine +m:ss".

## Statistics kit (M8, `lib/features/stats/ui/`, ADR-0026; charts live in `lib/core/ui/charts/` since R22)
- **Navigation:** bottom bar is Diary · Stock · Stats · Settings (`navStats`, `Icons.insights_outlined`); the Stats tab has no FAB
  (nothing to add). The filters bar sits in the thumb zone and follows handedness.
- `core/ui/charts/chart_style.dart` (`ChartStyle.of(context)`) is the only place charts read colors and text: `bar` =
  `secondary`, `barSelected` = `tertiary`, `track` = `surfaceContainerHighest`, `grid` = `outlineVariant`, `tick` =
  `onSurface`, `band` = `tertiary` at 18 % (target band, R22), `label` = `labelSmall` in `onSurfaceVariant` with tabular figures, plus the user's `textScaler`
  (`measure(text)` gives a `TextPainter`). No hex values; light and dark follow the theme.
- `core/ui/charts/bar_chart.dart` (`BarChart(values, axisLabels, semanticLabels, selected, onSelect, formatValue, integer, band, height = 160)`):
  three gridlines (0, half, `niceCeil(max)`) with value labels on the left, bars 60 % of a slot with a rounded top,
  axis labels thinned by `labelStride` (the latest bar is always labelled), tap anywhere selects the nearest bar.
  Never mirrored (oldest on the left, like `ScoreBar`). **Semantics: one button node per bar** (label =
  `semanticLabels[i]`, `selected`, `onTap`). Pure helpers `niceCeil`, `labelStride`, `barRects` are unit tested.
  Optional `band: ({double min, double max})?` draws a soft green rectangle behind the bars (a target range, same unit as
  the values); the axis maximum always covers `band.max`; no semantics of its own (the page prints the range as a caption).
  No table fallback (the selected bar's value is also shown as text by the card).
- `core/ui/charts/range_bar.dart` (`RangeBar(min, p25, median, p75, max, height = 12)`): track min-max, box p25-p75
  (`bar`), 2 dp median tick; its own scale (one bar never compares with another); decorative (`ExcludeSemantics`).
- `widgets/stats_filters.dart` (`StatsFiltersButton({withMetric})`, `StatsFiltersSheet({withMetric})`,
  `statsActiveFilters`): the button is an app bar `FilterButton` (count = non-default period + filters); the sheet
  (`showSafeSheet`) holds the period as a `ChipsField(scroll: true)` row and `ChoicePickerField`s for method,
  roaster, process and, with `withMetric` (map only), "Colour by"; changes apply live and the sheet closes on
  dismiss, no OK (R8); "Clear filters" sits at the hand side (`HandedAlign`) and resets the period too. Shared by the Stats
  tab and the origins map through `statsPeriodProvider` / `statsFilterProvider`. Day buckets read "Tue, 3 Nov".
- `widgets/stats_card.dart` (`StatsCard(title, child, subtitle, header, emptyHint)`): 16 dp card; title is a
  semantics header; `emptyHint` replaces header and child with one muted line.
- `widgets/summary_tiles.dart` (`SummaryTiles(tiles: [SummaryTile(label, value, detail?)])`): two columns, equal
  height per row, value `headlineSmall` tabular (scales down instead of wrapping); each tile is one merged node
  via `statsTileSemantics` ("Brews: 42", "Average score: 8.4, 12 rated").
- `widgets/ranking_row.dart` (`RankingRow(label, detail?, fraction, value, caption?, onTap?)`): the average-score
  row: name (+ detail) over an 8 dp bar (`bar` on `track`, filled to `fraction`), value and caption at the end,
  at least 48 dp tall, tappable only with `onTap`.
- `formatMass` (`core/utils/mass_format.dart`; under 1,000 g as `850 g` / `18.5 g`, from 1,000 g as `1.2 kg`, rounded
  to one decimal first), `formatOneDecimal` and `formatAmount` (`core/utils/numbers.dart`; 2 decimals, no currency
  symbol), `formatCount` (`stats_format.dart`); always through `intl` with the current locale. The
  bucket/group labels (`bucketLabel`, `groupLabel`) belong to S2 because they need the S1 enums.
- Tests (no goldens): `test/features/stats/ui/` at 360x640 in EN and IT, light and dark, text scale 1.3; bars are
  checked through semantics nodes (`find.bySemanticsLabel` does not see painter nodes: walk the `SemanticsNode`
  tree) and `test/helpers/pump_kit.dart`.

## Share card and brand mark (M9, ADR-0030, ADR-0031)
- **`CoffeeMark`** (`core/ui/coffee_mark.dart`): an espresso-ink cup with a soft pill body and a cherry-red bookmark
  ribbon. `paintCoffeeMark(canvas, size, CoffeeMarkColors, {fill})` is pure (M11's tool calls it);
  `CoffeeMarkColors.of(scheme)` follows the theme, `brandLight`/`brandDark` carry paper, `mono` is for the themed icon.
  Brand hex values live only in `BrandColors` (`theme.dart`). The ribbon is the **only decorative red** in the app.
- **`ShareCard`** (`features/share/ui/share_card.dart`, body in `share_card_body.dart`): fixed `shareCardSize` 360 x 450
  (4:5), captured at `shareCardPixelRatio` 3 = 1080 x 1350. It has its own `Theme` (light or dark as picked) and
  `MediaQuery.withNoTextScaling`. The image is the card itself: a `Material` in `surface` with the app's card shape
  (`Radii.card`) filling the whole 360 x 450 box; everything outside the rounded corners is fully transparent
  (alpha 0, corners antialiased onto transparency). No backdrop, no shadow, so no margin (amended 2026-12-02,
  owner; it replaces the 2026-12-01 `outlineVariant` backdrop with `Spacing.m` margin). Size stays 1080 x 1350, PNG.
  **With a photo** (full-bleed at the top, `BoxFit.cover`, centered crop, never stretched): the text keeps its natural
  height and the band takes all the rest, never less than `shareCardPhotoMinFraction` (1/3) of the card; only then
  `FitTextHeight(shrinkWrap: true)` shrinks the text. The body is compact there: 4 dp rows, `displaySmall` score,
  the roaster on the eyebrow line, the recipe as one " · " line instead of chips, notes 1 line. **Without a photo**:
  icon circle + eyebrow, the body in a filling `FitTextHeight` (text scale 1.0 -> 0.7 in 0.05 steps, scaling only
  below that), notes 3 lines. Footer: hairline (`Spacing.s`), `CoffeeMark` 18 + app name.
  Body: title (2 lines, `headlineSmall` w600) with the score ("/10") on the right, subtitle, up to 3 lines, neutral
  recipe chips, taste line, green flavor chips (`StatusTone.positive`, `dense`), italic notes (quote icon in `tertiary`).
  Fit with Roboto: the realistic full brew card (3 lines, 6 recipe + 6 flavor chips, notes) fits at text scale 0.8 with
  photo (band at its minimum) and 0.7 without; a short coffee card keeps scale 1.0 with a larger band.
- **Preview:** the exact image (what you see is what is exported) on a lifted frame (outline + elevation shadow), so a
  card in the app's own theme stays visible. Controls are icon-only with tooltips: sun/moon toggle at the bottom with the
  switches (R3; `IconButton(isSelected)`, "Dark card"), Share (filled, primary) and Save the card (tonal, `save_alt`; its tooltip
  is "Save the card", never the forms' plain "Save" of the floppy disk) in a `HandedActionPair`; it opens
  `showPickSheet` with Gallery (`FileTransfer.saveImageToGallery`: Android MediaStore Pictures/Coffee Diary on API 29+,
  "unsupported" on 26-28 -> message + Save to... picker, no storage permission; iOS add-only `PHPhotoLibrary`) or
  Choose location... (the system Save to... picker). Photo and Notes stay labelled switches.
- **Water line (R4, ADR-0039):** under the recipe chips, when the brew has a water and the "Water" switch is on
  (default on, shown only then): `Icons.water_drop_outlined` at `Sizes.shareCardGlyph` in `tertiary` and
  "name · TDS · hardness" in `bodySmall`, one line with ellipsis. The body's fit check covers it (no new size rule).
- Tokens: `shareCardIcon`, `shareCardGlyph`, `shareCardMark`. Strings: `shareCard*` (the "+N" chip is
  `shareCardMore`, IT "Condividi card", "Anteprima della card: {title}", "Salvata in Galleria").
- The preview is `Semantics(image)` around the card; the card itself is not interactive.
### App icon and splash (M11, ADR-0031, spec m11 §2)
- **Mark:** the `CoffeeMark` (ink cup, cherry-red ribbon) on warm paper, rendered by `tool/brand` through the
  same `paintCoffeeMark` as the app: one source for the icon, splash, store graphics and share-card footer.
  Colors come from `BrandColors` (`theme.dart`); XML/JSON assets copy those values, never the other way round.
- **Android icon:** adaptive only (minSdk 26). Foreground 108 dp with the mark inside the 66 dp safe zone, so every
  launcher mask (circle, squircle, teardrop) keeps it whole; background = paper. A **monochrome** layer (same
  geometry, single color, alpha) enables Android 13+ themed icons; the ribbon is not red there by design.
- **iOS icon:** one 1024 px RGB PNG, no alpha, paper background (the OS applies the mask).
- **Splash:** paper background with the mark centered, **night paper in dark mode**, no animation, no text. Android
  12+ uses the system splash (background color only, mark from the icon); older and iOS use the mark bitmap.
  Flutter's first frame paints `surface` (same colors), so splash to app has no white flash.
- **Splash follows the app theme on Android 13+:** when Theme is Light or Dark, the app sends it on the screen
  channel (`splashTheme`) and `SplashScreen.setSplashScreenTheme` picks `LaunchTheme.Light` / `LaunchTheme.Dark`
  (explicit colors and `splash_icon` / `splash_icon_dark`, no night qualifier) for the next launches; System resets
  it. Android 12 and older and iOS have no such API: their splash follows the system theme (accepted).
- **Orientation:** portrait only on both platforms (iPhone only); no landscape layouts to design.
- **Checks:** icon readable at 48 px; mark contrast on paper and on night paper >= 4.5:1 (ink and cream roles);
  no hex outside `theme.dart` in Dart code.

### Origins map (M10, `lib/features/stats/ui/map/`, spec m10 §4.1, ADR-0026/0027/0028)
- **Colours** only through `ChartStyle`: `mapLand` = `surfaceContainerHighest`, `mapBorder` = `outlineVariant`,
  `mapScale` = five greens `lerp(AppColors.mapFew, AppColors.mapMany, 0 .. 1 in quarters)` (explicit greens, not
  seed-derived; more brews = darker in both themes; shade 1 vs land >= 1.3, selection vs every shade >= 2, pinned by
  `test/core/ui/map_colors_test.dart`), `mapSelected` = `onSurface` (ink, 2 dp outline), `mapDotOutline` = `surface`. No hex.
  Countries without brews are plain land; steps 1-2, 3-9, 10-29, 30-99, 100+ come from `mapScaleSteps`.
- **Dots:** a country with brews whose bounding box is under 6 dp at the current zoom also gets a 4 dp dot at its
  anchor (class colour, `mapDotOutline` ring); the dot is tapped with 12 dp of extra slop. `WorldMapPainter.dotsAt`
  is the one rule for paint and hit testing; dots shrink away as the user zooms in.
- **Strokes** keep their dp width at any zoom (width ÷ fit × zoom): borders of countries with data 1 dp, selection 2 dp.
- **`OriginsMap`** (`interactive: false` in the card, one label from the card; `true` on the page): in a rounded
  outlined frame (`Radii.card`, `outline`) at least half the screen high, covering it (pan for the rest), with the
  hint "Tap a coloured country" under it and **+ / − zoom buttons** (48 dp, tonal, bottom corner at the side's edge, centred
  modes included; pinch too, from the whole world (16 dp margin) to 8x). Single tap is instant (no double-tap gesture). Countries with data: shade + solid 1 dp border
  (`mapScale.last`), tappable; without data: flat `mapLand`, no border, not tappable.
- **Map page order:** map data caption, legend (follows the metric), 16 dp, framed map, 8 dp, scrolling list. The
  app bar `StatsFiltersButton` opens the sheet: period (shared with Stats), colour by (brews, coffee used, coffees,
  average score), method, roaster, process.
- **Collapsing map (rc.7):** expanded 55 % of the body; scrolling the list down shrinks it to 30 % (at least
  4 x 48 dp, so the zoom buttons and the hint fit), scrolling back over the first rows grows it; any touch on the
  map animates it back (`Durations.medium1`). Zoom, pan and selection survive (`MapViewController` on the page).
- **Semantics:** one button node per country with brews (24 dp at its anchor, `mapCountrySemantics`, `selected`);
  the list under the map is the full accessible reading.
- **`MapLegend(metric)`**: the metric name plus five swatches with the metric's ranges (`MapMetric.steps`),
  wrapping at large text; one label (`mapLegendScale`). `MapScaleSwatch(shade)` is the one swatch, reused by the country rows.
- **Attribution:** `mapAttribution` caption (`bodySmall`, `onSurfaceVariant`) first on the map page, above the legend.

## QR card, generated label and swatches (R15, ADR-0051, ADR-0052)
- **`CoffeeLabelArt`** (`core/ui/coffee_label_art.dart`): the "label" picture of a coffee without a photo, drawn on
  the fly from `CoffeeLabelData` (name, roaster, origin, `LabelColor`), never stored. One widget, layout by size:
  **compact** (shortest side < 96 dp, Stock thumbnail: up to two initials, 38 % of the side), **band** (width/height >
  1.8, share card: text left, mark right, name 2 lines), **full** (detail, import preview: hairline inner frame like a
  paper label, small mark top right, origin / name up to 3 lines / roaster, centred). It is a picture: fixed sizes,
  `MediaQuery.withNoTextScaling`, text shrinks (`FittedBox.scaleDown`) and never overflows. Only the swatch colours:
  all text in full ink (alpha would break the 4.5 : 1 rule on Terracotta and Forest); alpha only on the hairline and
  the mark's cup. It keeps its colours in light and dark, like a photo.
- **Swatches** (`labelSwatchOf` in `theme.dart`, the only place of their hex values): Paper `#F3EADB`, Latte `#E3CBA8`,
  Ochre `#D9A441`, Sage `#BCC9A8`, Sky `#BCCFD8` (all Carta ink), Terracotta `#9E4F37`, Forest `#4D6B3F` (paper ink),
  Espresso `#2B1E18` (night ink). **Rule: ink on background >= 4.5 : 1 for every swatch** (measured 5.42 to 13.52;
  `coffee_label_art_test.dart` checks the table). Names: `labelColorName` (EN Paper... Espresso, IT Carta, Latte, Ocra,
  Salvia, Cielo, Terracotta, Bosco, Espresso); "Automatic" is `labelColorAuto`.
- **Fallback slot:** `PhotoField.fallback` / `PhotoThumb.fallback` replace the empty/broken state; `PhotoThumb.file` is
  nullable. A screen never builds a second picture widget; the coffee form passes no fallback ("Add a photo").
- **`QrCodeView`** (`core/ui/qr_code_view.dart`): QR of `data` with the `qr` package, level H, quiet zone 4 modules, dark
  modules as one `Path` (horizontal runs merged, anti-alias off), module size floored to whole physical pixels at
  `snapRatio` and centred. Centre knockout of the odd number of modules >= 22 % of the side (>= 8 modules from every
  edge, so never on a finder), the mark's own silhouette (`coffeeMarkSilhouette()`:
  saucer, cup, handle as a filled disc, ribbon, one source shared with `paintCoffeeMark`) grown by a 1.0-module band
  (`knockoutMargin`, miter joins so the cup's corners stay), filled with paper over the modules; `paintCoffeeMark` at
  80 % inside. A thin line in the mark's accent (the ribbon's red, `markColors.accent`) runs along the band's outer
  edge: 0.25 module wide (`outlineWidth`), drawn as a stroke of `knockoutMargin + outlineWidth` under the paper band,
  so it sits outside the clear band and never over the mark (owner, 2026-12-04). No text, colours = arguments.
- **`QrCard`** (`features/share/ui/qr_card.dart`): 360 x 360, captured at `qrCardPixelRatio` = 1181 / 360 = 1181 x 1181 px
  (600 dpi: 5.0 x 5.0 cm printed at native size). Own theme, no text scaling, rounded surface card with transparent
  corners. Always dark code on a light paper tile (`BrandColors.ink` on `paper`): light = tile blends with the card,
  dark = light tile in a night-paper frame (inverted codes are not read by every scanner). No name or roaster under
  the code (owner). Semantics: `coffeeQrSemantics(name)` on the preview.
- **`CardFrame`** (`card_preview_parts.dart`): the preview frame of every share card. Outline (`ShapeDecoration`) and
  elevation shadow use the card's `shape` (default `cardTheme.shape`, same for both cards) over a transparent
  `Material`, so no square corner shows around a rounded card, in light or dark (owner, 2026-12-04).
- **Share card band:** `ShareCardData.label` fills the image band when there is no usable photo (same min-height rule
  as the photo); `hasImage` = photo or label; the "Photo" switch is now "Image" (`shareCardPhoto`), and
  `ShareCardOptions.link` + `shareCardLink` ("Import link") is the coffee card's switch (default on).

## Water judgement (R5, ADR-0040)
- **Verdict chip:** a `StatusChip` with `waterVerdictTone` (`water_labels.dart`): Excellent and Good positive, Light
  neutral, Only for blending warning, Not recommended danger, Not enough data neutral. Full label
  (`waterVerdict`) in the water form and the "?" sheet; short label (`waterVerdictShort`: "Blend only", "Avoid") as a
  `dense` chip in `EntityRow.trailing` of the waters list (no chip for "Not enough data"; the subtitle is one line so
  it never pushes the chip). The water picker shows the full label plus the first fact as the tile's second line
  (`showChoiceSheet(subtitleOf:)`, the same wrapping subtitle as `showPickSheet`).
- **Form readout:** the derived lines (`bodySmall`, `onSurfaceVariant`, now with "TDS meter ≈ … ppm"), then one
  row: "For coffee" (`bodyMedium`), the chip, the kit "?" (`HelpButton`, 48 dp, tooltip "How is this judged?").
  The row is always shown. A preset water shows a `bodySmall` / `onSurfaceVariant` hint under the Analysis header.
- **Judgement sheet** (`showSafeSheet`, drag handle, scrollable, `Spacing.m` sides, `Spacing.s` between blocks):
  `titleLarge` title; the verdict chip and one `bodyMedium` line per measure ("Hardness 65 mg/L CaCO₃ · Excellent"),
  plus the "not enough data" meaning when unjudged; intro; `titleMedium` headings (semantic headers) Ranges, Levels,
  Why, Sources. Ranges: per measure a `titleSmall` name + unit and
  one row per band (range left, level right, `bodyMedium`), built from `WaterMetric.bands` only, so no threshold is
  in an ARB string. Levels: label (`titleSmall`) + meaning (`bodyMedium`). Why and Sources: `bodyMedium` paragraphs,
  sources one per line in `onSurfaceVariant`.

## Edge-safe margins (owner, 2026-12-04)

Curved and rounded displays cut what sits near the corners and side edges. `Spacing.edgeSafe` (24 dp, = `Spacing.l`) is the
minimum horizontal distance of a button, link or label from the screen's left/right edge. `HandedActionArea` (bars, sheet
actions, timer) pads by it, `HandedFabLocation` keeps every FAB that far from the edge, and sheet text beside such an
action uses it too (the found-backup, import and reset sheets: title, body and hints). Left/right handedness still anchors at that margin, not at the edge. The
bottom is handled by `SafeBottom`. Left as they were: full-width list rows and fields (16 dp page padding, text not cut)
and `HandedAlign` inline text buttons (inside the page's own padding, label starts 12 dp further in).

- Remove-grams sheet (R17): one labelled action button ("Remove" / "Togli") in `HandedActionArea` below the scrolling fields, so it sits at the hand side, edge-safe and stays visible with the keyboard up; more than what is left only warns (warning colour helper). `BagHistoryTile` is the one history row for brews and removals (icon, title, date and time, optional menu).

## Year card (R19)

`features/share/ui/year_card.dart`: share-card box (360x450, Carta light/dark, transparent corners, no text scaling), heading, up to 3x2 stat tiles (brews, coffees, origins, roasters, kg, average), best coffee, top method (icon + %), countries ("A, B, C +N"), spend and cost per cup, 12-bar month strip (busiest highlighted), shared `ShareCardFooter`. Missing values are left out. Input: `YearCardData` (formatted strings).

## Suggestions (R22, spec r22 section 5)

- `suggestIcon` (`Icons.lightbulb_outline`, `icon_action_button.dart`): a plain app-bar `IconButton` (tooltip "Suggestions"),
  the same size as every other app-bar icon; on the brew detail it replaces the Brew again icon (which stays in the menu),
  on the coffee detail it follows the favourite star. Also the empty-state icon of the page.
- Page (`features/brew/ui/suggestions/`): app bar Back, title, `HelpButton`; no FAB. Body is a `ListView` (16 dp): header
  (coffee names, method icon + name, or `ChoiceChip`s with 2+ methods), the suggestion `Card`, the times chart, the trials.
- Suggestion card, top to bottom: overline (`labelMedium`, muted), headline in words (`titleMedium`), dial line (`bodySmall`,
  `onSurfaceVariant`, "da 26 a 24 · Il resto uguale"), "Perche: ..." (`bodyMedium`), notes (`bodySmall`), confidence
  `StatusChip` (high positive, medium secondary, low neutral), then `HandedButtonBar`: "Rifai cosi" (filled, with
  `brewAgainIcon`) at the hand side, "Com'era?" (text button) only while the newest trial has no rating. Words first, numbers second.
- Times chart: `SectionHeader` + `BarChart(band: target)` of the last 8 timed trials (m:ss, fixed height), caption
  `suggestBandGeneric` / `suggestBandPersonal`; hidden with fewer than 2 timed trials.
- Trials: `CappedList(cap: 5)` of `ListTile`s, newest first; trailing = score with a small positive up arrow when it beat
  the previous scored trial (semantics `suggestScoreUp`), else the quick-taste `StatusChip`.
- Quick taste sheet = `showChoiceSheet` (title "Com'era?", five options with a one-line hint each, "Non indicato" first
  only when one is set). Full-width tiles, no new widget. Choices: Aspra / Amara / Vuota / Piatta / Buona (EN Sour / Bitter /
  Weak / Flat / Good). Never a note that blames the coffee (owner).
- Method form: `ChipsField` "Suggerimenti: come estrae" with None / A caduta / Infusione (EN None / Flow-through / Immersion).
- Strings: `suggest*`, `quickTaste*`, `methodStyle*`, `brewAgainChange`; ICU `select` for direction, basis, level, taste, style;
  `hasTime` is "yes"/"no" and `low` is "yes"/"no" (String placeholders). Italian uses "estrazione", "Blooming", "A caduta"
  (never "Percolazione" for the family).
