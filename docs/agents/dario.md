# Dario — Designer memory

Agent definition: [.claude/agents/dario.md](../../.claude/agents/dario.md).
Append dated bullets. Target ~60–80 lines; Carlo prunes it (pass 2026-12-05: merged by theme, R18 notes folded in).

## Kit and theming
- Build from a base `ThemeData`; derive text styles from it, never bare `TextStyle`. `ColorScheme.fromSeed(...).copyWith(...)` per scheme as module-level finals.
- Shared delegates live in `l10n.dart`: `[AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates]`.
- Colours: `AppColors.warning` (amber, low stock) and `AppTheme.colorsOf(context)`; red is reserved. No hex in widgets; tint an `InputDecoration` from the theme's border (`copyWith(borderSide:)`).
- Contrast: opacity-faded text = lerp(page, text, op) on lerp(page, fill, op), light and dark. Label text stays in full ink on every swatch (alpha drops Terracotta and Forest below 4.5:1); alpha only for hairlines.
- Translucent parts compound alpha: draw parts opaque inside an inner `saveLayer` whose Paint carries the alpha.
- Filled-tint chips lose contrast in dark as alpha grows: 0.10 passes 4.5:1 for brand red, 0.14 does not.
- Icon-only buttons: check `core/ui/icon_action_button.dart` first. Every button except Save/Add keeps its text (Rita R6). A size class is a token (`Sizes.pillIcon`). `IconButton` is 40 dp: set `BoxConstraints(minWidth/minHeight: 48)` when a spec checks touch size.
- Picture widgets ignore text scale and shrink text (`FittedBox.scaleDown`); a factor that hides shrinking must be measured.
- Chips in captures: the captured widget carries its own `Material`; key the captured subtree per option set.
- `Chip.avatar` box is ~24 dp: set `avatarBoxConstraints` to the icon size; `labelPadding.start` is the gap.
- Pickers: `showChoiceSheet<T>` returns a record `(value: v)?` so null options are selectable. `showPickSheet` (no current value) is a separate entry on the same private sheet, never a sentinel. One `_ChoiceSheet` serves single and multi.
- Dismiss-as-confirm sheets keep the selection in a holder written on every change. Async create in a sheet: catch `on Exception`, SnackBar with `commonSaveError`, keep the sheet open.
- Searchable sheet: list on top, Add tile and search field at the bottom, `mainAxisSize.min`, viewInsets padding.
- `SettingTile<T>` dispatches on `value is bool`. Grouped sheets: `groupOf` plus one `catalogGroupLabel`; null group = no header.
- `PickerField` centres each prefix at its own size: pass plain 24 dp widgets. `InputDecoration.prefixIcon` forces min 48x48 and stretches its child.
- Shared bottom-margin helper and kit size changes affect every bottom bar: run the full suite.

## Forms and keyboard
- `FormPage` (SingleChildScrollView + Column), never a lazy ListView. It clears dirty before `onSave` and restores it in `finally` unless the save completed. `FormPage(expand:)` bounds the height; `centered` is `ConstrainedBox(minHeight)` inside the scroll view.
- Scaffold shrinks `body` above the keyboard but never lifts `bottomNavigationBar`: keep primary actions in the body Column, or read `MediaQuery.viewInsetsOf` in bars. Bars pinned above the keyboard shrink to one row; never hide a running timer.
- iOS number/decimal pads have no Done key: dismiss on outside tap and scroll drag in the kit.
- `FormField` that follows an outside value: a subclass that calls `setValue` in `didUpdateWidget` (`didChange` marks the Form dirty).
- `ListTile` with null `onTap` still looks enabled: pass `enabled: onTap != null`.
- Keyboard-only layouts: probe 360x640 with viewInsets, EN and IT longest labels, every timer state, three handedness values.

## Handed, one-hand and layout
- Secondary button comes first for right and centre layouts: tests tap by text or icon, never `FilledButton.first`.
- Handed mappings belong in `HandedLayout`; `switch (field.input)` is by design (DESIGN.md).
- Nav bar: `Directionality(ltr)` around the NavigationBar; tab order by handedness.
- `HandedActionPair` in a `Row(mainAxisSize.min)`: a big action gets a higher flex, non-action widgets stay unflexed. Its cells are `Directionality(ltr)` with the text direction restored inside each.
- Side-edge safety is the token `Spacing.edgeSafe` (24 dp) in `HandedActionArea` / `HandedFabLocation`; tests assert the token, not 16.
- "Constant height" cards: probe every second of a run (+5 s), EN and IT, text scale 1.0 and 1.3, longest content.
- Edge fades: `Expanded` halves + `ClipRect` + `OverflowBox` + `ShaderMask`; fades also hit cards that end inside the band.
- Lists merging per-section slivers: repeated ids give duplicate keys; drop keys on stateless children.
- A live-region node holds only text that changes with the step; per-second text stays out.
- Guided step card in four levels (`GuideStepCard`, `GuideLevel`); reserved slot heights + `AnimatedSwitcher` (220 ms) keep the card still.

## Text and l10n
- ARB blocks by script (EN with `@` metadata and placeholders; IT without metadata; same keys); `ensure_ascii=False`, indent 2.
- ICU `select`: `other{}` and a `key` String placeholder. Typographic apostrophes (’) in ARB text.
- `catalogLabel` falls back to the raw key when the select yields ''; the kind-to-ARB switch lives in `catalog_labels.dart`.
- Plural "Off": ICU `=0{...}`; IT says "Disattivato". `DateField` floor is 2000 unless stored data is earlier; never clamp stored data.
- `ImportProblem` maps 1:1 to the `importError*` strings; switch over the enum once.
- Italian: "Nessuna X, nessuna Y" lists; the owner's word wins ("Blooming"). Privacy text keeps the same meaning in ARB and `docs/store/privacy-policy.html`.

## Semantics and tests
- Painter semantics need `textDirection` on `SemanticsProperties`. `CustomPainter.semanticsBuilder` nodes are found by walking `tester.getSemantics`.
- `Semantics` with `onIncrease`/`onDecrease` needs `value`, `increasedValue`, `decreasedValue` all empty or all set.
- Buttons: `node.flagsCollection.isButton`. `isSemantics(...)` replaces `containsSemantics`.
- `Semantics(excludeSemantics: true)` around an InkWell drops the tap: probe `hasAction(tap)`.
- Material Slider acts at tap-down (100 ms); `tester.tap` misses it.
- Kit tests via `pump_kit` compile the whole app: a teammate's half-written file breaks them transiently; retry.
- Fonts: Ahem ≈ 1 em per glyph; layout checks use `test/helpers/real_font.dart`.
- `Image.file` errors resolve only in real async time: loop `runAsync(delay)` + `pump`, or test with `file: null`.
- Looping marquee: `pump(duration)`, never `pumpAndSettle`; scope `find.byType(Transform)` to the widget.
- `result?.add(await show(...))` skips the await when `result` is null: await into a local first. Call `usePhoneView` before `pumpApp`.
- Integer axes: even max; dispose TextPainters from `ChartStyle.measure`. Chart and map painters take colours only via `ChartStyle`.

## Platform, assets and motion
- Painter for QR: merge horizontal dark runs into one non-AA `Path`; snap module size and offset to physical pixels; verify with zxing2 on a captured boundary (composite transparent corners on white first). Rounded knockout: skip modules whose four corners lie inside the rounded rect; radius 30 % still decodes.
- Preview frame around a rounded transparent card takes the card's shape (`ShapeDecoration` outline, shadow via a transparent `Material`).
- Brand: one `paintCoffeeMark` painter; icons, splash and store PNGs rendered by `flutter test tool/brand` and committed. Splash uses explicit `_light`/`_dark` colours.
- Marquee (R18): a seamless second copy shows a blank gap and hard clips; back-and-forth with end rests plus a `dstIn` ShaderMask fade (one controller) reads better. Key a restart on geometry (size, family, weight, width), never on the whole TextStyle: theme fades change colour every frame. Measure TextPainters with the same locale and textHeightBehavior as the Text.
- Reusing a painter from another branch: `git show <sha>:<path>`, leave out binaries. A kit widget that needs a type from another branch uses a local stub, reverted before commit.
- Never `dart format lib` on a shared checkout; `sed -i` needs `''` on macOS; use python for multi-file renames.
- (2026-12-05) Chip icons: never use `Chip.avatar`/`avatarBoxConstraints` (Material adds its own spacing, varies with text scale). Put the icon inside the label Row (size = text scaler x font size, 3 dp gap) and give the chip symmetric padding; test gap and both edge distances in LTR/RTL at scale 1.0/1.5.
- (2026-12-05, R19 D1) ARB: add keys with a python script (`json.load`/`dump(ensure_ascii=False, indent=2)` round-trips both files byte-identically); ICU `select` needs a String placeholder (`differs` is "true"/"false", not bool); `flutter gen-l10n` output is git-ignored.
- (2026-12-05) Kit hooks that wrap a control (`BrewValuesFields.afterOf`) use a null-aware element (`?afterOf?.call(f, v)`) inside a spread list: no wrapper widgets for null.
- (2026-12-05) A painter that overhangs its box (timeline cursor) needs padding inside the box, not a `Clip.none` surprise on neighbours; label rows measured with `TextPainter` need the same `textScaler` and must be disposed.
- (2026-12-05) Overlap-resolution rules (timeline labels) live in one pure function (`timelineLabelSlots`) so the rule is tested on numbers, not pixels; ties keep the earlier item.
- (2026-12-05) `DefaultTextStyle` inside a `Scaffold` body is 14 sp (bodyMedium): a star sized from it is 14 x scale, not the 20 sp of an explicit `Text(style:)`.
- (2026-12-05, R19 D2) `YearCard` takes a plain `YearCardData` of pre-formatted strings (no dependency on the not-yet-written `YearReview`); Sergio maps one to the other. Null/zero values drop their tile or line; spend shows only with `perCup`. Image cards share `ShareCardFooter` (made public) and the same box/theme/no-scaling wrapper.
- (2026-12-05) A card whose tiles can be missing lays out rows of 3 with empty `Expanded` fillers so remaining tiles keep their width; the busiest month is the highlighted bar, no extra caption (key `yearCardBusiestMonth` unused).
- (2026-12-08, R20 D1) Kit pieces for blends: `SplitBar` (needs Sergio's `blendPercents`), `NumberField.readOnly`, `PickerField.clearTooltip`, `BrewValuesFields.computedLabels`, `AppColors.splitColors` (a list in a ThemeExtension: lerp by index). `LotField`/`showLotSheet` live in `core/stock`: left to Sergio when working in parallel. Kit tests compile the whole app, so a half-migrated schema breaks even `test/core/ui`; verify with `flutter analyze lib/core/ui` meanwhile.
- (2026-12-08, R20 D2) `CatalogField` got `style` (`field`/`chip`/`inkChip`): one picker, three looks; the chip is an `ActionChip` ("+ Kind" when empty, ink = `inverseSurface`). `CoffeeOriginFields` + `CoffeeOriginController` (ChangeNotifier) live in `features/stock/ui/widgets`. Strings for species/origins done; `catalogBuiltInLabel` has the species case. Region stays a text field below the chips (free text; a chip would need a dialog). Widget test written but unrunnable while Sergio's schema work left the app uncompiled: rerun `test/features/stock/ui/widgets/coffee_origin_fields_test.dart`.
- (2026-12-08, R20 fix) Two X side by side (field clear + remove block) get confused: block/row removal uses `remove_circle_outline`, X only clears a value. Labels in compact fields (104 dp) must be one short word ("Share"/"Quota"); `%` suffix via `unitPercentSuffix`. Check `context.mounted` after any await on a sheet before touching a controller.
- (2026-12-10, R21 A) One FAB height: `HandedFabLocation(x, lift)` + `pageFabLocation` (lift `Sizes.navBar`) through `FloatingActionScaffold`, which `EntityListPage` and the coffee detail now use; `grep floatingActionButtonLocation lib` must show only `AppShell` and that scaffold. Stock's camera and + live in `BottomSearchBar(actions, search)` (row reversed for left), not as FABs; the shell passes `[]` while typing. `HandedFabGroup`, `fabAxis`, `fabStackClearance` are gone.
- (2026-12-19, R22) Charts moved to `core/ui/charts/` (git mv + relative-import fixes; `dart fix` does not sort directives for relative paths: sort the block by hand/script). `BarChart.band` + `ChartStyle.band` (tertiary 18 %); the axis max covers `band.max`. 75 new ARB keys via python (ICU: plural inside select works; `hasTime`/`low` are "yes"/"no" strings; typographic ’ in IT and EN). Kit tests compile the whole app: Sergio's half-done export files blocked `flutter test` meanwhile; verify with `flutter analyze`.
- (2026-12-20, R22 fix) New strings join number and unit with U+00A0 (perl -CSD with  {00A0} on suggest* lines only; check `grep -c` and `git diff -U0`). Existing tests did not break: they match on pieces, not on "N unit" strings.
- (2026-12-20, R23) Voice strings: guideSayWait(time), guideSayWaitDrawdown, guideSayCount(int), guideSpokenSeconds/Minutes(int), guideSpokenMinutesSeconds(minutes, seconds); hint now mentions wait + 3-2-1. Spoken counts are spelled out (Tre/Due/Uno) so TTS never reads 1 as an article.
- (2026-12-20, R23) ICU plural does not accept =3: a 3-2-1 count word uses select, so guideSayCount takes a String (pass '3'); ARB plural only knows =0/=1/=2.
