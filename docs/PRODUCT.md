# Product spec

Decisions agreed with the product owner on 2026-11-29. Changes to this file need owner approval.

## Goal

Store and rate coffees and the brews made with different methods; keep a virtual
stock of coffee bags that decreases as brews are logged.

## Platforms and distribution

- Android 8.0+ (API 26) and iOS 15+.
- Distribution: Google Play and/or APK on GitHub Releases. iOS distribution TBD.

## Non-functional requirements

| # | Requirement |
|---|---|
| N1 | All data exportable in a structured format, and re-importable. |
| N2 | Works fully offline. Online features are optional (Google Drive backup, dataset sync). Coffee links need no network in the app; only the optional web page for people without the app is online (R15). |
| N3 | Lightweight install size and memory footprint. |
| N4 | Versioned on git (private GitHub repo). |
| N5 | Theme: light / dark / system. |
| N6 | Languages: English (default), Italian. Extensible. |
| N7 | Code reuse: no parameter-only copies of code. |
| N8 | Metric units only (g, ml, °C). |

## Features

### F1 — Settings
- Theme mode (light / dark / system), language, handedness (left / center-left / center-right / right; owner round 5: an old
  `center` setting or backup reads as center-left: the left layout moved toward the centre, as the owner described
  the old Center. Action pairs and the FAB row now follow the left side's order, so they may be swapped compared
  with the old center).
- Handedness applies to **all** primary action buttons (FAB, timer, save, add).
- Low-stock threshold (default value, overridable per lot).
- "How was the coffee?" reminder delay in minutes (configurable, can be disabled): local notification
  (inexact on Android), in-app prompt while the app is open.
- Timer: haptics on/off, sound on/off (own timer sounds, silent in silent/vibrate mode, ADR-0034; F1 OF11),
  keep screen awake on/off.

### F2 — Coffees and stock (magazzino)
- **Coffee** = product record: roaster, name, origin country/region, variety, process,
  roast level, flavor notes, photo, notes.
- **Lot** = one purchase of a coffee: weight (g), roast date, purchase date, opened date (R18, optional), price,
  notes. Price per kg is shown and editable next to the price but derived, never stored (F1 OF8).
- **Opened date** (R18, owner 2026-12-05): empty = the day of the bag's first brew counts (shown as a hint in the
  bag form); neither = none. The coffee detail and Stock show "opened N days ago" on active bags (ADR-0055,
  [specs/r18-bag-picker-rows.md](specs/r18-bag-picker-rows.md)).
- Remaining grams = lot weight − sum of doses of brews using the lot − grams removed from it (R17).
- Using more than remaining: **warn, allow negative** (not an inventory system). Same for a removal.
- **Remove grams** (R17, owner 2026-12-04): grams can leave a bag without a brew (given away, spilled…) from the
  bag's menu (or the coffee's menu in Stock): grams + optional reason, one SnackBar with Undo, a row in the bag's
  history (bag screen, with its brews; Delete gives the grams back), exported. Not counted in Stats. No "set
  remaining" correction, no swipe. Details: [specs/r17-bag-remove-grams.md](specs/r17-bag-remove-grams.md).
- Low-stock alert below a configurable threshold.
- Finished lots are **archived** (hidden from pickers, kept in history). Setting
  "auto-archive finished lots": when on, a lot reaching ≤ 0 g is archived automatically; when off,
  the app proposes "Archive this lot?" when it runs out. Manual archive/unarchive always possible.
- **Origin country**: picked from a list of coffee-producing countries (localized EN/IT); if missing,
  the user adds a new one on the spot. Used later by the origins map (F10).
- **Process, roast level, variety**: predefined localized lists + user-added custom values
  (owner decision 2026-11-29). One shared "list + custom" mechanism for all of them.
- Coffee photo is **not** in M2: it arrives with OCR in M7 (owner decision 2026-11-29). M7 rules (one photo
  per coffee, long edge 1600 px, location/camera/date metadata removed) are pending decisions O1, O9 under F7;
  this line is replaced by the validated rules after the final test.

### F3 — Equipment
- Brew methods. Built-in: V60, Chemex, Espresso, AeroPress, French Press, Moka,
  Siphon, Hoop, Cold Brew. Users can add custom methods (name, icon, has bloom, fields shown).
- Grinders: user-configurable list (name, notes; optional click range + step and RPM range, F1 OF2–OF3).
- Waters (owner request 2026-12-02, R4): user-configurable list like grinders (brand, type, label analysis values,
  read from the bottle label with OCR); chosen per brew. Decisions WA1–WA15 below.
- Recipes: saved templates per method (dose, water, temperature, grinder, grind setting).
- Decisions below are **Coordinator decision — validate at final test** (the owner delegated product
  decisions until the first final version, 2026-11-30). Details: [specs/m3-equipment.md](specs/m3-equipment.md).
  - P1: Equipment lives in Settings: section "Equipment" (Brew methods, Grinders, Recipes) and section
    "Coffee lists" (one row per catalog kind). No new tab.
  - P2: Built-in methods: icon, fields and ratio editable; archive/unarchive (R8: "keep but hide" is always Archive); reset to defaults. Not renamed, not deleted.
  - P3: No manual reordering: built-ins in fixed order, then custom A–Z; the brew picker (M4) shows
    recently used methods first.
  - P4: Dose is always recorded for every method (stock depends on it).
  - P5: Bloom and pours are timer phases toggled per method; "has bloom" = bloom on.
  - P6: Ratio from water or from yield, chosen per method; the choice is shown only when both are on.
  - P7: New custom method: cup icon, dose + water + temperature + grinder + grind setting, no timer
    phases, ratio from water.
  - P8: Built-in defaults: V60/Chemex water + temperature + grinder + setting + bloom + pours;
    Espresso yield + temperature + grinder + setting (ratio from yield); AeroPress as V60 without pours;
    French Press, Siphon, Hoop water + temperature + grinder + setting; Moka and Cold Brew water +
    grinder + setting. **R10 (ADR-0047):** every built-in also has the yield, "Coffee in cup" / "Caffè in
    tazza" (optional, filled after the brew); the ratio basis is unchanged. Existing installs gain it on
    every built-in except espresso (which already had it; if the user removed it there, it stays removed).
  - P9: Recipes store dose, water, yield, temperature, grinder, grind setting, notes and (R10, ADR-0047) a
    pour plan: the bloom water grams and the grams of each pour in order; values for
    fields the method doesn't show are dropped on save. *(R12, ADR-0049: the plan is one ordered step list;
    a grams-only plan has no times; a guided recipe, P9c, adds times and action steps.)*
  - P9c (R12, owner 2026-12-03; details in [specs/r12-guided-recipes.md](specs/r12-guided-recipes.md), GR1–GR14):
    a **guided recipe** ("Guided recipe" switch) plans its steps in time: Blooming (0:00–end, grams), pours
    (start–end, grams), fixed actions (Swirl, Stir, Press, Flip, Steep, Drawdown ends) and free-text notes.
    Blooming and pours only when the method has them (the built-in AeroPress has no timed pours: pending owner
    check, spec §13 Q1); actions on every method. Three classic guided recipes come from Sync online.
  - P9b (R10, ADR-0047): each pour of a brew and the bloom water have optional grams (the water of that
    pour, not the scale reading), entered after the timer on the brew form or on the edit-times page. A
    linked recipe pre-fills them by order while none are typed. When every part has grams, an empty water
    is filled with their sum; a different water only gets the hint "Pours add up to 240 g". The detail
    shows what the grounds retained (water − cup, and per gram of dose) and the form estimates an empty cup
    as water − 2 g × dose, or with the user's own average retention after 3 brews of that method.
  - P10: Deleting a custom method deletes its recipes (confirm with count). A grinder used by a recipe
    can't be deleted (archive it). From M4, a method or grinder used by brews can't be deleted (hide/archive).
  - P11: Recipes have no archive; delete is always allowed.
  - P12: Grinders can be created on the spot from the grinder picker; names may repeat.
  - P13: Coffee lists edit custom values only (add, rename, delete); labels unique per kind; deleting a
    value used by coffees asks for a replacement or "Remove from those coffees".
  - P14: Grams with up to 1 decimal; temperature in whole °C, 0–100.

### F4 — Brew logging and timer
- Choose method, lot (optional), optionally a recipe to prefill.
- Fields per method come from the method configuration: dose, water / yield, ratio (computed),
  grinder + setting, water temperature, notes.
- Timer with one big button: tap 1 start → tap 2 end of bloom (methods with bloom) →
  further taps mark pours → long-press / final control stops. Marks are editable afterwards.
- Haptics, sound and keep-awake per settings.
- Grind: clicks / RPM sliders when the grinder has a range, else free text; the timer shows a compact
  timeline strip and one split line (F1 OF4, OF5, OF9, OF10).
- After N minutes (configurable) a local notification (inexact on Android) asks "How was the coffee?" and
  opens the rating; while the app is open an in-app prompt is shown instead.
- Decisions below are **Coordinator decision — validate at final test** (owner delegation, 2026-11-30).
  They refine the bullets above (B5 replaces the long-press stop). Details: [specs/m4-brew.md](specs/m4-brew.md).
  - B1: One screen, no wizard: Method → Coffee (bag) → Recipe → the method's values → Notes; the timer bar
    is pinned at the bottom (thumb zone).
  - B2: Defaults: the most recently used visible method (else the first in list order); the bag of the most
    recent brew if still active (else none). Values start empty unless a recipe is picked.
  - B3: The bag is optional ("No bag"). The picker lists active bags plus the current one, recently used
    first, searchable; it shows the grams left after this brew and warns, without blocking, when negative.
    R18: each bag is one row, the same in the sheet and the closed field: name on one line (scrolls only when it
    does not fit; in the sheet only the selected row), chips (roaster, grams left, roast date, opened) in fixed app
    colours, then bag + coffee notes on one line. Search matches name, roaster and notes
    ([specs/r18-bag-picker-rows.md](specs/r18-bag-picker-rows.md)).
  - B4: Recipe is shown when the method has recipes (or the brew links one). Picking one overwrites every
    value field, blanks included. Changing the method clears the recipe link (values stay).
  - B5–B7, B10 (the Stop/Resume pill) are **superseded by R8** (ADR-0044, OWNER_DECISIONS "Brew timer"): icon-only
    buttons, the big one shows the next action, pours are start–end intervals, a real Pause (Resume continues),
    Undo last tap and Reset timer; Save after Pause. Read "Stop" below as Pause.
  - B5: Big handed pill (≥ 72 dp): Start → End bloom → Pour N (repeats) → Stop when nothing else can be
    marked. While the pill is not Stop, a smaller Stop sits beside it on the inner side. No long-press.
  - B6: Accident-proof: every timer control ignores taps within 500 ms of the previous timer action. Stop is
    reversible: after Stop the secondary button is Resume (continues from the original start). Save is
    never offered while the timer runs.
  - B7: After Stop the pill becomes Save. Before the timer starts, a smaller Save sits beside Start (brews
    logged without the timer).
  - B8: Times are edited on an "Edit times" page (tap the time when not running): total, bloom end, pours
    (add/remove); it is also the manual entry (e.g. cold brew in hours). Input `m:ss` or `h:mm:ss`, a plain
    number = seconds; shown as `m:ss` (`h:mm:ss` from 1 h), seconds rounded down.
  - B9: Brew date/time = when the timer was started, else when the brew is saved. Not editable yet.
  - B10: The method cannot change while the timer runs. After Stop it can; marks for phases the new method
    lacks are dropped on save.
  - B11: Editing never drops stored data: the edit form shows the method's fields plus every field (and
    timer phase) the brew already has a value for.
  - B12: Each accepted timer tap gives a haptic (heavy for start/stop/resume, medium for bloom/pour) and the
    system click, per settings. *(Changed in F1, OF11: own vibration and sounds, ADR-0034.)* The screen stays awake only while the timer runs (setting on).
  - B13: Diary: newest first, grouped by day (Today, Yesterday, then the date). A row shows the coffee (or the
    method when there is no bag) and `method · dose · ratio · time`. Row menu: Delete (confirm). Tap opens
    the detail.
  - B14: Brew detail shows every stored value, even fields the method no longer lists. Handed FAB: Edit.
    Menu: Delete. *(Since R4/R7: the FAB is Rate (star) on an unrated brew, none on a rated one; Edit, Remove
    rating and Delete are in the menu.)* Deleting gives the grams back to the bag; a bag archived by that brew stays archived.
  - B15: Limits: total time ≤ 48 h; at most 30 pour marks.
  - B16: Several bags auto-archived by one save → one SnackBar with the count and one Undo.
  - B17: A running timer is not recovered if the OS kills the app in the background (deferred).
  - B18 (R12, ADR-0049): with a **guided** recipe linked, Start runs the plan: the screen shows the elapsed time,
    the planned timeline, a "now" card ("Pour 105 g until 1:05", "≈ 37 g poured", "total ≈ 82 / 250 g") and the
    next step; the Blooming and pour times and grams are recorded from the plan with no taps. Controls: Pause
    (holds the plan), Next step (the next step now, the rest shifts), Undo. A light cue 3 s before each step and
    a strong one at its start (timer settings). The timer never stops on its own: after the plan it says to
    pause when the coffee stops dripping. The plan is fixed at Start; a recipe or method change afterwards makes
    the rest manual. Points marked *coordinator decision (to validate)* in the spec are pending owner check.

### F5 — Rating
- Overall score 1–10.
- Per-attribute scores 1–10: aroma, acidity, body, sweetness, aftertaste.
- Flavor tags from the SCA flavor wheel (+ custom tags). Free notes.
- Decisions below are **Coordinator decision — validate at final test** (owner delegation, 2026-11-30).
  Details: [specs/m5-rating.md](specs/m5-rating.md).
  - R1: Rating has its own screen, opened from the brew detail FAB, the diary row star, the notification and
    the in-app prompt. It is not part of the brew form.
  - R2: Overall 1–10 is required to save a rating; whole numbers only. Attributes, tags and notes are optional.
  - R3: Score input = a 10-segment bar with the numbers visible: tap a segment or slide across, with a
    selection haptic per change. 1 is always on the left (not mirrored by handedness).
  - R4: Attributes (aroma, acidity, body, sweetness, aftertaste) sit in a collapsed "Taste details" section,
    open when the rating already has any. Tapping the selected segment again clears an attribute.
  - R5: Flavor tags use the same list as coffee flavor notes, grouped by wheel category in the picker,
    searchable; custom tags are created on the spot and appear under "Added by you".
  - R6: Built-in flavors = the SCA wheel vocabulary (3 tiers; inner terms like "Fruity", "Berry" are
    selectable), keeping all M2 terms; laboratory terms left out. Flavor lists follow wheel order, not A–Z.
  - R7: Rating notes are separate from brew notes (taste vs. process).
  - R8: Diary: a rated row shows its overall score as a chip (`8/10`); an unrated row shows a star "Rate" button.
  - R9: Brew detail: handed FAB "Rate" / "Edit rating". Menu: Edit brew, Remove rating (rated only, confirm),
    Delete. A "Rating" section shows score, attributes, tags and notes, or "Not rated yet".
  - R10: Reminder time = brew saved + delay (setting, default 15 min, 0 = off, at most 240 min). Only brews
    created with the reminder on, and only before they are rated. Editing a brew does not move the time.
  - R11: App in the foreground at that time → in-app prompt ("How was Ethiopia Guji?" + Rate), no system
    banner. In the background → system notification "How was the coffee?" / "Ethiopia Guji · V60"; tap
    opens the rating screen (back returns to where the app was, or the Diary).
  - R12: Notification permission is requested (system prompt, no pre-prompt) when a new brew is saved with
    the reminder on, and when the delay goes from Off to a value. If notifications are off, Settings shows a
    "Notifications are off" row that asks again or opens system settings; the in-app prompt still works.
  - R13: Changing the delay applies to brews still waiting; Off cancels pending reminders.
  - R14: Rating, opening the rating screen, or deleting the brew cancels its reminder. A missed reminder is
    never re-sent after its time.
  - R15: Android timing is inexact (may arrive a few minutes late in battery saving); reminders pending
    during a reboot come back when the app is next opened.
  - R16: No half points, no per-method attributes, no reminder for imported brews.

### F6 — Export / import / backup
- Export: ZIP containing `data.json` (versioned schema) + `photos/`. CSV export of brews.
- Import: restore from the ZIP (replace or merge — see ARCHITECTURE).
- Optional backup to a user-chosen cloud folder (iCloud Drive / Google Drive) through the
  system file picker. No account, no SDK, no API keys.
- Decisions below are **Coordinator decision — validate at final test** (owner delegation, 2026-11-30).
  Details: [specs/m6-export.md](specs/m6-export.md).
  - E1: Settings → last section "Data" → one row "Backup & export" (subtitle = backup status, red when it
    fails) → a page with Export, Restore and Automatic backup. No new tab.
  - E2: Export asks "Share…" or "Save to…" first, then builds the file with a progress dialog and opens the
    system share sheet or "save as" picker.
  - E3: File names (local time): `coffee-diary-YYYYMMDD-HHmm.zip`, `coffee-diary-brews-YYYYMMDD-HHmm.csv`;
    automatic backup `coffee-diary-backup.zip`.
  - E4: CSV: every brew, oldest first, one row per brew; comma-separated, `.` decimals, UTF-8 with BOM, CRLF;
    headers and labels in the app language; local dates `yyyy-MM-dd HH:mm`; whole seconds; multi-values
    joined with `; `; formula-safe text cells.
  - E5: Import: pick a file → checked first → a sheet shows its date, app version and counts → Merge
    (primary, handed) or Replace all data (secondary, confirmed). A `.zip` backup or a bare `data.json`.
  - E6: Merge adds what is new and keeps the most recently edited version of each item; the phone's settings
    stay. Items deleted on this phone after the backup come back; same-name custom values from two phones
    both stay.
  - E7: Replace deletes everything on the phone and loads the backup, settings included.
  - E8: Nothing is half-imported: a damaged file, a file from a newer app or one with impossible values is
    refused whole, with a reason; the data is untouched.
  - E9: Undo: a private copy of the data is kept before every import; Undo in the SnackBar (no confirm) and
    "Undo the last import" on the page until the next import (destructive confirm first). Undo swaps: it
    keeps a copy of the current data before restoring, so an undo can itself be undone. *(Amended
    2026-11-30.)*
  - E10: Automatic backup is off by default. Android — "Cloud backup" (Google Drive, one file) and "Backup to
    a folder", where a "Coffee Diary" folder is created; iOS — only the folder, "Coffee Diary" created inside
    (F1 OF13, ADR-0036, F2). One destination is active; choosing it turns automatic backup on and backs up at
    once. *(Owner request 2026-12-01, rc.5: cloud backup is an explicit row, not inside "Backup location";
    switching destination asks first.)* *(R16: on Google Drive, not when a backup is already there — DR1.)*
  - E11: Backup 2 minutes after the last change while the app is open, right away when the app is left, or on
    the next start if the app was closed first. No schedule. "Back up now" always available.
  - E12: One rolling backup file, replaced each time (a safety copy, not a history); Export makes copies to
    keep.
  - E13: Location gone or access lost: automatic backups pause and Settings/page show "Can't reach the backup
    location. Choose it again." No notification. Other failures retry on the next change.
  - E14: Photos are not exported yet (M7); the backup format already has their place. (From M7 the backup ZIP
    carries the coffee photos under `photos/`.)

### F7 — Photo recognition (OCR)
- On-device text recognition from a bag photo **prefills** the coffee form; the user corrects it.
- The photo is saved as the coffee's photo the first time; the user can change it anytime.
- Decisions below are **Coordinator decision — validate at final test** (owner delegation, 2026-11-30).
  Details: [specs/m7-photo-ocr.md](specs/m7-photo-ocr.md).
  - O1: One photo per coffee (normally the bag front). Extra sides (back label) are used only for reading and
    are not kept.
  - O2: Entry points: Stock tab — a small camera button above "Add coffee", same handed side ("Add coffee from
    photo"); the photo area at the top of the coffee form (new and edit). No new tab.
  - O3: Camera or gallery is asked each time ("Take a photo" / "Choose from gallery").
  - O4: New coffee: adding a photo reads the label and opens the review at once. Saved coffee: changing the
    photo only changes the photo; "Read the label" is in the photo menu.
  - O5: Review screen "Check the label": one row of chips per form field, in form order. Confident values for
    fields still empty are preselected. Selected chips go into the form: single-value fields are replaced,
    multi-value fields (varieties, flavors) are added to. Nothing is saved until the form's Save. Close = keep
    the photo, fill nothing.
  - O6: Unknown values next to a field word ("Variety: Wolisho") appear as "new value" chips (+ icon), not
    preselected; picking one creates the custom value when the form is filled. An unknown value on an origin
    line goes to Region.
  - O7: Up to 3 sides per reading ("Add another side"); the first photo stays the coffee photo.
  - O8: "All text read" is shown collapsed, with a switch "Add this text to the notes" (off by default).
  - O9: Stored photo: long edge 1600 px, JPEG quality 85 (≈ 0.2–0.5 MB); orientation fixed; location, camera
    model and date removed.
  - O10: Photos show on the coffee detail (top; tap = full screen with pinch zoom) and as a small thumbnail on
    Stock cards. Brew screens and pickers: no photo.
  - O11: Brew photos are not in M7 (the design allows them later).
  - O12: Label languages: Latin-script labels; field words understood in EN, IT, ES, PT, FR, DE. Non-Latin
    scripts are not read.
  - O13: Android size: offline OCR adds ≈ 6 MB to the Play download and ≈ 13 MB installed (arm64 release APK
    measured 22.1 → 35.1 MB); it works in airplane mode and without Google Play services. iOS: no size change.
  - O14: Camera access denied (iOS): a dialog explains it, with "Open Settings"; the gallery still works.
  - O15: Remove photo is in the photo menu; the file is deleted after Save.
  - O16: No internet permission in the Android release app (diagnostics of the OCR library can never be sent).
  - O17 (owner request 2026-12-01): "Add coffee" from a photo recognizes a coffee already in the diary (by
    name and roaster, origin and varieties as tie-break; archived coffees too) and offers "Add bag" instead:
    the bag form opens prefilled; the photo can become that coffee's photo if it has none (asked). Otherwise
    the new-coffee form's first bag is prefilled. Roast date (only next to a "roasted on"-type heading, never
    in the future, expiry dates ignored), net weight (ounces converted to grams) and a price with a currency
    are read. Nothing is saved without Save. Details: [m7 §12](specs/m7-photo-ocr.md#12-owner-request-2026-12-01-recognize-a-coffee-you-already-have-bag-facts).

### F8 — Statistics (after the base)
- Consumption over time, average scores per coffee / method / origin.
- Decisions below are **Coordinator decision — validate at final test** (owner delegation, 2026-11-30).
  Details: [specs/m8-stats.md](specs/m8-stats.md).
  - ST1: Stats is a 4th tab: Diary · Stock · Stats · Settings, with no add button. *(Order follows handedness
    from F1, OF1.)*
  - ST2: Filters bar at the bottom of the tab (period · Filters; the sheet also has method, roaster, process); period: 12 weeks (per week) · 12 months (per month, default)
    · All (per month; per year beyond 24 months). Shared with the origins map; not remembered after closing the
    app.
  - ST3: Periods follow the phone's calendar; weeks start on the language's first day (Monday in Italian,
    Sunday in US English); the current week/month is included.
  - ST4: Summary tiles: Brews · Coffee used · Average score ("12 rated") · Cost (only if a brew used a priced
    bag).
  - ST5: Consumption bar chart, Grams / Brews (default Grams); tapping a bar shows its value under the title;
    the latest bar is selected at first.
  - ST6: Average score by Coffee (default) · Method · Origin · Roaster, best first (ties: more ratings, then
    name); bar out of 10, one decimal, "N rated"; top 5 then "Show all (N)"; only rated brews; "No bag" /
    "Not set"; a coffee row opens the coffee; roasters grouped ignoring case.
  - ST7: Brew time per method (most timed brews first): median, middle half, count, min–max bar; each row its
    own scale.
  - ST8: Cost per cup (R9, owner): average cost of a brew (dose × price per kg ÷ 1000, i.e. dose × price ÷ bag
    weight), "Brewed coffee in total: …" and "N brews without price" under every filter; no priced brew →
    "Add a price to your bags to see costs." The brew detail shows the same cost as a "Cost" row. Spending:
    bags bought in the period (purchase date, else the day added). No currency symbol anywhere (prices are plain
    numbers).
  - ST9: Empty states: no brews at all → "No statistics yet" (no filters bar); empty period → "No brews in this
    period"; a card without data shows a one-line hint.
  - ST10: Under 1,000 g in grams, from 1,000 g in kg with one decimal; scores with one decimal; times `m:ss` /
    `h:mm:ss`; numbers and dates in the app language's format.
  - ST11: Live: saving, editing or deleting a brew, rating or bag updates the tab in place.
  - ST12: Not in M8: diary filters/search (after M10), custom date ranges, period comparisons, per-attribute
    averages.

### F9 — Share card
- Shareable image card for a brew/coffee, inspired by the idea of
  [ridemountainpig/coffee-diary](https://github.com/ridemountainpig/coffee-diary).
  That repo has **no license** → we write our own design and code from scratch; nothing is copied.

### F10 — Coffee origins map
- World map highlighting origin countries of coffees drunk. Fully offline using a bundled
  public-domain Natural Earth low-resolution country dataset. See ADR-0027 (supersedes ADR-0004).
- Decisions **pending owner validation at the final test**. Details: [specs/m10-origins-map.md](specs/m10-origins-map.md) §0.
  - G1: "Origins" card in the Stats tab after Consumption (small map, top 3, "Open map") → full-screen map page.
  - G2: Colour = brews in the period, 5 green steps (1–2 · 3–9 · 10–29 · 30–99 · 100+), legend under the map.
  - G3: Same period as the Stats tab; the map page has the same filters bar (plus "Colour by").
  - G4: Tap a country → sheet with its coffees brewed in the period; a coffee country without brews → message.
  - G5: List under the map: Countries, Other origins (custom, not on the map), Unknown origin.
  - G6: Small countries with brews show a tappable dot.
  - G7: Pinch/drag and + / − zoom from the whole world with a margin up to 8× (R21: buttons at the hand side,
    never centred); selected country outlined in brown.
  - G8: Natural Earth 1:110m, Equal Earth, no Antarctica; attribution caption and licences page entry.
  - G9: Custom origins are not placed on the map and cannot be assigned a country (ADR-0028).

### Owner feedback round 1 (F1)
- Owner requests from testing M6 on his phone; details filled in by the architect are **pending owner
  verification** (on his phone, before the F1 merge). Details: [specs/f1-owner-feedback.md](specs/f1-owner-feedback.md) §0, §10.
  - OF1: Bottom navigation follows handedness: right = Settings · Stats · Stock · Diary; left and center-left = Diary first, center-right = right order (round 5).
  - OF2–OF3: Grinder clicks (min, max, step 1 · 0.5 · 0.25 · 0.1) and RPM (min, max, multiples of 10), optional.
  - OF4–OF5: Brew/recipe form: clicks and RPM sliders (− / + and clear) when the grinder has a range, else free
    text; stored as numbers, never checked against the grinder's current range; another grinder clears them.
  - OF6: Origins ordered by production (USDA 2025/26, then FAOSTAT 2024); custom origins after them A–Z.
  - OF7: Multi-choice sheets apply on dismiss (tap outside, swipe, Back); no Done button.
  - OF8: Bag price per kg, derived; the field typed last is the anchor.
  - OF9: Edit times: bloom first (green), pours, Total last; every mark shows its split.
  - OF10: Timer bar: proportional timeline strip + one line with at most three parts.
  - OF11: Timer vibration and sound work with system touch sounds off; sound muted in silent/vibrate mode.
  - OF12: Not in F1: per-kg on tiles/stats, splits on the detail, remembered clicks per coffee, louder alarm,
    custom click steps.
  - OF13: Backup location: Google Drive option (one file) or a folder with an automatic "Coffee Diary" folder;
    no Drive API, no sign-in, no internet permission.

### Owner feedback round 4 (R4) — Waters
- Owner request 2026-12-02: a "Waters" section like brew methods/grinders with the brand and the water's values
  (dry residue at 180 °C, minerals), read from the label with OCR; the water is chosen in every brew like the
  grinder and shows in the diary, the share card and the stats filters. Details filled in by the architect are
  **pending owner verification**. Details: [specs/r4-waters.md](specs/r4-waters.md) §0, §9; ADR-0039.
  - WA1: Settings → Equipment → Waters, after Grinders: user order, archive, delete only when unused.
  - WA2: A water = name, brand (optional), type Bottled · Tap · Filtered · Recipe, values, notes. No photo kept.
  - WA3: Values in mg/L (TDS = dry residue at 180 °C, calcium, magnesium, bicarbonate, sodium, potassium,
    chloride, sulfate, nitrate) and pH; all optional, up to 2 decimals.
  - WA4: TDS, calcium, magnesium, bicarbonate and pH always shown; "Other minerals" collapsed (opens when set).
  - WA5: Hardness (mg/L CaCO₃ and French degrees °f) and alkalinity (mg/L CaCO₃) computed, never stored.
  - WA6: "Read the label": up to 3 sides, a review with one chip per value; nothing saved before Save; "< 0,1"
    fills 0.1. Name and brand are typed.
  - WA7: Labels in IT, EN, DE, FR, ES, PT; formulas with or without charges; decimal comma; mg/l, mg/L, ppm.
  - WA8: Brew form "Brew water" picker after the method's values, shown when the user has a water; create on the
    spot; not part of recipes.
  - WA9: A new brew starts with the water of the most recent brew if still active.
  - WA10: Brew detail row (tap = edit the water); the diary row ends with the water name.
  - WA11: Share card water line (name · TDS · hardness) with a "Water" switch, on by default.
  - WA12: Stats filters: "Brew water" after Method (all waters, user order); bags bought ignore it.
  - WA13: Brews CSV gains a "Brew water" column; backups carry the waters.
  - WA14: ~~No built-in waters~~ — superseded in R5 by owner decision: 12 preset waters (WP4–WP10, ADR-0040).
  - WA15: Not in R4: water on recipes, average score by water, water photo, target advice, reading name/brand.

### Owner feedback round 5 (R5) — Water conductivity, preset waters, coffee judgement
- Owner request 2026-12-02 after testing rc.8 (table of 12 Italian bottled waters with conductivity, a TDS
  meter estimate and a verdict). This reverses R4 WA14 ("no built-in waters"). Details filled in by the architect
  are **pending owner verification**. Details: [specs/r5-water-presets.md](specs/r5-water-presets.md) §0, §9;
  ADR-0040.
  - WP1: Conductivity (µS/cm, as printed, usually at 20 °C), optional, full width after pH in the water form.
  - WP2: TDS meter estimate = conductivity × 0.5 (pen meters' usual factor), shown in the form, never stored.
  - WP3: Conductivity is read from labels (IT, EN, DE, FR, ES, PT); the temperature after the name is skipped.
  - WP4–WP10 are **superseded in R8** (SY1–SY2, ADR-0043): the app ships no preset waters; the same 12 waters
    are the first online dataset.
  - WP4–WP6: 12 preset bottled waters for everyone (Levissima, Panna, Fiuggi, Pura di Roccia, San Bernardo,
    Sant'Anna, Lauretana, Rocchetta, San Benedetto, Consilia, Boario, Fonte Essenziale), compiled into the app,
    editable, archivable, deletable; stable ids so backups never duplicate them; name only, no brand.
  - WP7–WP8: Seeded once (new install, or the update from rc.8), skipping a water with the same name; never
    re-added after a delete; placed after the user's own waters in the table order.
  - WP9: Label values change with each analysis: a preset's form and the "?" say to check the bottle.
  - WP10: Restoring an rc.8 backup adds no presets (merge keeps the device's).
  - WP11–WP12: "For coffee" judgement, computed, never stored: Excellent · Good · Light · Only for blending ·
    Not recommended (IT Ottima · Buona · Leggera · Solo nei mix · No), or Not enough data. Hardness, alkalinity
    and TDS each get a level from ranges built around the SCA water standard; the water gets the worst; at least
    two of the three are needed. Reproduces the owner's table.
  - WP13: Shown in the water form (with a "?" sheet: levels, ranges, why, sources), as a chip in the waters list,
    and under each water in the brew form's picker.
  - WP14: Not in R5: verdict on the share card/brew detail/stats, per-method verdicts, 20/25 °C conversion.

### Owner feedback round 6 (R6) — Icon-only Save and add, first tap ends editing
- Owner request 2026-12-02 after testing rc.9.
  - OB1: Every Save button shows only a floppy-disk icon and every add button only "+" (Add coffee, Add bag,
    Add water, Add grinder, Add method, Add recipe, Add value, New brew, Add pour, the scan's Add bag), with the
    full localized name as tooltip and screen-reader label. Other buttons keep their text.
  - OB2: In add/edit forms, while typing in a field, the first tap outside it only ends the editing (the
    keyboard closes); the tapped field, picker, chip or switch does not act until the next tap. This reverses
    round 5's "one tap acts on the next field". Exceptions acting on the first tap (and ending the editing):
    Save, every brew timer bar button, Back. Scrolling still scrolls.

### Owner feedback round 8 (R8) — Online sync of datasets, no preset data
- Owner decisions 2026-12-02. Details filled in by the architect are **pending owner verification**. Details:
  [specs/r8-online-sync.md](specs/r8-online-sync.md) §0, §10; ADR-0043.
  - SY1–SY2: The app ships clean: built-ins are only the catalog fundamentals (origins, processes, roast levels,
    varieties, SCA flavours) and the brew methods. No preset waters; the update removes the untouched, unused
    ones and keeps edited or used ones as the user's.
  - SY3–SY4: "Sync online" (icon in the app bar) in Waters, Grinders, Methods and Recipes, and each catalog list.
    One generic engine; datasets are JSON files.
  - SY5–SY6: Sources in Settings › Online sources: name + https address; add, edit, turn off, remove. Default
    "Coffee Diary" = this repository's `data/` folder on GitHub. Manifest + dataset files with stable ids.
  - SY7–SY8: Sync never overwrites: a record you edited or used becomes yours and is not updated again;
    records you deleted are not added again (the list of them is in backups).
  - SY9–SY10: Removed at the source = kept and marked; a new record whose name you already have is skipped.
  - SY11: A small tag on every non-built-in record in pickers and lists: the source name or "Yours"
    (IT "Personale").
  - SY12: Manual only, with progress, Cancel and a result summary; offline it says so and changes nothing.
  - SY13: First dataset: the 12 waters; CI validates every data file.
  - SY14: Not in R8: roasters, translated labels for synced values, background sync, uploading to a source.

### Owner feedback round 15 (R15) — Share a coffee to import it, QR card, generated label
- Owner request 2026-12-04: sharing a stock card also lets others import that coffee; a custom QR to scan or print
  does the same; coffees without a photo get a generated label whose colour the user can pick. Details filled in by
  the architect are **pending owner validation**. Details: [specs/r15-coffee-qr-import.md](specs/r15-coffee-qr-import.md)
  §0; ADR-0050, ADR-0051, ADR-0052.
  - IM1–IM3: An https link on speed224.dev with the coffee in the part after `#` (never sent to a server). Android
    App Links open the app's Import preview; without the app (and on iPhone for now) a web page shows the coffee
    with links to Google Play and GitHub.
  - IM2: The link carries name, roaster, origin, region, farm, altitude, process, roast, varieties, flavour notes
    and the label colour if chosen; never bags, prices, ratings, brews, notes or the photo.
  - IM4–IM7: Read-only preview, one `+` tap imports; an existing coffee with the same name and roaster is pointed
    out ("Open yours"); unknown list values are added as your own; broken or newer links say so.
  - IM8–IM12: QR card from the coffee menu and the coffee share preview: logo in the centre, high error
    correction, light/dark, a 5 × 5 cm print-ready PNG; long coffees leave out details in a fixed order to fit.
  - IM13: The coffee share card's Share adds the link as text (switch "Import link", on by default).
  - IM14–IM16: Generated label for coffees without a photo, everywhere a photo shows; 8 colours or Automatic,
    chosen in the coffee form; the share card's "Photo" switch becomes "Image".
  - IM17–IM18: Static web page with no external requests; privacy policy explains the links.
  - IM20: Not in R15: in-app QR scanning, pasting a link, links for recipes or waters, iPhone universal links.

### Owner feedback round 16 (R16) — Restore from Google Drive
- Owner request 2026-12-04 after a reinstall overwrote his Drive backup with a near-empty phone (binding decisions in
  [OWNER_DECISIONS.md](OWNER_DECISIONS.md)). Items marked **CD** are coordinator decisions, **pending owner
  validation**. Details: [specs/r16-drive-restore.md](specs/r16-drive-restore.md) §0; ADR-0053. No new
  dependency, no schema or export change.
  - DR1–DR2: Connecting Google Drive when a backup is already there never writes first: a sheet shows its date,
    size and counts and offers "Restore this backup" (recommended, the usual preview with Merge / Replace all and
    Undo), "Replace it with this phone's data" (confirm) or Cancel. **CD:** Cancel, Back or closing the app leaves
    Drive connected with the automatic backup paused; picking Cloud backup again shows the sheet again.
  - DR3: Before Replace overwrites the Drive backup, one copy "coffee-diary-backup (previous).zip" is saved in the
    same folder, no expiry; the next replace overwrites it. **CD:** the copy is made first, then older copies go.
  - DR4–DR5 **(CD):** "Resume automatic backup" and "Back up now" while paused on Drive also save that copy first;
    "Back up now" while paused ends the pause.
  - DR6 **(CD):** Restoring from the Drive backup (sheet or list) ends the pause; Undo of that restore pauses it
    again. Any other import keeps it paused.
  - DR7–DR8: "Restore from Google Drive" next to "Import a backup" lists the latest backup, the versions Drive
    keeps (about 30 days) and the "(previous)" copy, newest first, with date and size; any of them opens the
    usual preview. **CD:** an older version Drive will only give out pinned is pinned for the download and
    unpinned afterwards.
  - DR9 **(CD):** The automatic backup never overwrites a Drive backup file it did not write itself; it pauses
    instead.
  - DR10: The empty Diary shows a discreet "Already have a backup? Restore it" link to Backup & export. **CD:** it
    hides as soon as any coffee, bag, brew, grinder, water or recipe exists.
  - DR11: iPhone and phones without Play services: no Drive sheet or list; the link leads to "Import a backup".
  - DR12: Generated label fix: the mark's cup, handle and saucer are tinted as one shape.
  - DR13 **(CD):** "Restore from Google Drive" shows whenever Drive is available, also before connecting; tapping
    it connects first.
  - Safety (review, 2026-12-04): Android's own device backup no longer brings back where the automatic backup
    goes, so a phone restored that way asks again (and Drive shows the sheet) instead of overwriting the backup.
  - Offline: only the Drive actions need internet; offline they say "No internet connection" and change nothing.

### Feature round R19 — Brew tools (planned)
- Owner round 2026-12-05 after a scan of similar apps; mockups approved ("ok a tutto"; binding decisions in
  [OWNER_DECISIONS.md](OWNER_DECISIONS.md)). Items marked **CD** are coordinator decisions, **pending owner
  validation**. Details: [specs/r19-brew-tools.md](specs/r19-brew-tools.md) §0 (BT1–BT40); ADR-0056, ADR-0057,
  ADR-0058. Database and export v21. No new dependency.
  - BT1–BT6 **Brew again**: a ↻ icon in the brew detail top bar and "Brew again" / "Rifai questa estrazione" in
    the brew menu open a new brew with everything copied except rating, notes, time and TDS (CD). A finished bag
    is replaced by the newest bag of the same coffee (CD: newest by roast date; none left → the old bag stays,
    with its warning).
  - BT7–BT10 **TDS and extraction yield**: optional "TDS" (%) at the end of the form (R25); extraction yield = TDS ×
    Coffee in cup ÷ dose, "ideal 18–22 %", in the form, the detail tiles and the Diary row ("EY 20,2 %"). CD:
    0.01–30 %, not a recipe value, CSV columns, no colour for out-of-range values.
  - BT11–BT13 **Compare two brews**: "Compare with…" in the brew menu; side by side, differing rows tinted brown.
  - BT14–BT19 **Voice coach** for guided recipes: speaker toggle in the guided screen's top bar (also a Settings
    switch, CD); the phone's offline voice in the app language; no offline voice → a message with the way to
    install one (CD: the switch stays off). BT15 (read 3 s before each step) superseded by R23 (rc.32, owner option
    B, ADR-0062, `docs/specs/r23-voice-waits.md`): at a pour's end the voice says the wait ("Aspetta 30 secondi"),
    counts "3, 2, 1" before the next step and says the step at its start; the last wait is "Aspetta la fine della
    percolazione".
  - BT20–BT27 **Maintenance reminders** (Settings › Equipment, CD): items every N days or every N kg ground on a
    grinder (grams from the brews' dose with that grinder), "Done today" with Undo, a notification when due (CD:
    at 09:00 local, once per cycle; tap opens the list).
  - BT28–BT30 **"Your year" / "Il tuo anno"** card in Stats: the current year in December, past years always;
    shared as an image. CD: content (brews, kg, coffees, countries, top method and coffee, best rated, average,
    busiest month, month strip, spend and cost per cup when prices exist), Stats filters do not apply.
  - BT31–BT33 **Grinder burrs**: type chips Conical / Flat / Blade and burr size from a list (38–98 mm) or typed.
  - BT34–BT38 **Favourite coffee** (a coffee, never a bag): star in the coffee detail top bar (brown), star next to
    the name in Stock and in the brew form's bag rows, "Favourites" filter in Stock and Stats, favourites first in
    the bag picker.
  - BT39 **Grind hints**: under "Grind setting", chips with the settings used before with this coffee and grinder,
    each with its average score, best first (CD: at most 4); a tap fills the setting.
  - BT40 **Pour timeline** in the guided screen: done steps green, current lighter, a "now" line, target grams above
    each pour.
  - Not in R19 (owner): freezer pause of the roast age ("non ancora"), dial-in assistant ("voglio pensarci meglio"),
    Bluetooth scale, AI over the journal, trophies/streaks, shared recipes or accounts.

### Feature round R22 — Suggestions (dial-in assistant)
- Owner round 2026-12-19 (mockups approved: page C, a small lightbulb in the app bar, quick taste "Com'era?").
  Details: [specs/r22-suggestions.md](specs/r22-suggestions.md) (DI1–DI28); ADR-0061. Database and export v23. No new
  dependency. A lightbulb in the brew and coffee detail app bars opens **Suggestions** for one coffee (or blend) on one
  method: one change for the next brew (grind, ratio, temperature, steep time, pours, pouring or keep) in words first
  and dial values second, with the reason, a confidence chip, a small chart of recent brew times with the target band
  and the trial list; "Rifai così" starts Brew again with the change applied. Same offline rules for every method and
  grinder; methods have a style (flow-through / immersion; none = no suggestions). The cup is read from the quick taste
  "Com'era?" (Sour / Bitter / Weak / Flat / Good, stored on the brew and exported), else from the rating; without a
  taste only the brew time guides it, one grinder step at a time. A good cup is never changed; no note blames the
  beans. Espresso and cold brew are out of scope.

### Feature round R24 — Ready-made grinders
- Owner decisions 2026-12-25; details: [specs/r24-ready-grinders.md](specs/r24-ready-grinders.md) (GR1–GR7); ADR-0063.
  Database and export v24. "Sync online" in Grinders brings nine hand grinders with click range, burr type and size.
  Users see and type clicks only; microns stay internal and are never shown or asked.
  - Suggestions on a ready-made grinder move as many clicks as it takes to taste a difference (CD: about 45 µm, so 6
    clicks on a J-Ultra, 1 on a C5 Pro). Other grinders keep the R22 rule.
  - CD: where the maker's or a guide's dial notation is documented, the clicks also show the reading on the dial,
    "30 scatti (0.6.0)": J-Ultra, K-Ultra, C5 ESP Pro. Not in the CSV.
  - A grinder whose higher numbers are finer has a switch in its form (off by default); suggestions then move the
    dial value the other way.

### Feature round R25 — Keyboard and TDS
- Owner decisions 2026-12-31 (`OWNER_DECISIONS.md`, "Forms and keyboard" and "TDS at the end of the form"). Save and
  "Close keyboard" sit above the open keyboard in every form; the ✓ key closes it on number and time fields; the TDS
  opens from "Add TDS" after the notes. No data change.

## Out of scope (for now)
- Accounts, multi-user, server sync of the user's data (R8 only downloads public reference datasets). Imperial
  units.
