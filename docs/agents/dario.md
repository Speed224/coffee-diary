# Dario — Designer memory

Agent definition: [.claude/agents/dario.md](../../.claude/agents/dario.md).
Append dated bullets. Keep it under ~100 lines; Carlo prunes it (pass 2026-12-04: merged by theme, per-milestone diary dropped).

## Kit and theming
- Build from a base `ThemeData`; derive text styles from it, never bare `TextStyle`. `ColorScheme.fromSeed(...).copyWith(...)` per scheme as module-level finals.
- Shared appLocalizationsDelegates live in `l10n.dart`; use `[AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates]`.
- Colours: `AppColors.warning` (amber, low stock) and `AppTheme.colorsOf(context)`; red is reserved. Dark SegmentedButton/SearchBar themed from scheme roles.
- Tint an `InputDecoration` from the theme's own border (`copyWith(borderSide:)`); no hex in widgets.
- Opacity-faded text: contrast = lerp(page, text, op) on lerp(page, fill, op), light and dark.
- Label text stays in full ink on every swatch: alpha on text drops Terracotta and Forest below 4.5:1; alpha only for hairlines.
- Translucent parts compound alpha: draw parts opaque inside an inner `saveLayer` whose Paint carries the alpha.
- Pickers: `showChoiceSheet<T>` returns a record `(value: v)?` so null options are selectable; it inserts an off-preset `selected` and sorts only `Comparable`. `showPickSheet` (no current value) is a separate entry point on the same private sheet, never a sentinel.
- One private `_ChoiceSheet` serves single and multi; results travel as private `_Single`/`_Many` so dismiss stays null.
- Dismiss-as-confirm sheets keep the selection in a holder written on every change; read it after the sheet closes (barrier, swipe and Back alike).
- Searchable sheet: list on top, Add tile and search field at the bottom, `mainAxisSize.min`, viewInsets padding.
- Async create in a sheet: catch `on Exception`, SnackBar with `commonSaveError`, keep the sheet open.
- `SettingTile<T>` dispatches on `value is bool`.
- Icon-only buttons: check `core/ui/icon_action_button.dart` first; Rita's R6 rule: every button except Save/Add keeps its text. A size class is a token (`Sizes.pillIcon`).
- `IconButton` is 40 dp visually: set `BoxConstraints(minWidth/minHeight: 48)` when a spec checks the touch size.
- Picture widgets ignore text scale and shrink text (`FittedBox.scaleDown` over a fixed-width column). A factor that hides shrinking must be measured.
- Chips inside captures: a captured widget carries its own `Material` (Chip asserts outside a Scaffold); key the captured subtree per option set so animations start final.

## Forms and keyboard
- `FormPage` (SingleChildScrollView + Column) instead of a lazy ListView (off-screen validators skip). It clears dirty before `onSave` and restores it in `finally` unless the save completed.
- `FormPage(expand:)` gives the view a bounded height; `centered` is `ConstrainedBox(minHeight)` inside the scroll view.
- Scaffold shrinks `body` above the keyboard but never lifts `bottomNavigationBar`: keep primary action areas in the body Column, or read `MediaQuery.viewInsetsOf` in bars.
- Bars pinned above the keyboard shrink to one row (timer bar compact, 72 dp); never hide a running timer.
- iOS number/decimal pads have no Done key: dismiss on outside tap and scroll drag in the kit.
- `FormField` that follows an outside value: a subclass that calls `setValue` in `didUpdateWidget` (`didChange` marks the Form dirty).
- `ListTile` with null `onTap` still looks enabled: pass `enabled: onTap != null`.
- `HandedActionPair`: in a `Row(mainAxisSize.min)` each Flexible gets a share: a big action gets a higher flex and non-action widgets stay unflexed. Its cells are `Directionality(ltr)` for the physical order with the text direction restored inside each.
- Keyboard-only layouts: probe 360x640 with viewInsets, EN and IT longest labels, every timer state, three handedness values.
- Edits to the same screen in parallel: a kit widget that needs a type from another branch uses a local stub, reverted before commit.

## Handed, one-hand and layout
- Secondary button comes first for right and centre layouts: tests tap by text or icon, never `FilledButton.first`.
- Handed mappings belong in `HandedLayout`; a `switch (field.input)` exists by design for controls and for text (DESIGN.md).
- Nav bar: `Directionality(ltr)` around the NavigationBar; tab order by handedness.
- "Constant height" cards: probe every second of a run (+5 s), EN and IT, text scale 1.0 and 1.3, longest content.
- Two `Expanded` halves + `ClipRect` + `OverflowBox` + `ShaderMask` fade for a fixed list around one card; edge fades also fade cards that end inside the band.
- Lists merging per-section slivers: repeated ids give duplicate keys; drop keys on stateless children.
- A live-region node holds only text that changes with the step; per-second and time-changing text stays out.
- A guided step card in four levels (`GuideStepCard`, `GuideLevel`); reserved slot heights + `AnimatedSwitcher` (220 ms) keep the now card still.
- Shared bottom margin helper changes affect every bottom bar: run the full suite.
- Grouped sheets: `groupOf` on the sheet plus one `catalogGroupLabel`; null group = no header.

## Text and l10n
- Write ARB blocks by script (EN with `@` metadata and placeholders, IT without metadata, same keys); `ensure_ascii=False`, indent 2.
- ICU `select` messages: `other{}` and a `key` String placeholder; typographic apostrophes (’) in ARB text.
- `catalogLabel` falls back to the raw key when the select yields ''; the kind -> ARB switch lives in `catalog_labels.dart`.
- Plural "Off": ICU `=0{...}` works in both languages; IT says "Disattivato".
- `DateField` floor: year 2000 unless stored data is earlier; never clamp stored data.
- `ImportProblem` maps 1:1 to the `importError*` strings; switch over the enum once.
- Italian: "Nessuna X, nessuna Y" lists; no "Non c'è … nessuna" mix. The owner's word wins ("Blooming"). Keep privacy text identical in meaning between ARB and `docs/store/privacy-policy.html`.
- Added strings beyond the spec list (min-only price, Done) are fine; note them in the hand-off.

## Semantics and tests
- Painter semantics need `textDirection` on `SemanticsProperties`. `CustomPainter.semanticsBuilder` nodes are found by walking `tester.getSemantics`, not `find.bySemanticsLabel`.
- `Semantics` with `onIncrease`/`onDecrease` needs `value`, `increasedValue` and `decreasedValue` all empty or all set.
- Test buttons via `node.flagsCollection.isButton` (`hasFlag` deprecated); `isSemantics(...)` replaces `containsSemantics`.
- `Semantics(excludeSemantics: true)` around an InkWell drops the tap: probe `hasAction(tap)`. A HelpButton in a SwitchListTile title merges into the switch.
- Tap detection: Material Slider acts at tap-down (100 ms); `tester.tap` misses it.
- Kit tests via `pump_kit` compile the whole app: a teammate's half-written file breaks them transiently; retry.
- Fonts: tests draw with Ahem (≈1 em per glyph). Use `test/helpers/real_font.dart` (SDK Roboto) for layout checks; a silent fallback hangs, so loaders fail loudly in `setUpAll`.
- Image.file errors resolve only in real async time: loop `runAsync(delay)` + `pump`, or test the fallback with `file: null`.
- Fixed-size card in a test: `tester.view` 400x500 at dpr 1 with `Align(topLeft)`.
- Stats kit takes enums/providers as parameters (`PeriodBar<T>`, `RankingRow`) so UI lands before the data layer.
- Integer axes: even max (niceCeil); dispose TextPainters from `ChartStyle.measure`.
- Chart and map painters take colours only via `ChartStyle`.

## Platform and assets
- Painter for QR: merge horizontal dark runs into one non-AA `Path`, snap module size and offset to physical pixels at the capture ratio; verify with zxing2 on a captured boundary (composite transparent corners on white first).
- Preview frame around a rounded, transparent card takes the card's shape (`ShapeDecoration` outline, shadow via a transparent `Material`); a square frame shows light corners in dark mode.
- Rounded knockout in a module grid: skip modules whose four corners lie inside the rounded rect; radius 30 % of the side still decodes.
- Brand: one `paintCoffeeMark` painter; icons, splash and store PNGs rendered by `flutter test tool/brand` and committed. Splash uses explicit `_light`/`_dark` colours, no night qualifiers.
- Reusing a painter from another branch: `git show <sha>:<path>`, leave out binaries.
- `sed -i` needs `''` on macOS; use python for multi-file renames. Never `dart format lib` on a shared checkout: pass explicit paths.
- Print-label sizes: 5×5 cm at 600 dpi = 1181 px (ADR-0051).
- 2026-12-04: Side-edge safety is a token, `Spacing.edgeSafe` (24 dp): put it in `HandedActionArea` / `HandedFabLocation`, never per screen; tests assert `edgeSafe`, not literal 16.
- 2026-12-04: In a widget test, `result?.add(await show(...))` skips the `await` (and the sheet) when `result` is null; await into a local first. Call `usePhoneView` before `pumpApp`, not after, or taps hit the old layout.
- 2026-12-04: `InputDecoration.prefixIcon` forces min 48x48 and stretches the child; `PickerField` now centres every prefix at its own size (`Center(widthFactor: 1, heightFactor: 1)`), so pass plain 24 dp widgets, no per-caller Center.
- 2026-12-05: A looping marquee never settles (`pumpAndSettle` times out): tests use `pump(duration)`. Scope `find.byType(Transform)` to the widget (Scaffold has its own). Filled-tint chips lose contrast in dark as alpha grows; 0.10 passes 4.5:1 for brand red, 0.14 does not.
- 2026-12-05: Marquee loops with a seamless second copy show a blank gap and hard clips; back-and-forth with end rests plus a dstIn ShaderMask fade (one controller) reads better. Key the restart on geometry (size, family, weight, width), never the whole TextStyle: theme fades change colour every frame.
- 2026-12-05: Material `Chip.avatar` box is ~24 dp wide; set `avatarBoxConstraints` to the icon size and let `labelPadding.start` be the gap. Measuring TextPainters must pass locale and textHeightBehavior like the Text.
