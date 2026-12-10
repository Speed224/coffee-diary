# R21 — One height for the add button, origins map zoom (spec)

Owner: **Arturo** · Owner queue 2026-12-10 (mockup A + camera variant 1) · Branch `feat/r21-fab-height-map-zoom`
(off `main` 7e3dd6c) · No ADR · No schema change · No new dependency, no permission.

Owner decisions: `docs/OWNER_DECISIONS.md` → "Add button placement (2026-12-10)" (binding) and the queue entry in
`docs/ROADMAP.md`. Origins: "il fatto che tra pagina è su altezze diverse"; map: "non un taglio così preciso".

How each golden rule applies:
- **Offline:** UI only.
- **Reuse:** one FAB location class with a `lift` parameter. One floating-action scaffold for every pushed page:
  `EntityListPage` and the coffee detail stop building their own `Scaffold` + FAB. One bottom bar widget
  (`BottomSearchBar`) gains an `actions` slot. No Stock-only row widget. `HandedFabGroup` is deleted (no user left).
- **Lightweight:** net code removal (`HandedFabGroup`, `fabAxis`, `fabStackClearance`).
- **Exportable:** no persisted field changes. The export format and import are untouched (golden rule 4).
- **Localized:** no new strings (tooltips reuse `stockAddCoffee`, `stockAddFromPhoto`, `mapZoomIn`, `mapZoomOut`).
- **One-hand:** this is the point of the round.
- **Metric:** n/a.

## 0. Decisions (FH = FAB height, MZ = map zoom)

"Owner" = binding owner decision. "CD" = **coordinator/architect decision (to validate)**.

| # | Decision | Source |
|---|---|---|
| FH1 | Every floating primary action sits at **one distance from the screen bottom**: the Diary tab's, i.e. `inset + Sizes.navBar (80) + 16` to the FAB's bottom edge (`inset` = system bottom inset). Pages without a navigation bar lift their FAB by `Sizes.navBar`. | Owner |
| FH2 | Mechanism: `HandedFabLocation(x, lift:)`. The shell (which has the bar) uses `lift: 0`. Every pushed page uses `lift: Sizes.navBar` through `FloatingActionScaffold`. `Sizes.navBar` is also the theme's `NavigationBarThemeData.height`, so the two never drift. | CD |
| FH3 | **Stock: no Scaffold FABs.** The camera and the + live inside the tab's bottom bar: one row = search field · camera (small) · +, toward the hand side, mirrored for the left side. Nothing above the +. | Owner (row) + CD (inside the bar, not FABs) |
| FH4 | **Centred modes on Stock:** the row keeps its side's order with the + at the side's edge (`Spacing.edgeSafe`), the same x as left/right. It does **not** use the 40 / 60 % anchor: at 360 dp that would leave the field ~90 dp wide, unusable. The Diary +, forms' Save etc. keep the anchor. **Owner to validate:** on Stock in centre-left / centre-right the + sits ~100 dp further out than on Diary. | CD |
| FH5 | **While typing** in the Stock search, the camera and the + hide and the field takes the whole row (it rides on the keyboard as today; the navigation hides as today). This matches `FloatingActionScaffold`: an action floating on the keyboard reads as "confirm this field". | CD |
| FH6 | **Stock without coffees:** no field, no frame. The camera and the + stay at exactly the same place, so the empty tab looks like Diary. | CD |
| FH7 | Lists end clear of the buttons with one rule (§A.3). Record menus keep opening above the buttons: they are root-navigator popups, so this is unchanged and needs no code. | CD |
| MZ1 | The + / − map zoom buttons sit at the **side's edge** (bottom-left or bottom-right of the frame), never near the centre. Centre-left → left, centre-right → right (`HandedLayout.leftSide`, the `HandedAlign` rule). | Owner (side) + CD (centred modes) |
| MZ2 | **Min zoom** = the whole world inside the frame with a **16 dp margin** (`mapFitMargin = Spacing.m`) on its tighter axis. Zoom 1 stays "covering" and is still the first view. Max stays 8. | Owner (allow zoom out) + CD (margin) |
| MZ3 | **Pan bounds**, per axis: when the scaled map is smaller than the frame on an axis, it is centred on that axis (no pan). Otherwise its edges never come inside the frame (today's rule). No blank band beyond the map at any zoom. | CD |
| MZ4 | **Button steps:** zoom levels are `min · 1 · 2 · 4 · 8`. − from 1 (or below 1) goes to min. + from below 1 goes to 1. Above 1, steps are ×2 / ÷2, never crossing 1. − is disabled at min, + at 8. Pinch reaches any value in [min, 8]. | CD |

## Part A — one FAB height (Dario)

Files (only Part A touches them): `lib/core/ui/tokens.dart`, `theme.dart`, `handed.dart`,
`floating_action_scaffold.dart`, `entity_list_page.dart`, `search_field.dart`, `lib/app/app_shell.dart`,
`lib/features/stock/ui/widgets/stock_search_bar.dart`, `lib/features/stock/ui/stock_screen.dart`,
`lib/features/stock/ui/coffee_detail_screen.dart`, `docs/DESIGN.md` (all of it, map line included, see §C).

### A.1 Tokens and theme
- `Sizes.navBar = 80`: the bottom `NavigationBar` height without the system inset. Pages without the bar lift their FAB
  by it.
- `theme.dart` → `NavigationBarThemeData(height: Sizes.navBar, …)`. Material 3's default is also 80, so nothing moves.
  The existing "as tall as a plain NavigationBar" test keeps passing.
- Delete `Sizes.fabStackClearance` (no stacked FAB any more). `Sizes.fabClearance` (88) stays: the list padding under a
  FAB that floats above the navigation bar (Diary).

### A.2 Location
`HandedFabLocation(this.x, {this.lift = 0})` in `handed.dart`. Keep `==`/`hashCode` over both fields.
`getOffsetY` lifts the plain float position and still lets a SnackBar or bottom sheet push the FAB higher:
```
final fab = g.floatingActionButtonSize.height;
final margin = max(kFloatingActionButtonMargin,
    g.minViewPadding.bottom - (g.scaffoldSize.height - g.contentBottom) + kFloatingActionButtonMargin);
return min(super.getOffsetY(g, adjustment), g.contentBottom - fab - margin - lift + adjustment);
```
With `lift: 0` this equals today's location.
- `HandedLayout.fabLocation` (unchanged, lift 0): scaffolds with a navigation bar, i.e. only `AppShell`.
- New `HandedLayout.pageFabLocation` = `HandedFabLocation(alignment.x, lift: Sizes.navBar)`. This is valid because
  every pushed page is a top-level route above the shell (`router.dart`: the branches hold only the four tab roots),
  so no pushed page shows the navigation bar. A future in-branch route with a FAB would need `fabLocation`.
- Delete `HandedFabGroup` and `HandedLayout.fabAxis` (their only user is the shell).

### A.3 One scaffold for pushed pages, one clearance
- `FloatingActionScaffold`: location `bottomNavigationBar == null ? hand.pageFabLocation : hand.fabLocation`.
  `clearance(context)` = `Sizes.fabClearance + Sizes.navBar + MediaQuery.paddingOf(context).bottom` (168 + inset).
  `FormPage`, brew detail (Rate), scan review, water review, coffee import and the scan review parts follow
  automatically.
- `EntityListPage.build` → `FloatingActionScaffold(appBar, body, action: onAdd == null ? null : AddFab(...))`. The
  closing sliver is `onAdd == null ? Sizes.fabClearance : FloatingActionScaffold.clearance(context)`. Diary has
  `onAdd == null` (the shell's FAB is above its nav bar), so it keeps 88. This also fixes today's under-clearance on
  3-button phones: the sliver never added the inset.
- `coffee_detail_screen.dart` → `FloatingActionScaffold(action: AddFab(coffeeAddBag))`. The `ListView` bottom padding
  becomes `FloatingActionScaffold.clearance(context)`.
- After this, `floatingActionButtonLocation` appears in exactly two places: `AppShell` and `FloatingActionScaffold`.
  Check with `grep -rn floatingActionButtonLocation lib`.

### A.4 Stock row
- `BottomSearchBar` (`search_field.dart`) becomes a `ConsumerWidget` with two new parameters:
  - `actions: List<Widget>` (default `[]`), listed **inner → outer** (`[camera, +]`).
  - `search: bool` (default `true`).

  Layout: `ActionBarFrame` › `SafeArea(top: false, bottom: false)` ›
  `Padding(horizontal: Spacing.edgeSafe, vertical: Spacing.m)` › `Row(spacing: Spacing.s,
  crossAxisAlignment: center)` of `[Expanded(SearchField, key: ValueKey(#search)), ...actions]`. The row is in
  physical LTR, reversed for `leftSide`. Each child gets the ambient `Directionality` back (as `HandedActionPair`).
  The key keeps the field's focus when the actions leave.
  - `search: false`: no frame, no field (an `Expanded` empty box in its slot), the same padding, so the + keeps its
    place (FH6).
  - At default text scale the row is 56 dp high (field 56, + 56, camera 48 touch target), so the bar is 88 dp. The +
    bottom is then 16 dp above the navigation: Diary's height.
  - Widths at 360 dp: field = 360 − 2·24 − 56 − 48 − 2·8 = 192 dp.
- `StockSearchBar({List<Widget> actions = const []})`. With coffees: `BottomSearchBar(hint, controller, onChanged,
  actions)`. Without coffees: `BottomSearchBar(search: false, actions)`. (`stockHasCoffeesProvider` as today.)
- `app_shell.dart`:
  - `_Destination.bottom` becomes `Widget Function(List<Widget> actions)?`. Stock:
    `bottom: (actions) => StockSearchBar(actions: actions)`.
  - The shell builds `actions = typing ? [] : [if secondary: IconFab(small, camera), AddFab(+)]`. It passes them to
    the tab's `bottom` when there is one. Otherwise the `AddFab` goes into the Scaffold FAB slot as today (Diary).
  - The FAB slot is `SizedBox.shrink()` on tabs with a `bottom`.
  - `_ShellAction.secondary` stays (data). Update the comments ("under the FABs" → "holds the tab's buttons").
- `stock_screen.dart`: the list's bottom padding `Sizes.fabStackClearance` → `Spacing.s`. Nothing floats over the list
  any more.

### A.5 Acceptance (Part A)
- At 360×780 with a bottom inset of 24 and of 48: the bottom edge of Diary's +, Stock's + (with and without coffees),
  the Settings › Grinders +, the coffee detail's +, the new-coffee form's Save and an unrated brew's Rate are all at
  the same y (±0.5 dp) at default text scale. Their x matches per handedness, except Stock in the centred modes (FH4).
- Stock, right / centre-right: physical order field · camera · +, the + right edge at `width − 24`. Left / centre-left
  mirrored. No button above another. Camera and + are vertically centred on the field.
- Typing in Stock: camera and + gone, the field spans the row above the keyboard, focus kept (left and right side). The
  keyboard closes → the buttons are back.
- No list row ends under a button: the last Stock card ends above the bar; the last row of a settings list and of a
  form ends above the lifted FAB.
- A SnackBar on a pushed page never covers the FAB (FH2 formula).
- Long-press menus on the last Stock card open above the row (the existing "record menus" test, unchanged).
- `grep -rn "HandedFabGroup\|fabAxis\|fabStackClearance" lib test` → nothing.

## Part B — origins map zoom (Sergio)

Files (only Part B touches them): `lib/features/stats/ui/map/origins_map.dart`, `map_zoom_buttons.dart`.
`world_map_painter.dart` needs no change: strokes are `1 / (fit × zoom)` and dots use `fit × zoom`, both valid
below 1. Do not edit `lib/core/ui/` (Part A owns it).

### B.1 Pure functions (top level in `origins_map.dart`, unit-testable)
- `const double mapFitMargin = Spacing.m;`
- `double mapMinZoom(Size viewport, Size child)` = `min(1, min((vw − 2m) / child.width, (vh − 2m) / child.height))`.
  `child` is the covering-fit size (as today). Result in (0, 1].
- `double mapNextZoom(double zoom, {required bool zoomIn, required double min})` (MZ4, ε = 0.01):
  - zoom in: `zoom < 1 − ε ? 1 : math.min(zoom × 2, mapMaxZoom)`
  - zoom out: `zoom > 1 + ε ? math.max(zoom / 2, 1) : min`
- `Offset mapClampTranslation(Offset t, double scale, Size viewport, Size child)`, per axis (MZ3): if
  `child × scale <= viewport` then `(viewport − child × scale) / 2`. Otherwise
  `t.clamp(viewport − child × scale, 0)`. This replaces the inline clamps in `_show`, including the rc.10 "cap the
  lower bound at 0" guard, which the per-axis branch covers.

### B.2 Wiring
- `MapViewController` also stores `_child` (set in `_layout` next to `_viewport` / `_fit`). It overrides
  `set value(Matrix4 m)`: when `_viewport`/`_child` are known, it rebuilds `m` with the translation from
  `mapClampTranslation` (scale untouched), then calls `super.value =`.
  `InteractiveViewer` writes every pan, pinch and fling through this setter, so the bounds hold in gestures too.
  `_show` relies on it.
- `InteractiveViewer`: `minScale: mapMinZoom(viewport, child)`,
  `boundaryMargin: const EdgeInsets.all(double.infinity)`. With the default zero margin, `InteractiveViewer` refuses
  any scale under the covering one (`_matrixScale` clamps to `viewport / boundaryRect`), which is why `minScale: 1`
  crops today. Infinite margins must be all four sides (SDK assert).
- `_zoomBy` → `_show(mapNextZoom(_zoom, zoomIn: …, min: minZoom), focus, …)`. `onZoom` passes the direction instead of
  a factor. `mapZoomStep` goes if unused.
- `_layout` after a resize: keep the zoom but raise it to the new `mapMinZoom` if below. The collapsing map's 30 %
  frame has a larger min than the 55 % one.
- `_place` (first view) unchanged: zoom 1, centred on the data.
- Buttons: replace the `Align(Alignment(handed.alignment.x, 1))` with
  `Positioned(left: 0, right: 0, bottom: 0, child: HandedAlign(child: Padding(all: Spacing.s, MapZoomButtons)))`.
  This puts them at the side's edge, centred modes included. The empty part of the strip lets taps through to the map
  (`Align` does not hit-test itself). Frame padding 16 + 8 keeps them 24 dp from the screen edge (`edgeSafe`).
- `MapZoomButtons` gains `required double minZoom`. − is enabled while `zoom > minZoom + 0.01`.
- The card map (`interactive: false`) is untouched.

### B.3 Acceptance (Part B)
- Centre-left and left: the buttons' left edge is 8 dp inside the frame's left edge. Centre-right and right: mirrored.
- From the first view, one − shows the whole world inside the frame with ≥ 16 dp around it on the tighter axis,
  centred, and − is disabled. + returns to 1, then 2, 4, 8.
- At min zoom, dragging does not move the map. At zoom 1 nothing blank shows beyond the map edges (as today).
- Taps hit the right country at min zoom (hit testing is in child coordinates, so no change is expected).
- Collapsing and expanding the map at min zoom keeps the whole world visible, never below the new min.

## Tests (Tommaso, lean: rewrite before adding)
1. `test/app/app_shell_test.dart`: **rewrite** "Stock FABs at 360 dp … a column at the edges" as "Stock row at 360 dp".
   It covers order per handedness, + at the side's edge in all four modes, and one row. **Adapt** "Stock search … under
   the FABs" to "buttons in the bar, hidden while typing, focus kept". Keep the loop and the existing typing part.
2. One new widget test (`test/core/ui/` or the shell file): "one FAB height". Diary + vs Stock + vs the new-coffee form's
   Save, with inset 24, at the same bottom y (A.5 first bullet; two or three pages are enough).
3. `test/features/stats/ui/map/origins_map_test.dart`: one unit test group for `mapMinZoom` / `mapNextZoom` /
   `mapClampTranslation`, including the rc.10 rounding case (child a hair under the viewport). **Extend** the
   existing zoom-button test: after 8→4→2→1, one more − reaches min and disables −; the painted map is inside the
   frame. Add a button-position check for centre-left and centre-right in the same test.
4. Existing tests to re-run unchanged: `handed_test.dart` (the fabLocation y is unchanged at lift 0),
   `sheet_over_shell_test.dart`, `origins_map_screen_test.dart` (collapse).

Run `flutter test test/app test/core/ui test/features/stock test/features/stats/ui/map` while working. Run the full
suite once before review.

## C. Docs to update in the same change
- **Dario, `docs/DESIGN.md`:**
  - One-hand layout: drop the `HandedFabGroup` exception paragraph. Add FH1/FH2/FH4.
  - Component kit: `HandedFabLocation(x, lift)`, `pageFabLocation`, `BottomSearchBar(actions, search)`, and the
    `FloatingActionScaffold` clearance (168 + inset). Fix "`Sizes.fabClearance` is the bottom padding of lists".
  - `FormPage` "FAB margin above the system inset" → lifted by `Sizes.navBar`.
  - M7 "Stock tab: a small secondary FAB … stacked above" → the row.
  - `search_field.dart` paragraph.
  - The origins map line: "+ / − … bottom corner at the side's edge; zoom from the whole world (16 dp margin) to 8×".
- **Coordinator, `docs/OWNER_DECISIONS.md`:**
  - Drop "queued — not built yet" from "Add button placement".
  - Replace the R3/R5 line "in centre-left / centre-right the two Stock FABs sit on one row, at the edges they stack in
    a column" with a pointer to it.
  - Add the map zoom line (MZ1/MZ2) and FH4 once the owner validates.
- **Arturo (docs pass):** `docs/PRODUCT.md` G7 "Pinch/drag zoom 1×–8×; double-tap zooms 2.5×" → "whole world (with
  margin) to 8×; + / − at the side's edge; no double-tap".
- **Carlo:** CHANGELOG, ROADMAP (queue entry → done).

## Owner questions (validate on the emulator)
1. FH4: in centre-left / centre-right, Stock's + at the side's edge rather than at the Diary anchor. The alternative is
   the anchor with a ~90 dp search field.
2. FH5: camera and + hidden while typing a search.
3. MZ2: a 16 dp margin around the whole world at min zoom. MZ4: one − from the first view jumps straight to the whole
   world.
