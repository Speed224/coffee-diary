# Dario — Designer memory

Agent definition: [.claude/agents/dario.md](../../.claude/agents/dario.md).
Append dated bullets. Keep it under ~60 lines; Carlo prunes it.

## Current notes
- 2026-11-29: Project bootstrapped. Read AGENTS.md and the docs you own before each task.

## Learnings
- 2026-11-29 (D1): Built tokens, Carta theme, handed kit, SettingTile/choice sheet, ARB EN+IT.
- `ColorScheme.fromSeed(...).copyWith(...)` per scheme as module-level finals keeps light/dark on one `_build`.
- `SettingTile<T>` dispatches on `value is bool`; the assert allows missing `options` only for bool.
- `showChoiceSheet` inserts an off-preset `selected` and sorts only if it is `Comparable`.
- ARB plural for "Off": ICU `=0{...}` works in both languages; Italian says "Disattivato".
- 2026-11-29: showChoiceSheet returns record (value: v)? so null options are selectable; shared appLocalizationsDelegates lives in l10n.dart; derive text styles from a base ThemeData, never bare TextStyle.
- 2026-11-30 (M2 D1): one private `_ChoiceSheet` serves single and multi; results travel as private `_Single`/`_Many` so dismiss stays null.
- gen-l10n select messages need `other{}` and a `key` String placeholder; write ICU apostrophes as ’ in ARB text with select/placeholders.
- `catalogLabel` falls back to the raw key when the select yields ''; the only kind->ARB `switch` is in `catalog_labels.dart`.
- Added `AppColors.warning/warningOutline` (amber) for low stock; red stays reserved. Dark SegmentedButton/SearchBar themed from scheme roles, not visually verified on device.
- Added `commonDone`, `validationMin`, `validationMax` beyond the spec list (min-only price, Done button).
- 2026-11-30 (M2 review): lazy `ListView` skips validators of off-screen fields; forms use `FormPage` (SingleChildScrollView + Column) instead.
- `FormPage` clears dirty before `onSave` (so the caller can pop without the discard prompt) and restores it on Exception.
- Searchable sheet: list on top, Add tile + search field at the bottom (thumb zone), `mainAxisSize.min`, viewInsets padding keeps the field above the keyboard.
- Async create in a sheet: catch `on Exception`, show snackbar with `commonSaveError`, keep the sheet open.
- 2026-11-30 (M3 D1): `showPickSheet` renders plain ListTiles: a `RadioGroup<T>` with a null group value shows a `null` option as checked. Choice mode keeps `RadioListTile<T>` (tests find that type).
- `EntityListPage` runs actions with one handler (confirm, `on InUseException`, `on Exception`) and shows the SnackBar on the page; custom flows that open sheets must finish the sheet before throwing.
- `BrewValuesController` keeps a `Map<BrewField, TextEditingController>` built from `isNumeric`/`input`, so no per-field switch is needed; `amountOf` drives `load`.
- With `iconOf`, tiles use `controlAffinity: trailing` so the icon leads and the radio/checkbox sits at the end.
- Auto-mode blocked writing a probe test under test/ (Tommaso's area); widget behaviour of the new kit is untested by me, flagged to the coordinator.
- 2026-11-30 (M4 D1): `HandedActionPair` wraps cells in `Directionality(ltr)` for the physical order but restores the text direction inside each cell.
- `DurationController.duration` returns the stored `initial` while the text is unchanged, so edit pages keep sub-second marks.
- A timer-style `Ticker` starts in `initState` only when already running; `setState` from a listener runs on the timer's own taps, never in `initState`.
- Probing a kit widget: copy a scratch test under `test/`, run, delete; a bare `TextField` in `FormPage` children needs no Material, but outside a Scaffold it does.
- In `Row` the secondary button comes first for right/center, so tests must tap by text or icon, never `FilledButton.first`.


## 2026-11-30
- Bars pinned above the keyboard must read `MediaQuery.viewInsetsOf` and shrink to one row (BrewTimerBar compact, 72 dp); never hide a running timer.
- `HandedActionArea(dense: true)` halves vertical padding for compact bars.
- Two `switch (field.input)` exist by design: controls (BrewValuesFields) and text (brewFieldValueText); documented in DESIGN.md.

## 2026-11-30
- Scaffold shrinks `body` above the keyboard but never lifts `bottomNavigationBar`: keep primary action areas in the body Column.
- iOS number/decimal pads have no Done key: always dismiss on outside tap and scroll drag in the kit.
- Widget tests must fake `tester.view.viewInsets` (with a 360x640 view) to catch keyboard-occlusion bugs.
- 2026-11-30 (M4 fixes): In a `Row(mainAxisSize.min)` each `Flexible` child gets a share of the space, not the leftovers: give the big action a higher flex (2 vs 1) and put non-action widgets (elapsed time) unflexed via `HandedActionPair(inner)`.
- 2026-11-30 (M4 fixes): Keyboard-only layouts need a test with `view.viewInsets` plus the same bottom Padding FormPage uses; Scaffold alone does not lift `bottomNavigationBar`. Mutation-test it (remove the Flexible) to prove it fails.
- 2026-11-30 (M4 fixes): FormPage `_save` restores `_dirty`/`_saving` in `finally` unless the save completed, so an Error (not just Exception) keeps the discard guard.
- 2026-11-30 (M4 fixes): Unit formatting lives in `brewFieldValueText`; `brewValuesSummary` and detail screens go through it.

## 2026-11-30 (M5 D1)
- A `FormField` that must follow an outside value needs a `FormField` subclass whose State calls `setValue` in `didUpdateWidget` (`setValue` is protected; `didChange` would mark the Form dirty).
- `Semantics` with `onIncrease`/`onDecrease` asserts that `value`, `increasedValue` and `decreasedValue` are all empty or all set: omit all three while the value is null.
- Never reassign a widget local that a builder closure captures (`bar = LayoutBuilder(child: bar)` recursed forever, test hung at 100% CPU): use a second variable.
- Grouped sheets: `groupOf` on the sheet plus one `catalogGroupLabel` keeps the wheel logic out of the kit; null group = no header.
- The Italian UI calls a brew "estrazione" (not "preparazione"); the IT ARB has no `@` metadata, only the EN template does.

## 2026-11-30 (M6 D1)
- `ListTile.enabled` defaults to true even with a null `onTap`: pass `enabled: onTap != null` for the disabled look.
- `runWithProgress` must `pop` the root navigator in `finally` and then await the dialog future; a `PopScope(canPop: false)` plus `barrierDismissible: false` blocks back and taps.
- A new ARB block is easiest as one script emitting EN (`@` metadata, placeholders) and IT (no metadata) together; ICU apostrophes are written as the typographic one in both files.
- DateField floor: year 2000 unless the stored value is earlier (imports can carry any date); never clamp stored data.
- `ImportProblem` maps 1:1 to the `importError*` strings; the screen switches over the enum once (exhaustive).

## 2026-11-30 (M7 D1)
- `Image.file` with a missing file only reaches `errorBuilder` after real I/O: in tests loop `tester.runAsync(delay)` + `pump`.
- Word lists: never blind-`replace` a token across a file (it also hit `roasterWords`); keywords of another field (`rosterei`, `roaster`) break fixtures, so run `test/features/scan` after each list edit.
- A bare word that is also a country (ES `jamaica` = hibiscus) must not be a flavor alias.
- Kit viewer close tooltip uses `MaterialLocalizations.closeButtonTooltip`, so no new string is needed.
- Stage a single DESIGN.md hunk when another agent has uncommitted edits in it: build the staged blob from HEAD plus your block and `git update-index --cacheinfo`.
- 2026-11-30: PhotoField with null onTap is an inert placeholder; handedness mappings belong in HandedLayout.
## 2026-11-30 (M8 D1)
- `find.bySemanticsLabel` does not find `CustomPainter.semanticsBuilder` nodes: walk the `SemanticsNode` tree from `tester.getSemantics(find.byType(...))`; tap one with `node.owner!.performAction`.
- `isSemantics(...)` replaces the deprecated `containsSemantics`; `Tristate` is not exported, use the matchers.
- Painter text: measure with a `TextPainter(textScaler: ...)` from one `ChartStyle.measure`, and share one geometry object between painter, tap handler and semantics.
- Worktree shell rules reject compound commands (heredocs plus git/flutter in one call): write files with the Write tool and keep each Bash call simple.
- Stats kit takes enums/providers as parameters (`PeriodBar<T>`, `RankingRow`) so the UI kit lands before the data layer.
- 2026-11-30: Integer axes need an even max (niceCeil integer: next even up to 10, then 20/50/100) so max/2 is whole; always dispose TextPainters from ChartStyle.measure.

## 2026-11-30 (F1 D1)
- A modal sheet at 360x640 fills the screen (no status bar in tests): `tapAt(Offset(10,10))` hits the sheet, not the barrier; close it with `tester.binding.handlePopRoute()` (also proves the Back path).
- Dismiss-as-confirm: keep the multi-sheet selection in a holder written on every change, and read it after `showModalBottomSheet` completes; no `PopScope` needed and swipe, barrier and Back all behave alike.
- `IconButton` is 40 dp visually even though its hit area is 48: set `constraints: BoxConstraints(minWidth/minHeight: 48)` when a test or spec checks the size.
- Tint an `InputDecoration` from the theme's own border (`copyWith(borderSide: borderSide.copyWith(color:))`) so width and shape stay and no hex is needed; use `AppColors.tertiaryOutline` for the resting outline.
- Parallel work: when a kit widget needs a type from another branch (`GrindScale`, `TimingSegment`), keep local stubs uncommitted and revert them before handing back; macOS `sed -i` needs `''`, use perl or python for edits.


## 2026-12-01 (F1 times block)
- A list of marks that must read as one unit: one bounded card (`TimesBlock`) with widget slots, so the same layout holds read-only rows and editable fields; do not fork it per screen.
- Number rows instead of repeating a noun ("Pour 1 at", "Pour 2 at"); show the noun once as a group label. Keep the total on a filled, bold band after a divider.
- Fields found by tests via their label text: using "1", "2" as `DurationField` labels keeps `fieldOf('1')` working and avoids a second label widget.
- Italian keeps the owner's own word when he uses it ("Blooming"); check what he calls things before translating.
- macOS `sed -i` needs `''`; use python for multi-file renames.

## 2026-12-01 (M9 D1)
- Reuse a painter from another branch with `git show <sha>:<path>` and `git show <sha> -- theme.dart | git apply`; leave out binary assets.
- A widget captured as an image must carry its own `Material` (Chip asserts "No Material widget found" outside a Scaffold), not a `ColoredBox`.
- Fixed-size card in a test: set `tester.view` to 400x500 at dpr 1 and `Align(topLeft)`; `pumpKit` (328 wide) is too narrow.
- Worst-case chip counts are the mapper's job (+N chip is just a label); the widget only clips lines and shrinks.
- Local stub of a type owned by another agent: check it was replaced before committing, never `git add` it.
## 2026-12-01 (M10 D1)
- Painter semantics need `textDirection` on `SemanticsProperties` (assert on any label); `WorldMapPainter` takes it from `Directionality`.
- `InteractiveViewer` does not clamp a programmatically set controller value: clamp the double-tap translation to `-size * (scale - 1)`.
- Dot rule `side * pxPerUnit < 6` needs a fixture country small enough at the test's fit (328 dp / 400 units): size test shapes from the rule, not by eye.
- A kit test that imports `pump_kit` compiles the whole app via `pump_app`: a teammate's half-written router breaks it transiently; retry before debugging.
- Test with `node.flagsCollection.isButton` (`hasFlag` is deprecated); `foundation.dart` and `semantics.dart` are not re-exported by `material_ui`.

## 2026-12-01 (M11 D1)
- About/privacy strings (`settingsSectionAbout`, `aboutVersion`, `aboutPrivacy`, `aboutLicenses`, `aboutPrivacyBody`) live in the ARBs; the privacy body is one string with paragraphs split on blank lines. The version value is not a string (package info).
- The "App icon and splash" DESIGN section did not exist on `f9248ca`; written fresh from spec m11 §2 (adaptive + monochrome, portrait only, night paper splash).
- IT privacy text is kept identical in meaning across the ARB and `docs/store/privacy-policy.html`; the quoted "Disconnetti Google Drive" must match F2's real button label when F2 merges.
- Italian style: "Nessuna X, nessuna Y" lists, no "Non c'è ... nessuna" mixes.

## 2026-12-03 (R12 D1)
- Guided kit: `StepRow`, `GuideNowCard`, `GuideNextPill` take preformatted strings; the kit has no plan logic. `StatusChip.maxLines` lets the next pill wrap instead of a near-copy chip.
- `RecipeStepKind.label(context)` uses the ARB select by enum name, so only the icon needs a `switch`.
- A live-region node must hold only text that changes with the step; per-second lines stay as separate nodes.
- Kit tests via `pump_kit` compile the whole app: another agent's half-migrated data model blocks them, so run them once it compiles.

## 2026-12-03 (R13 D1)
- One step card in four levels (`GuideStepCard`, `GuideLevel`) replaced `GuideNowCard` + `GuideNextPill`; narrower/paler away from now, compact levels not announced.
- `GuideProgress.previous` / `.upcoming` (pure Dart); `waitsBefore` compares with the end of the step before, so the wait line sits in each card.
- Reserved slot heights + 220 ms `AnimatedSwitcher` keep the now card still; `FormPage(centered:)` = `ConstrainedBox(minHeight)` + `Column(center)` in the scroll view (no IntrinsicHeight).
- A `flutter test` can sit idle for minutes when another agent's flutter holds the lock: run with `timeout` and retry.

## 2026-12-04 (R14 D1)
- Tests draw with Ahem (about 1 em per glyph), so card heights are far off; `test/helpers/real_font.dart` loads the SDK Roboto for layout checks (R13 numbers were Ahem).
- A fixed-position list around one card: two `Expanded` halves + `ClipRect` + `OverflowBox(alignment toward the card)` + `ShaderMask` fade; `FormPage(expand:)` replaced `centered:` so the view has a bounded height.
- Time-changing text (over the plan) must stay out of the live-region label.

## 2026-12-04 (R15 D1)
- Label text stays in full ink on every swatch: any alpha on text drops Terracotta (5.42) and Forest (5.63) below 4.5:1; alpha only for hairline and mark.
- A picture widget must ignore text scale and shrink its text (`FittedBox.scaleDown` over a fixed-width column), so one widget serves 56 dp thumbs and full headers.
- QR painting: merge horizontal runs of dark modules into one non-AA `Path`, snap module size and offset to physical pixels at the capture ratio; verify with zxing2 on a captured `RepaintBoundary` (composite transparent corners on white first).
- `Image.file` errors resolve only in real async time; test fallbacks with `file: null`, not a missing path.
- `sed -i` on macOS needs `''`; never run `dart format lib` on a shared checkout (it touches teammates' files), pass explicit paths.

## 2026-12-04 (R16 D1)
- `DriveFoundSheet` takes plain `modified`/`size` (not `DriveBackupVersion`) so the widget compiles without the Drive client; the caller passes `existing.modifiedTime`/`existing.size`.
- ARB edits by script (`json` load/dump, `ensure_ascii=False`, indent 2) keep the diff to the added keys; `aboutPrivacyBody` is changed in the same script as `privacy-policy.html`.
- When a teammate's files do not compile, `flutter analyze lib | grep` my paths still verifies my part; widget tests wait.

## 2026-12-04 (QR frame and rounded logo)
- A preview frame around a rounded, transparent-cornered card must take the card's shape (outline via `ShapeDecoration`, shadow from a transparent `Material` with the same shape); a square frame or fill shows light corners in dark mode.
- Rounded knockout in a module grid: skip modules whose four corners are all inside the rounded rect, paint the rest whole, then fill the RRect with paper; radius 30% of the side reads as clearly rounded and still decodes (CoreImage and zxing, 280-byte link).
- `sed -i` needs `''` on macOS (a failed sed silently skipped one edit once).
