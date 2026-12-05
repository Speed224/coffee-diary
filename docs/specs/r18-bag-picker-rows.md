# R18 — Bag picker rows and bag opened date (spec)

Owner: **Arturo** · Owner request 2026-12-04/05 (mockup "B" approved) · Branch `feat/bag-picker-rows` (off `main`
5cffe66 = rc.22) · ADR-**0055** · Schema **v19 → v20** · No new dependency, no permission. The export gains one
field.

Owner decisions: `docs/OWNER_DECISIONS.md` → "Bag picker rows and opened date (R18, 2026-12-05)" (binding).
Origin: "Quando selezioni un caffè un nome lungo manda a capo e rende difficile trovare le informazioni."

How each golden rule applies:
- **Offline:** everything is local.
- **Reuse:**
  - One row widget (`LotChoiceRow`) serves the sheet and the closed field.
  - One marquee widget (`MarqueeText`) lives in the kit.
  - Chips are the existing `StatusChip` with two new tones, not a new chip.
  - The sheet is the existing `showChoiceSheet` with one new builder.
  - One opened-date function (`openedDateOf`).
  - The first-brew date comes from the existing stock query.
- **Lightweight:** no `marquee` package. A ~120-line kit widget on `AnimationController` does the job.
- **Exportable:** `lots.openedDate` goes into `data.json` in the same change.
- **Localized:** EN and IT.
- **One-hand:** no new actions. The bag form gets one more field in the form flow.
- **Metric:** grams and days.

## 0. Decisions (BP1–BP16)

"Owner" = binding owner decision (2026-12-04/05). "CD" = **coordinator/architect decision (to validate)**.

| # | Decision | Source |
|---|---|---|
| BP1 | The brew form's bag picker shows each bag as a **3-line row**, the same widget in the choice sheet and in the closed `LotField`. | Owner |
| BP2 | **Line 1:** the coffee name on one line. When it does not fit, it scrolls sideways ("titolo che scorre solo quando serve"). In the sheet only the **selected** row scrolls; every other row ends with "…". The closed field scrolls. With the OS "remove animations" setting on (`MediaQuery.disableAnimations`) nothing moves and the text ends with "…". | Owner |
| BP3 | **Marquee motion (revised 2026-12-05 after the emulator check):** wait 2 s at rest → scroll at 32 dp/s until the end of the text reaches the trailing edge → wait 1.5 s → scroll back to the start → repeat. One copy, no blank gap (the owner saw the 48 dp loop gap as "spazio strano"). A 16 dp edge fade shows on each side only while text is hidden there. It runs while visible and stops on a covered route (`TickerMode`) or in the background. Parent rebuilds (typing a dose) never restart it; a change of text, font metrics, width or direction does. | CD (timing) |
| BP4 | **Line 2: chips**, only for values that exist, in this order: roaster, grams left, roast date, opened. The colours are fixed per type, from the app palette. **Roaster:** brown fill (secondary tint). **Grams:** green text and the `tertiaryOutline` border, as today's positive chip. **Roast date** "tost. 12 nov": brand-red tint fill. **Opened** "aperto 28 nov": outlined neutral, no fill. No label-colour dot ("il pallino con il colore non lo voglio"). | Owner |
| BP5 | **Low stock** keeps the green grams chip and adds a small warning icon (`Icons.warning_amber_rounded`) in the chip's own green. **CD:** the icon also shows for a finished (0 g) or overdrawn bag. The number shows as is ("0 g", "−12 g"), and the semantics say which state. | Owner (low) + CD (finished, overdrawn, icon colour) |
| BP6 | Chips wrap to a second line when space is short (text scale 2, narrow phone). Nothing is cut except a very long roaster, which ends with "…" inside its chip. | CD |
| BP7 | **Dates on chips:** day and short month in the app locale ("12 nov", "Nov 12"). The year is added when the date is not in the current calendar year ("12 nov 2025"). | CD |
| BP8 | **Line 3: notes**, only when present. The bag's notes come first, then " - ", then the coffee's notes. If one is missing, only the other shows. Line breaks and runs of spaces become one space. It is one line and scrolls by the BP2 rule ("Sempre su una riga sempre a scorrimento se troppo lunga"). These are free notes, not flavour notes. | Owner (+ CD: whitespace) |
| BP9 | **Search** in the sheet matches the text a row shows in words: the coffee name, the roaster, the bag notes and the coffee notes (accent- and case-insensitive, as today). Dates and grams are not searched. "No bag" is matched by its own label. | CD |
| BP10 | The sheet order (`sortLotChoices`), "No bag" first, the clear button and the "grams left after this brew" helper are unchanged. | CD (unchanged) |
| BP11 | **Opened date:** a new optional "Data di apertura" / "Date opened" in the bag form, after "Purchase date". It is date-only like the roast and purchase dates (no future days). | Owner |
| BP12 | **Effective opened date** = the stored date, else the local calendar day of the bag's **first brew**, else none (ADR-0055). Grams removed without a brew (R17) do not open a bag. Nothing is written when a brew is saved. | Owner (rule) + CD (removals, derived at read) |
| BP13 | The bag form: while the field is empty and the bag has a brew, the field shows "Primo caffè: 28 nov 2026" inside it as a hint, under the floating label. The helper "Se vuota, vale il giorno del primo caffè" is always shown. Saving an empty field stores null, so the fallback stays live. The coffee form's first-bag fields show the same field (one `LotFields`). A new bag has no brews, so it has no hint. | Owner (hint + helper) + CD (wording, coffee form) |
| BP14 | **"aperto da N giorni"** joins the bag tile's date line, after the roast age: "12 nov 2026 · 23 giorni dalla tostatura · aperto da 7 giorni". This is one change in `LotTile`, so it shows in the coffee detail and on the Stock cards. It shows only for an active bag with grams left (not archived, not finished, not overdrawn). | Owner (OK to show) + CD (where, when) |
| BP15 | **Accessibility:** a row reads as one sentence with the full texts: "Ethiopia Guji Hambela, Gardelli, 250 g left, low, roasted 12 Nov, opened 28 Nov, …notes". The moving copy is excluded from semantics, so nothing is read twice. Text scale 2 and RTL are supported (§3.6). | CD |
| BP16 | Export: `lots.openedDate` (date-only) at schema v20. CSV, sync and coffee links are unchanged. The effective date is never stored or exported. | Golden rule 4 + ADR-0055 |

## 1. Data (ADR-0055)

### 1.1 Column — `lib/core/db/tables/lots_table.dart`

After `purchaseDate`:

```dart
/// Opened date, date-only (`DateTime.utc(y, m, d)`); null = the day of the
/// first brew counts (ADR-0055).
DateTimeColumn get openedDate => dateTime().nullable()();
```

`AppDatabase`: `latestSchemaVersion = 20`, then `dart run drift_dev make-migrations` (new
`drift_schemas/app_database/drift_schema_v20.json`, regenerated `app_database.steps.dart`) and:

```dart
from19To20: (m, schema) async {
  // The day a bag was opened; null = its first brew's day (ADR-0055).
  await m.addColumn(schema.lots, schema.lots.openedDate);
},
```

### 1.2 Stock math — `lib/core/stock/stock_math.dart`

```dart
/// The day a bag was opened: [stored], else the local calendar day of
/// [firstBrewedAt] (an instant), else null. The only derivation (ADR-0055).
DateTime? openedDateOf(DateTime? stored, DateTime? firstBrewedAt);
```

`LotStock` gains `final DateTime? firstBrewedAt;` (constructor `this.firstBrewedAt`, UTC, null = never brewed) and
`DateTime? get effectiveOpenedDate => openedDateOf(lot.openedDate, firstBrewedAt);`.
`calendarDateUtc(firstBrewedAt.toLocal())` is correct here: `brewedAt` is an instant, not a date-only value.

### 1.3 Repository — `lib/core/stock/lots_repository.dart`

- `_stockQuery`: `final first = _db.brews.brewedAt.min();` is added to `addColumns` and read into `firstBrewedAt`.
  Same join, same group, no new query. `watchAll` and `watchChoices` both carry it.
- `LotDraft` gains `final DateTime? openedDate;` (date-only). `insert` and `update` write `Value(draft.openedDate)`,
  next to `purchaseDate`. `remainingGrams(lotId)` is unchanged; it does not need the date.

`LotChoice` stays `{stock, coffee}`. `coffee.notes`, `stock.lot.notes`, `stock.lot.openedDate` and
`stock.firstBrewedAt` are all there already, so the picker needs no N+1 query.

## 2. Export and import (golden rule 4)

| File | Change |
|---|---|
| `lib/core/export/export_tables.dart` | `dateOnlyColumns['lots'] = {'roastDate', 'purchaseDate', 'openedDate'}`. Writer and importer then treat it as date-only (UTC midnight; a zone-less `2026-11-28` is that day). |
| `lib/core/export/export_migrations.dart` | `19: _same, // v20 added lots.openedDate (absent = null, ADR-0055)` |
| `test/fixtures/export/v19.json` | Fixture of a v19 export (Tommaso) |

- The `lots` row key order follows the columns: `…, roastDate, purchaseDate, openedDate, price, …`. The writer
  follows the drift column order; the round-trip test pins it.
- **Import:** no new check (`checkLot` is unchanged; a date is a date). Merge and replace use the generic path.
- **CSV:** unchanged. **Sync:** bags are not a target. **Coffee link / QR:** bags never travel.
- Found-backup summary (R16): unchanged.

## 3. UX

### 3.1 Kit: `MarqueeText` — `lib/core/ui/marquee_text.dart` (Dario, new)

```dart
/// One line of [text] that scrolls sideways when it does not fit (owner R18).
///
/// When it fits: a plain `Text`. When it does not fit and [animate] is false or
/// the platform asks for no animations (`MediaQuery.disableAnimationsOf`): one
/// line ending with "…". Otherwise it loops: [pause] at rest, then [speed] dp/s
/// until the copy after [gap] is at the start (seamless).
class MarqueeText extends StatefulWidget {
  const MarqueeText(this.text, {this.style, this.animate = true, super.key});
  final String text;
  final TextStyle? style;     // merged over DefaultTextStyle
  final bool animate;
  static const double speed = 32;                     // dp per second
  static const Duration pause = Duration(seconds: 2);
  static const double gap = 48;                       // dp between the copies
}
```

Contract:
- **Measuring:** `LayoutBuilder` and a `TextPainter` with the merged style, `Directionality`,
  `MediaQuery.textScalerOf` and `maxLines: 1`. It fits when the painter's width ≤ `maxWidth`. Dispose the painter.
- **Height:** one line at the current text scale in every state (no jump when it starts or stops).
- **Motion:**
  - `SingleTickerProviderStateMixin`. One controller, `repeat()`, duration `pause + (width + gap) / speed`. The
    first `pause` fraction is flat (`TweenSequence`: constant 0, then linear 0 → width + gap).
  - Painting: `RepaintBoundary` → `ClipRect` → `OverflowBox(maxWidth: ∞, alignment: start)` →
    `Transform.translate(dx: ∓offset)` → `Row[Text, SizedBox(gap), Text]`. `softWrap: false`.
- **RTL:** the start is the right edge; the content moves right (`dx = +offset`). Ellipsis at the end (left).
- **Restart:** only when `text`, the effective style, `maxWidth`, the text scale or the direction changes. A parent
  rebuild with the same inputs keeps the phase. Switching `animate` or `disableAnimations` at run time stops at
  rest (ellipsis) or starts after `pause`.
- **Semantics:** `Semantics(label: text, excludeSemantics: true)` around the moving content, so it is read once
  and in full. The static states are plain `Text`, which already reads in full.
- **Tickers:** the vsync follows `TickerMode`, so it stops under a pushed route. Dispose the controller.

Rejected: the `marquee` package (a dependency for ~120 lines; golden rule 3).

> **As built (2026-12-05, coordinator):** the seamless two-copy loop above was replaced by back-and-forth motion
> with one copy, `endPause` 1.5 s and a 16 dp `fade` on the hidden side(s) (BP3). On the emulator the 48 dp loop
> gap read as an odd empty space next to short notes. The restart key uses font metrics, not colour, so a theme
> switch does not restart it.

### 3.2 Kit: chip tones — `lib/core/ui/status_chip.dart` (Dario)

`StatusTone` gains two **filled** tones. The doc says "meaning or kind, mapped to theme roles". Existing tones
are unchanged.

| Tone | Text | Fill | Border | Used for |
|---|---|---|---|---|
| `secondary` (new) | `scheme.secondary` | `scheme.secondary` α 0.14 | none | roaster |
| `primary` (new) | `scheme.primary` | `scheme.primary` α 0.12 | none | roast date |
| `positive` | `scheme.tertiary` | transparent | `tertiaryOutline` | grams left |
| `neutral` | `onSurfaceVariant` | transparent | `outline` | opened |

- The alphas match mockup B; Dario may tune them.
- Text contrast must be ≥ 4.5 : 1 over the fill composited on `surface` and on `surfaceContainer`, in light and
  dark (tested).
- No hex value outside `theme.dart`.

### 3.3 Kit: `PickerField`, `DateField`, `showChoiceSheet` (Dario)

- `PickerField` gains:
  - `Widget? content`: shown instead of `value`'s text. With `content`, the field counts as filled.
  - `String? hintText`: shown inside the empty field. With a hint, the label floats
    (`FloatingLabelBehavior.always`), as Material requires to show a hint.
- `DateField` gains `hintText` and `helperText`, passed through.
- `showChoiceSheet` (and `_ChoiceSheet`) gains `Widget Function(T option, bool selected)? titleOf`.
  - When set, it replaces the `TaggedLabel` title.
  - `labelOf` still feeds search and the create check.
  - `selected` = the option is the current value.
  - The other sheet entry points (`showPickSheet`, `showMultiChoiceSheet`) gain it only when a caller needs it.

### 3.4 Row — `lib/core/stock/lot_choice_row.dart` (Dario, new)

```dart
/// A bag as the brew form's picker shows it, in the sheet and in the field
/// (owner R18): name, chips, notes.
class LotChoiceRow extends StatelessWidget {
  const LotChoiceRow({required this.choice, required this.defaultThreshold, this.animate = false, super.key});
  final LotChoice choice;
  final int defaultThreshold;   // settings lowStockDefaultGrams
  final bool animate;           // lines 1 and 3 may scroll (BP2)
}
```

> As built (docs/DESIGN.md): `LotChoiceRow` takes plain values (`name`, `roaster`, `gramsLeft`, `low`,
> `roastDate`, `openedDate`, `notes`, `semanticLabel`, `animate`) instead of `choice` + `defaultThreshold`,
> so it stays free of stock types.

Layout: `Column(start, min, spacing: Spacing.xs)`.
1. `MarqueeText(coffee.name, animate: animate)` in the inherited style (tile title / field input style).
2. `Wrap(spacing: Spacing.xs, runSpacing: Spacing.xs)` of dense `StatusChip`s, each only when its value exists
   (§0 BP4/BP5).
   - Roaster: trimmed, non-blank.
   - Grams: `l10n.unitGramsDecimal(remainingGrams)`, plus the icon when `statusWith(defaultThreshold) != ok`.
   - Roast: `lotRowRoasted(date)`.
   - Opened: `lotRowOpened(date)` from `stock.effectiveOpenedDate`.
   - Dates use `DateFormat.MMMd(locale)`, or `yMMMd` outside the current year (BP7). This is a private helper in
     the file.
3. Notes line when `lotChoiceNotes(choice)` is not null: `MarqueeText(notes, style: bodySmall in onSurfaceVariant,
   animate: animate)`.

The whole row is wrapped in `Semantics(label: lotChoiceLabel(l10n, locale, choice, defaultThreshold),
excludeSemantics: true)`. No colour dot and no photo.

### 3.5 Picker wiring — `lib/core/stock/lot_field.dart` (Sergio)

Pure helpers, reused by the row, the sheet and the tests:

```dart
/// Bag notes, " - ", coffee notes (either alone), whitespace runs as one space; null when both are blank.
String? lotChoiceNotes(LotChoice c);

/// What the sheet's search matches: name, roaster, bag notes, coffee notes (BP9).
String lotChoiceSearchText(LotChoice c);

/// The full sentence a screen reader reads for a row (BP15). It replaces the old one-line label.
String lotChoiceLabel(AppLocalizations l10n, String locale, LotChoice c, int defaultThreshold);
```

The `lotChoiceLabel` parts are joined with ", ":
- the name;
- the roaster;
- `lotRowGramsLeft(grams)`;
- the status word (`stockStatusLow` / `stockStatusFinished` / `stockStatusOverdrawn`) when not ok;
- `lotRowRoastedFull(date)`;
- `lotRowOpened(date)`;
- the notes.

`LotField`:
- Reads `settingsProvider.select((s) => s.lowStockDefaultGrams)`.
- The field: `PickerField(content: current == null ? null : LotChoiceRow(choice: current, defaultThreshold: t,
  animate: true), …)`. The helper (grams after the brew) and the clear button are unchanged.
- The sheet: `showChoiceSheet<LotChoice?>(…, labelOf: (c) => c == null ? l10n.brewNoLot : lotChoiceSearchText(c),
  titleOf: (c, selected) => c == null ? Text(l10n.brewNoLot) : LotChoiceRow(choice: c, defaultThreshold: t,
  animate: selected), searchable: true)`.

### 3.6 Text scale, RTL, small screens

- **Text scale 2 at 360 × 640:** the sheet rows and the field have no overflow. Lines 1 and 3 stay one line
  (they scroll or end with "…"), and chips wrap. The sheet keeps its search field at the bottom and scrolls the
  rows.
- **RTL** (`Directionality.rtl`, no RTL locale ships today): the rows mirror (start = right). Marquee as in §3.1.
  Chips flow from the right.
- **Light and dark:** chip contrast as §3.2.

### 3.7 Bag form — `lib/features/stock/ui/widgets/lot_fields.dart`, `lot_form_screen.dart` (Sergio)

- `LotFieldsController`:
  - `openedDate`, initialised from `lot?.openedDate` and null for a new bag (no "today" default).
  - A setter that notifies, like `purchaseDate`.
  - `toDraft()` passes it.
- `LotFields` gains `final DateTime? firstBrewedAt;`. After the purchase date field it shows `DateField(label:
  l10n.lotOpenedDate, value: controller.openedDate, onChanged: …, hintText: …, helperText: l10n.lotOpenedHelper)`.
  - `hintText` = `lotOpenedFirstBrew(DateFormat.yMMMd(locale).format(openedDateOf(null, firstBrewedAt)!))` when
    `firstBrewedAt != null`, else null.
- `LotFormScreen` passes `widget.stock?.firstBrewedAt`. The coffee form's first bag passes nothing.

### 3.8 "aperto da N giorni" — `lib/features/stock/ui/widgets/lot_tile.dart` (Sergio)

`_ageText` appends ` · ${l10n.stockOpenedDays(daysSince(opened))}` when `stock.effectiveOpenedDate != null`, the
bag is not archived and the status is `ok` or `low` (BP14). With no roast or purchase date the line is only that
text. Both `LotTile` users (coffee detail, Stock card compact rows) get it with no other change.

### 3.9 Strings (`lib/core/l10n/app_en.arb` + `app_it.arb`, with `@` descriptions)

| Key | EN | IT |
|---|---|---|
| `lotOpenedDate` | Date opened | Data di apertura |
| `lotOpenedFirstBrew` (`{date}` String) | First brew: {date} | Primo caffè: {date} |
| `lotOpenedHelper` | If empty, the day of the first brew counts. | Se vuota, vale il giorno del primo caffè. |
| `lotRowRoasted` (`{date}` String) | roasted {date} | tost. {date} |
| `lotRowRoastedFull` (`{date}` String, semantics) | roasted {date} | tostato il {date} |
| `lotRowOpened` (`{date}` String) | opened {date} | aperto {date} |
| `lotRowGramsLeft` (`{grams}` String, semantics) | {grams} g left | {grams} g rimasti |
| `stockOpenedDays` (`{days}` int, plural) | `=0{opened today} =1{opened 1 day ago} other{opened {days} days ago}` | `=0{aperto oggi} =1{aperto da 1 giorno} other{aperto da {days} giorni}` |

The warning icon has no own string: the row's semantics already say the status (BP15).

Reused: `brewLotField`, `brewNoLot`, `unitGramsDecimal`, `stockStatusLow`, `stockStatusFinished`,
`stockStatusOverdrawn`, `catalogSearchHint`.

## 4. Acceptance criteria

1. **Long name, closed field:** with a 60-character coffee name, the field shows it on one line and it scrolls
   (2 s pause, loop). Chips sit on line 2 and the notes on line 3. Typing a dose does not restart the scroll.
2. **Sheet:** only the selected bag's row scrolls. Other long names end with "…". Short names never move.
3. **Reduced motion:** with `disableAnimations` on, nothing moves (no ticker runs) and long texts end with "…".
4. **Chips:**
   - Roaster brown filled, grams green outlined, roast red tinted, opened neutral outlined. The same type has
     the same colour on every bag.
   - A missing value has no chip.
   - Low, finished and overdrawn add the warning icon and keep the green.
   - There is no colour dot.
   - Contrast is ≥ 4.5 in light and dark.
5. **Notes line:**
   - bag "Aperto col nuovo macinino" + coffee "Fruttato" → "Aperto col nuovo macinino - Fruttato";
   - only one of them → only that one;
   - neither → no line 3;
   - a multi-line note shows on one line.
6. **Search:** "gardelli" finds bags of that roaster; a word from a bag's notes or from its coffee's notes finds
   it; "250" does not match grams.
7. **Opened date:**
   - Empty field + first brew on 28 Nov → the chip shows "aperto 28 nov" and the tile "aperto da N giorni".
   - Set 25 Nov → 25 Nov wins.
   - Clear it → back to 28 Nov.
   - Delete the first brew → the next brew's day.
   - No brew and no date → no chip and no tile text.
   - A brew at 00:30 local time on 29 Nov (23:30 UTC on 28 Nov) counts as 29 Nov.
   - A removal alone opens nothing.
8. **Bag form:** with brews, the empty field shows "Primo caffè: 28 nov 2026" and the helper. Saving keeps
   `openedDate` null. A picked date is saved date-only and survives a time-zone change.
9. **Accessibility:** TalkBack/semantics read one full sentence per row, including the whole name and notes,
   once. At text scale 2 on 360 × 640 there is no overflow in the sheet or the field. RTL mirrors and scrolls
   rightwards.
10. **Export:**
    - Export → import (replace) → export is byte-identical with an `openedDate`.
    - A v19 file imports with `openedDate` null.
    - A zone-less `"openedDate":"2026-11-28"` imports as that day.
    - Merge: newer `updatedAt` wins.
11. **Migration:** upgrading a v19 database keeps every row; `openedDate` is null.
12. EN and IT everywhere, no hard-coded strings, `flutter analyze` clean, the touched areas' tests pass, and the
    full suite runs once before review.

## 5. Tasks

### Dario (D1–D2) — kit and strings
- **D1 kit:**
  - `lib/core/ui/marquee_text.dart` (new, §3.1).
  - `lib/core/ui/status_chip.dart` (tones `secondary`, `primary`, §3.2).
  - `lib/core/ui/picker_field.dart` (`content`, `hintText`).
  - `lib/core/ui/date_field.dart` (`hintText`, `helperText`).
  - `lib/core/ui/choice_sheet.dart` + `choice_sheet_view.dart` (`titleOf`).
- **D2 row and strings:**
  - `lib/core/stock/lot_choice_row.dart` (new, §3.4). It uses Sergio's pure helpers from §3.5: write them first
    or stub them with the agreed signatures.
  - ARB keys of §3.9.
  - `docs/DESIGN.md`: the kit lines for `MarqueeText`, the new chip tones, `LotChoiceRow`, and the updated
    picker line (around the `sortLotChoices` paragraph).

### Sergio (S1–S4)
- **S1 data:**
  - `lib/core/db/tables/lots_table.dart`.
  - `lib/core/db/app_database.dart` (v20, `from19To20`).
  - `drift_schemas/app_database/drift_schema_v20.json` and `app_database.steps.dart` (make-migrations).
  - `lib/core/stock/stock_math.dart` (`openedDateOf`, `LotStock.firstBrewedAt`, `effectiveOpenedDate`).
  - `lib/core/stock/lots_repository.dart` (`min(brewedAt)`, `LotDraft.openedDate`, insert and update).
- **S2 export:**
  - `lib/core/export/export_tables.dart` (`dateOnlyColumns`).
  - `lib/core/export/export_migrations.dart` (`19: _same`).
- **S3 picker:** `lib/core/stock/lot_field.dart` (`lotChoiceNotes`, `lotChoiceSearchText`, `lotChoiceLabel`, the
  `LotField` wiring of §3.5).
- **S4 bag form and tile:**
  - `lib/features/stock/ui/widgets/lot_fields.dart`, `lib/features/stock/ui/lot_form_screen.dart` (§3.7).
  - `lib/features/stock/ui/widgets/lot_tile.dart` (§3.8).
- **Order:** S1 → (S2 ∥ D1) → S3 helpers → D2 → S3 wiring, S4. Record any contract deviation inline in this
  spec, marked by task.

### Tommaso (T1–T5) — lean, real behaviour, no language × theme matrix
- **T1 migration:** `test/drift/app_database/migration_v19_v20_test.dart`: v19 data intact, `opened_date` exists
  and is null.
- **T2 stock and repository:**
  - `test/core/stock/stock_math_test.dart`: `openedDateOf`:
    - stored wins;
    - fallback = the local day across midnight (set `TZ`, or build the instant from a local `DateTime`);
    - none.
  - `test/core/stock/lots_repository_test.dart`:
    - `firstBrewedAt` = the earliest of 3 brews;
    - it is unaffected by removals and by the sums (no row multiplication);
    - it moves when the first brew is deleted;
    - `openedDate` round-trips through insert and update.
- **T3 export:**
  - `test/fixtures/export/v19.json`.
  - Round trip byte-identical with `openedDate`.
  - `exportSteps` v19 → v20.
  - The importer reads a zone-less date as that day.
  - The registry guards pass.
- **T4 kit widgets:** `test/core/ui/marquee_text_test.dart`:
  - fits → no running animation;
  - overflow + animate → offset 0 during the pause, > 0 after it, back to rest after one cycle;
  - `animate: false` and `disableAnimations` → ellipsis and no ticker;
  - a parent rebuild keeps the phase;
  - a text change restarts;
  - semantics = the full text once;
  - RTL moves rightwards;
  - height is equal in every state at text scale 1 and 2.

  `status_chip_test.dart`: contrast of the new tones in light and dark.
- **T5 picker and stock UI:**
  - `test/core/stock/lot_field_test.dart`, extended:
    - the field shows the row;
    - the sheet animates only the selected row;
    - search by roaster and by notes;
    - no chip for missing values;
    - the warning icon when low;
    - `lotChoiceNotes` combinations;
    - text scale 2 at 360 × 640 with no overflow (sheet and field).
  - `test/features/stock/lot_form_test.dart`: the hint and helper with brews, saving empty keeps null.
  - `lot_tile`: "aperto da" shown and hidden by status.
- **Note:** a scrolling marquee repeats forever, so `pumpAndSettle` times out while one is on screen. Tests with
  long names use `pump(duration)`, or wrap in `MediaQuery(data: …copyWith(disableAnimations: true))`. Check the
  existing brew form tests for long names.
- Run `flutter test test/core/stock test/core/ui test/core/export test/drift test/features/stock
  test/features/brew` while working; the full suite runs once before Rita.

## 6. Out of scope
Opened date in the CSV, in Stats or as a Stock sort or filter; showing the opened date in the brew detail or the
Diary; marquee anywhere else (other pickers keep `TaggedLabel`); auto-filling the field on the first brew
(ADR-0055 option C, rejected).
