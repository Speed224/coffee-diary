# Owner design decisions — always apply

Short, binding list of UI/UX choices the owner already made. **Every agent reads this before any UI task and
checks the result against it.** A newer line wins over an older one. Details live in DESIGN.md / PRODUCT.md;
this file is the checklist. When the owner decides something new, add a line here in the same change.

## Buttons and actions
- **Save** is a floppy-disk icon (`saveIcon`), no text; **add** is `+` (`addIcon`), no text. Name in tooltip +
  semantics (R6). Every other button keeps its text (Fill, Continue, Merge, Clear filters, ...) (R6).
- The brew detail's **Rate** FAB is icon-only: the star (`rateIcon`), "Rate" in tooltip + semantics (R7, replaces
  "Rate keeps its label").
- **A screen whose bottom area would hold only Save has no bar**: Save is a floating button placed by handedness,
  like the other FABs (R7, replaces the R4 "framed save bar" for the single-Save case). A bar is used only when it
  holds several actions (e.g. the brew timer). Kit: `FormPage` / `IconFab.save`; never per screen.
- The label review's single **Fill / Continue** (coffee and water) floats too, as a labelled extended FAB at the
  handedness position, no bar (R7). Kit: `FloatingActionScaffold` + `LabelFab`.
- FABs are icon-only (R3). Stock's camera and + are buttons in its bottom search row, never stacked (R21,
  replaces the R3/R5 stacked column).
- Primary actions follow handedness: left, centre-left, centre-right, right (R5). No per-screen branches.
- Inline secondary buttons (Clear times, Read the label, Show all, Open map, the privacy website link) follow handedness too: at the hand side's
  edge, the centred modes keep their side (R7). Kit: `HandedAlign`.
- The bottom navigation follows handedness too: right reverses the order, the centred modes pack it in the middle
  (R5). Switching tabs shows, hides and moves the FABs with no animation.
- A rated brew edits its rating from an edit icon at the end of the "Rating" header, not a FAB (R4).
- Pencil = edit, star = rate (the first rating only): "Edit rating" is a pencil everywhere, menus included
  (coordinator, R8 consistency).
- Filter / sort controls are small icon-only buttons in the app bar, top right, on every screen (Stock, Stats,
  origins map): never floating at the bottom, where they covered content and other buttons. The filter button is
  grey with no filter and coloured with a count when filters are on. Nothing takes a full-width row just for filters
  (R4; owner, 2026-12-10: "teniamola sopra per evitare sovrapposizioni noiose").
- Icons: filter = `tune` (sliders), sort = `swap_vert` (up/down arrows), so the two side by side never look alike
  (owner picked from the mockup, 2026-12-10).
- Filter colours are neutral/primary, never reddish (R3).
- Archive icons mean only Archive: export is `upload_file`, import `file_open` (coordinator, R8 consistency).
- One name and one icon for the same action: the import flow is "Import a backup" / "Importa un backup" everywhere
  (coordinator, R8 consistency).
- "Keep it but hide it from pickers" is always called Archive / Unarchive, with the archive icons: grinders, waters,
  brew methods (built-in ones too) (coordinator, R8 consistency).
- Long-pressing the app icon offers "Nuova estrazione" / "New brew" (Android shortcut, iOS quick action); it opens
  the brew form on cold and warm start, never a second one on top (R9, ADR-0045).

## Add button placement (R21, 2026-12-10)
- The + (and every floating primary action, forms' Save included) sits at one height on every page: just above
  the navigation bar's height, at the hand side. Pages without a navigation bar keep it at that same height, not at
  the screen bottom. Owner: "il fatto che tra pagina è su altezze diverse" → picked mockup A.
- Stock: one bottom row with the search field (shorter), the camera as a separate small button ("deve essere un
  tasto non annegato nella ricerca") and the +, in that order towards the hand side; mirrored for the left hand.
  Nothing stacked above the +. While typing a search the camera and + hide and the field takes the whole row. In the
  centred handedness modes Stock's + sits at the side's edge (the search field would be too narrow otherwise)
  (coordinator decisions, to validate on the device). Spec: `docs/specs/r21-fab-height-map-zoom.md`.
- Origins map: + / − at the hand side's edge, never centred (centre modes use their side); zoom out down to the whole
  world with a small margin (R21).

## Menus, sheets, messages
- Record menus (3-dot and long-press) are the same menu, rounded, open above the FABs and close on tab switch (R2, R3).
- Bottom sheets and bottom content keep a safe margin above the system inset on rounded screens (R3).
- Touch targets keep a safe margin from the left and right screen edges too (`Spacing.edgeSafe`, 24 dp): buttons, links
  and their labels get cut on curved displays. Handedness alignment stays, but never flush to the edge. Owner,
  2026-12-04: "Ricordati che sui telefoni con schermo curvo nell'angolo vengono tagliate". Kit: `HandedActionArea`,
  `HandedFabLocation`; never per screen.
- Snackbars dismiss themselves (R2).
- Multi-choice sheets apply on dismiss (tap outside, swipe, Back); no Done button (F1).
- Filter and choice sheets have no OK/Done: changes apply live and the sheet closes on dismiss; "Clear filters"
  stays, at the hand side (`HandedAlign`) (coordinator, R8 consistency).
- Explanations go behind a small "?" that opens a sheet (R5).
- The "?" sits at the end of the text it explains (same row), never at the hand side (coordinator, R8 consistency).
- List screens with a judged/explained concept offer the same "?" in the app bar, right after Sync: Waters opens
  how waters are judged (ranges, levels, sources); each water keeps its own "?" (R9).
- Long explanations too: one short line stays visible (when useful) plus the "?" that opens the full text in a sheet
  (R7: preset water, taste details, label review, automatic backup). Warnings about data loss (import merge /
  replace) stay fully visible. Kit: `HelpHint` / `HelpButton`.

## Forms and keyboard
- While the soft keyboard is open, the first tap outside the field only ends editing; Save, the timer buttons and
  Back act at once (R6).
- Android Back closes the keyboard first (R2).
- While the keyboard is open, a row above it holds **Save** and a "Close keyboard" button beside it, in every form:
  one tap saves (R25, 2026-12-31, replaces "Save is hidden while the keyboard is open", R2). Owner: "mi rimane lì e
  devo cliccare fuori e poi salvare" → picked mockup A over a ✓ key alone and over closing by itself after a pause.
  While the brew timer runs its bar keeps the timer controls. The keyboard's own key on number and time fields is ✓
  and closes it; only between two fields side by side (Dose → Grammi acqua) it moves to the next one
  (not Price → Price per kg: one computes the other).
- Search fields that can create say "Search or add"; search is accent- and case-insensitive (R7).
- Every search field sits at the bottom, in the thumb zone (R7): the choice sheets' last row, Stock's search above
  the navigation, in one row with the camera and + (R21); while typing it rides on the keyboard. Kit: `SearchField` /
  `BottomSearchBar`.
- Missing inputs are explained inline (e.g. "Enter the weight to calculate it") (R3).

## Lists, stats, map
- Lists build lazily; navigation must stay fast (R4 perf). Page transitions are short (280/220 ms) (R4).
- Sort and filter choices are remembered and exported as settings (R3, R4).
- Period filters everywhere: 1d, 3d, 7d, 1m, 3m, 6m, 9m, 12m, All (R4).
- Map: borders on every country, any country tappable, green ramp, collapses while the list scrolls and grows on
  touch keeping zoom (R3, R4).
- Stats has a "Costo per tazza" / "Cost per cup" card: average cost of a brew (dose × price per kg ÷ 1000), the
  total for the coffee brewed, "N estrazioni senza prezzo"; all filters apply. The brew detail shows "Costo".
  Prices stay plain numbers, no currency symbol (R9).

## Notifications
- Rating reminder delay is chosen freely from 1 to 60 minutes (R8); the master switch is the only "off".

## Visual style
- "Carta" style: C1 colours + C3 pill shapes (2026-11-29). Light/dark/system themes.
- Show the owner visual options as rendered mockups, not descriptions.
- Share card appears whole after a loader, no text shift; theme toggle at the bottom (R3).
- Share card PNG has a transparent background, minimal margin (R7): the card fills the image, nothing painted
  behind it.

## Data
- Method icons: a library icon (30, coffee-themed) or a single emoji typed or pasted with the system keyboard; the
  icon sheet has no OK, a tap on an icon picks it and closes. Built-in methods can change theirs too (R11,
  ADR-0048).
- Everything persisted is exported/imported; device-local backup config is the only exception.
- Metric units only. All UI text localized (EN default, IT).
- The bloom is "Blooming" in EN and IT everywhere, the owner's own word (DESIGN, R8); never "Pre-infusione".
- Italian UI is fully Italian: drawdown = Percolazione ("Percolazione 0:20", CSV "Percolazione (s)"), the Italian specialty-coffee word, not the literal "Discesa" (R9); Blooming stays.
- Water names: the grams field is "Grammi acqua" / "Water grams" (form, detail, method fields), the water picked
  is "Acqua" / "Water" (form picker, detail, stats filter, share toggle); CSV "Acqua (g)" next to "Acqua". Grams
  always say grammi / (g), so no screen has two different "Acqua" (R9).
- The yield is "Caffè in tazza" / "Coffee in cup" (g) and every built-in method has it, optional, filled after the
  brew (R10, ADR-0047; CSV "Caffè in tazza (g)"). Nothing ever treats a cup below the water as an error: the detail
  shows "Trattenuta dal caffè: 35 g (2,1 g/g)", the form estimates an empty cup as a hint ("≈ 224 g"), never a
  value (R10).
- Grams per pour (and of the bloom water) are the water of that pour, entered after the brew in the pours list
  (brew form, edit times); recipes plan them (bloom + ordered pours, `+` to add, drag to reorder) and pre-fill a
  brew by order. All grams present + water empty → water = sum; otherwise only the hint "Pours add up to 240 g",
  never a silent overwrite (R10, ADR-0047).
- Export headers (CSV) use the same words as the UI labels, units in brackets apart (coordinator, R8 consistency).
- Alphabetical lists sort ignoring accents and case ("Etiópia" next to "Etiopia") (R7).
- Reset local data lives on the Backup & export page: offer a backup first, then a confirm with a checkbox;
  backups are never touched and the automatic backup is paused until resumed (R7, ADR-0041); only the confirmed
  Resume lifts the pause, never an import (coordinator, 2026-12-03).
- A coffee records its altitude as metres, one value or a range, also read from the label; feet are converted (R7,
  ADR-0042).

## Brew timer (R8, 2026-12-03)
- Timer buttons are icon-only with tooltips. The big button always shows the next action.
- Methods with bloom start with a green flower ("Start timer"); others with play.
- Bloom sequence: flower (start, bloom pour) → crossed drop (end pour) → crossed flower (end bloom) → drop (start
  pour) → crossed drop (end pour) → … Pause is two vertical bars, Resume is play; Save after pause.
- Starting the next pour (or pausing) closes a still-open pour or bloom automatically at that instant.
- Reset timer (confirm) and Undo last tap are both available. Reset is offered while paused; a small Start pour
  skips ahead and auto-closes (an open bloom or pour after the bloom; not the bloom water) (2026-12-02).
- Pours are start–end intervals; pour durations, gaps, bloom, drawdown and total are derived.
- Methods without pours: play → pause → Save.

## Guided recipes (R12, 2026-12-03)
- A recipe can be **guided** ("Ricetta guidata" switch): its steps have planned times and grams; off = the grams-only
  pour plan, unchanged (ADR-0049, spec r12).
- Steps: Blooming, Pour, fixed actions with icon + EN/IT label (Swirl, Stir, Press, Flip, Steep, Drawdown ends /
  Ruota, Mescola, Premi, Capovolgi, Lascia in infusione, Fine percolazione) and a free-text Note (not translated).
  Editor rows `icon · time or window · label · grams`, sorted by time, `+` to add, floating floppy Save.
- Reorder (R13, "permetti l'ordinamento dei passi"; coordinator decision, to validate with the owner): guided
  steps have the same drag handle + Move up / Move down as the grams-only plan. A move goes between **time slots**:
  start times keep their sorted positions, each step takes the start of the slot it lands in and keeps its own
  length; grams and text follow. A resulting rule break shows in the row errors and blocks Save (no silent fix).
- Guided brew screen (R13, owner: "in mezzo il passo attuale, sopra più piccolo il passo passato, sotto sempre più
  piccolo il passo futuro"): the current step is the big card in the middle; above it, smaller and faded, the last
  step done; below it the next steps, smaller. The wait ("Attendi fino a 1:15") sits in the card it precedes.
  Kit: `GuideStepCard` with `GuideLevel` (no per-level copies).
- R14 (owner: "lascia il timer in alto e mostra più schede di passaggi già fatti e da fare, va bene la dimensione
  ridotta come ora"): the big timer and the timeline strip stay fixed at the top (never centred, never moving); the
  space between them and the controls shows **more** cards: several steps already done above the current one and
  several to do below it, in the current reduced sizes, filling the available height. The current card and the
  controls never jump.
- No scale: the guide says "Pour 105 g" / "Versa 105 g" and a live estimate "≈ 37 g poured", linear over the pour
  window; the running planned total ("total ≈ 82 / 250 g") is a small secondary line.
- Times are recorded from the plan, no taps; pours get their planned grams; it saves like any brew (Coffee in cup
  after).
- Running guided brew: icon-only big Pause, Next step (skip icon), Undo, by handedness. Next step = the next planned
  step happens now and the rest shifts; Pause holds the plan (paused time not counted).
- Cues a few seconds before each step and at its start, with the timer vibration/sound settings; screen stays awake.
- The app ships no recipes: three classic guided recipes come from Sync online (generic names, no person or brand).

## Online sync (R8, 2026-12-03)
- The app ships clean: only fundamentals are built in (flavours, roast levels, countries, varieties, processes,
  brew methods). Everything else comes from "Sync online" (waters, grinders, catalog values, methods and recipes,
  future datasets as data). Roasters are not synced.
- Sources are configurable; the default is this repository's `data/` folder.
- A record you EDIT is yours forever. A record you only USE stays the source's until sync would change it: then it
  is frozen and becomes yours, so history never changes. Untouched, unused records get updates. Records you delete
  are never re-added.
- Every record shows a small source tag (source name or "Yours", IT "Personale") when you select it — always, in
  pickers and lists, in the StatusChip style.
- "Sync online" is a small icon-only app-bar button with a tooltip in each section; manual only. Nothing syncs on
  its own and the app works fully without it.

## Import and QR (R15, 2026-12-04)
- A coffee is shared as an https link `speed224.dev/coffee-diary/c/#…`; its details sit after `#`, so no server
  receives or stores them. With the app installed (Android) the link opens "Import coffee"; otherwise a web page
  shows the coffee and links to the app. iPhone: the web page until we have an Apple account (ADR-0050).
  Owner (2026-12-04): "ok proviamo così, ma bypassa un po' l'offline first" — accepted as a trial. Generating,
  sharing and importing must keep working with no internet; the site is only the fallback for people without the
  app. Possible later: an in-app "Scan QR" that never touches the site.
- Only the coffee "scheda" travels (name, roaster, origin, region, farm, altitude, process, roast, varieties,
  flavours, the chosen label colour); never bags, prices, ratings, brews, notes or the photo.
- Import is one tap: read-only preview, floating `+` at the hand side; colour and everything else are edited later in
  the coffee form ("il colore lo scegli in un secondo momento"). Coordinator decisions (to validate): `+` icon,
  "You already have it · Open yours" still allows a copy, unknown values become your own list values.
- The coffee share card's Share also sends the link as text ("Import link" switch, on by default).
- QR card: a separate card from the coffee menu ("QR code") and from the coffee share preview; app logo in the
  centre, high error correction, Carta light/dark; saved as a square 5 × 5 cm label (1181 px, 600 dpi). No name or
  roaster under the QR (open option, off).
- Every coffee without a photo shows a generated label (name, roaster, origin on a coloured card) wherever a photo
  would be: detail, Stock thumbnail, share card, import preview. Drawn on the fly, never stored.
- Label colour: 8 Carta swatches or Automatic, picked in the coffee form ("Colore etichetta"); readable text on every
  swatch (ADR-0052).
- QR card, dark mode (2026-12-04): "la modalità notte del QR crea un bordo lasciando gli angoli dell'immagine
  bianchi… Per la preview arrotonda esattamente come la card". The preview frame (outline, shadow, background)
  follows the card's rounded shape exactly, so nothing shows outside its corners, also in the shared image.
- QR logo (2026-12-04): "se invece facessi la zona bianca con la forma della tazza?" (instead of the rounded
  square, which he did not like square); then "ricalca meglio la forma di tazza così è tanto arrotondata". The paper
  area around the logo follows the cup's shape closely: an even band (1.0 module, "dai più margine") around the mark's outline
  with mitered corners, not a bubble. A thin line in the ribbon's red (0.25 module) runs along the band's outer
  edge ("se puoi fai una prova per dargli un bordo rosso esterno al margine" → "si con il rosso").

## Restore from Google Drive (R16, 2026-12-04)
- Origin: the owner reinstalled the app, reconnected Drive and the first automatic backup overwrote his Drive
  backup with the near-empty phone; he recovered it by hand from Drive's version history.
- Connecting Drive when a backup is already there never writes first: the app shows what that backup holds
  (date, coffees, bags, brews) and offers "Restore this backup" (recommended; opens the usual import preview with
  Merge / Replace all and Undo), "Replace it with this phone's data" (confirm) or Cancel. Until a choice is made
  the automatic backup leaves the Drive file alone.
- "Restore from Google Drive" sits next to "Import a backup" in Settings → Restore when the backup is on Drive, and
  lists the backup's versions Drive keeps (about 30 days), newest first, with date and size (owner: "Sì, mostra le
  versioni").
- Before "Replace it with this phone's data" overwrites a Drive backup, the app saves one copy
  "coffee-diary-backup (previous).zip" in the same folder, with no expiry; the next replace overwrites that copy
  (owner: "Sì, una copia").
- The empty Home (first launch or reinstall) shows a discreet "Already have a backup? Restore it" link to Backup &
  export; it disappears as soon as anything is added (owner: "Sì").
- Everything here needs internet only because Drive does; offline the existing "No internet connection" message
  shows and the rest of the app is unchanged. The backup format does not change.
- The same guard applies to a device folder: picking a folder that already holds a backup this location did not
  write never overwrites it first; the app shows what it holds and offers Restore / Replace / Cancel, as for Drive.
  Automatic and "Back up now" runs on the folder already chosen keep overwriting as today (owner, after the
  emulator test showed the overwrite: "Va bene se è per il locale come dici aggiungilo", 2026-12-04).
- Generated label (R15 fix): the app mark's cup, handle and saucer are tinted as one shape, so the handle ring no
  longer shows through a translucent cup (owner report 2026-12-04).

## Remove grams from a bag (R17, 2026-12-04)
- Owner: "devo poter scaricare la quantità di un sacchetto senza fare un caffè". "Remove grams" / "Togli grammi"
  is in the bag's menu, next to Archive (coffee detail; in Stock through the coffee's menu, which picks the bag when
  there are several). You enter the grams (e.g. 18 g) and an optional reason ("Regalato, rovesciato…"). It leaves a
  row in the bag's history (bag screen, "Storico", together with its brews), it can be undone (SnackBar Undo, or
  Delete on the history row), and it is in the export. No "set remaining" correction, no swipe action (owner).
  Coordinator decisions (to validate): more than what is left is allowed with a warning, as for brews; removals
  never count in Stats; the sheet's "Togli" button sits at the hand side (spec r17, ADR-0054).

## Bag picker rows and opened date (R18, 2026-12-05)
- Origin: "Quando selezioni un caffè un nome lungo manda a capo e rende difficile trovare le informazioni." The brew
  form's bag picker (choice sheet rows **and** the closed field) shows each bag as the approved row "B", the same
  widget in both places (spec r18).
- Line 1: the coffee name on one line; it scrolls sideways only when it does not fit ("titolo che scorre solo quando
  serve"). In the sheet only the selected row scrolls, the others end with "…"; the closed field scrolls. With the
  system's "remove animations" on nothing moves (ellipsis).
- Line 2: chips, only for values that exist, each type always the same colour, from the app palette (about generic
  colours: "i colori non c'entrano molto con l'app"): roaster brown, grams left green (low stock: same green plus a
  small warning icon), roast date "tost. 12 nov" brand red tint, opened "aperto 28 nov" outlined neutral. No
  label-colour dot: "il pallino con il colore non lo voglio".
- Line 3: free notes, only when present: the bag's notes, " - ", the coffee's notes (one alone if the other is
  missing); not flavour notes. "Sempre su una riga sempre a scorrimento se troppo lunga."
- New optional bag field "Data di apertura". Empty = the day of the bag's first brew; neither = no opened date. The
  bag form shows "Primo caffè: 28 nov 2026" in the empty field plus a helper line. The coffee detail and Stock show
  "aperto da N giorni" (ADR-0055).
  Coordinator decisions (to validate): marquee waits 2 s then loops at a slow pace; search also matches the notes;
  the warning icon also shows for finished/overdrawn bags; "aperto da N giorni" only on active bags with coffee
  left; removing grams does not open a bag.
  Coordinator note (2026-12-05, after the emulator): the marquee has no blank loop gap. It goes back and forth: rests
  2 s at the start, scrolls until the end of the text meets the edge, rests 1.5 s, scrolls back, repeats. A soft
  16 dp fade shows only on the side where text is hidden. Chip icons sit 4 dp from their text.
- Low-stock chip on the owner's phone (rc.23): "il simbolo quasi collide con il bordo e c'è tanto spazio tra i grammi
  e il simbolo. Prova a togliere lo spazio e capire come non farlo collidere." The warning icon keeps the same
  inner margin from the chip border as the text on the other side, and sits close to the grams.

## Feature round after the competitor scan (R19, 2026-12-05)
Owner reviewed features seen in similar Play Store apps. Mockups first, then development.
- Approved ("ok"): 1. brew again (start a new brew from a past one); 2. coffee TDS with computed extraction yield;
  3. compare two brews side by side, differences highlighted; 4. voice coach that reads guided-recipe steps aloud
  (on-device text-to-speech, offline); 5. maintenance reminders (grinder cleaning, descaling); 6. year-in-review
  share card.
- Also approved: grinders get a selectable burr type and burr size: "aggiungi il tipo di macine e la grandezza
  selezionabile nei macinini".
- Not yet: bag in the freezer pauses the roast age ("non ancora").
- Grind suggestion / dial-in assistant: decided in R22, see "Suggestions" below (was "voglio pensarci meglio").
- Not now: Bluetooth scale ("voglio costruirla io prima"). AI over the journal: "interessante ma va pensata bene
  perché c'è un tema di dati. Non ora".
- No: trophies, streaks and similar gamification; online features (shared recipes, accounts).
- Also approved: mark a COFFEE (not a bag) as favourite: "vorrei anche poter segnare un caffè come preferito non un
  lotto di caffè".
- Mockups (R19, 2026-12-05) approved as shown: "ok a tutto". This includes the coordinator choices: brew again as a
  ↻ icon in the brew detail top bar plus "Rifai questa estrazione" / "Confronta con…" in the menus, copying
  everything except rating, notes and time (finished bag → newest bag of the same coffee); TDS next to "Caffè in
  tazza" (moved in R25), extraction yield computed (TDS × beverage ÷ dose) with "ideale 18–22 %", also in detail tiles and the
  Diary row; compare screen with differing rows tinted brown; voice coach speaker toggle in the guided screen top
  bar, step read 3 s before it starts, system TTS offline; maintenance items every N days or every N kg ground on a
  grinder, "Fatto oggi", notification when due; "Il tuo anno" card in Stats from December (past years always),
  shared as an image; grinder burr type chips (Coniche / Piatte / A lame) and burr diameter from a list (38–98 mm)
  or typed; favourite star in the coffee detail top bar, "Preferiti" filter in Stock and Stats, star next to the
  name, favourites first in the brew coffee picker. Star colour brown (secondary), not amber (amber = attention).
- Extra ideas approved with "ok a tutto": A) under "Grado di macinatura", chips with the last settings used with this
  coffee and grinder, each with its rating, best first, tap to fill; B) guided screen pour timeline bar under the
  timer (done steps green, current lighter, a "now" line in espresso ink, target grams above each pour).

## Blends and the live ratio (R20, 2026-12-08)
- Origin: "quando scegli il brew devi avere la possibilità di fare blend di caffè in caso qualcuno voglia usarne
  diversi. inoltre se cambio l'acqua e i grammi voglio vedere il ratio subito non togliere la tastiera e scorrere
  sotto." Mockups `Blend e rapporto` (4 artboards); owner picked "Per il rapporto A, per il blend A ma con la barra
  sopra che mostra le percentuali ad occhio e scritte da qualche parte le % calcolate".
- Ratio (option A): Dose and the ratio's other field (Grammi acqua, or Caffè in tazza where the method's ratio is
  on the beverage) sit side by side on one row, and the ratio "Rapporto 1:15,0" sits right under them as a tinted
  pill, live while typing, visible with the keyboard open. The ratio line at the bottom of the fields goes away.
- Blend (option A): a brew can use several coffees (bags). Each bag row in the brew form has its own "Grammi"
  field; with two or more, Dose becomes their sum (read-only, "Dose · somma"). Above the rows: a split bar (one
  segment per coffee, sized by grams) and a legend with each coffee's computed percentage ("Etiopia 67 %"). Add with
  "Aggiungi un caffè al blend". Each bag's stock drops by its own grams.
  Coordinator decisions (to validate): one coffee looks exactly as today (one Caffè field, Dose typed); the bar and
  legend show only with two or more; segment colours are a fixed app-palette sequence (not label colours); the
  detail, Diary, compare, share card, CSV and export list every coffee with its grams; stats and cost per cup
  count each coffee's share; "brew again" copies the blend.
- Two kinds of blend, both wanted: "posso fare un blend dei miei caffè oppure creare un tipo di caffè di una
  torrefazione che è un blend alla base". The second is a COFFEE made of several origins (roaster blend).
- Roaster blend (mockup "Miscela A · origini con %", owner: "Va bene la A ma puoi capire da solo se è mono origine
  o miscela, se i caffè aggiunti sono > 1 è per forza una miscela"): no Monorigine/Miscela switch; one origin =
  single origin, two or more = blend, derived. Each origin row: species, country, region, variety, process,
  altitude and an optional percentage; same split bar + legend as brew blends.
- Species (new): "le miscele possono essere arabica o robusta al momento questa info non c'è". Every origin has a
  species, Arabica or Robusta; the coffee shows the computed mix ("Arabica 70 % · Robusta 30 %").
  Species apply to every coffee (a single origin has one). Owner: "aggiungi anche quelle due specie se esistono":
  built-in species are Arabica, Robusta, Liberica, Excelsa (Excelsa is botanically a Liberica variety, but sold and
  labelled as its own species). Coordinator decision (to validate): percentages optional (missing = equal shares
  on the map and stats).

## Bag remaining grams show decimals (2026-12-09)
- Bug report: after "Remove grams" a bag showed "0 g" but stayed "In esaurimento" and was not auto-archived (the
  display rounded 0.4 g down to 0). Owner: "voglio vedere il .0 che rimane, e archiviarlo solo se è 0 giusto".
- Remaining grams are shown with their decimal everywhere a bag's left grams appear ("0,4 di 250 g rimasti";
  whole numbers stay without ",0"). A bag is finished, auto-archived (or the archive question asked) only when
  the remaining grams are exactly 0 at one-decimal precision (float leftovers such as 0.00000001 count as 0).

## Suggestions — dial-in assistant (R22, 2026-12-19)
- Origin: the owner asked for a filter suggestion algorithm built on what coffee experts and studies say about
  grind, time and taste. First prototype was tuned to his own brews; owner: "mi sembra troppo tarato sui miei
  bisogni. Voglio qualcosa di più generale" → the rules are the same for every user, method (percolation and
  immersion), grinder and roast; per-method and per-grinder numbers are data, never code branches.
- No note that blames the bean ("La nota del legnoso non la voglio"): the assistant never says a flavour comes
  from old or badly stored coffee.
- One change at a time: the page proposes ONE thing for the next brew (grind, ratio, temperature, steep time,
  pours or pouring), with why and how sure it is.
- Words first, numbers second (owner: "non capisco i magic number"): "Macina un po' più fine · 2 scatti più fine
  sul Comandante", the dial values ("da 26 a 24") only as a small secondary line.
- Where: a "Suggestions" page per coffee and method (mockup C, owner: "una scheda ci può stare"), opened from a
  lightbulb icon in the app bar ("metti un pulsante suggerimenti in alto"), same size as the other app-bar icons
  ("il pulsante è troppo grosso e toglie spazio"). On the brew detail the lightbulb takes the place of the
  "Brew again" icon, which stays in the ⋮ menu ("metti quello del repeat ... nelle impostazioni"). Rejected: a
  suggestion card in the brew detail (A), a pre-filled grind field in the brew form (B).
- Quick taste "Com'era?" (owner: "il suggerimento rapido mi piace"): when the brew has no rating, one tap on the
  strongest sensation — Sour / Bitter / Weak / Flat / Good (IT Aspra, Amara, Vuota, Piatta, Buona) — each with a
  one-line plain explanation; it is saved with the brew (so exported) and the suggestion appears at once.
- Coordinator decisions (to validate on the device; spec r22 §11): method families "A caduta" / "Infusione"
  (EN Flow-through / Immersion), chosen in the method form for custom methods; built-ins V60, Chemex, Hoop,
  AeroPress, French press have one, espresso/moka/siphon/cold brew none; a cup read as Good is never changed; the
  quick taste wins over the rating; a grinder is read as lower number = finer unless its reversed dial switch is on (R24); "Com'era?" opens by itself once
  per visit when the latest brew has no rating.

## Voice coach — spoken waits (rc.32, 2026-12-20)
- Testers reported: in guided recipes with voice, the coach says to pour but never says how long to wait.
- Owner picked option B from three scripts (A: "Versa 105 grammi, poi aspetta 25 secondi"; B; C: "Prossima
  versata tra 10 secondi"): when a pour ends the voice says the wait ("Aspetta 30 secondi"), and before the next
  step it counts down "3, 2, 1" and then says the step ("Versa 105 grammi"). The last wait is "aspetta la fine
  della percolazione". Same voice switch as today; no new setting.
- Coordinator decisions (to validate on the device; spec r23 §8): no wait or countdown for gaps under 6 s; the
  step is said at its start, after "Uno" (no longer 3 s early); waits from 1 minute are rounded to 5 s; no
  countdown before "Fine percolazione"; steps without an end (Ruota, Mescola, Lascia in infusione) say the wait
  right after the instruction; on Android the voice keeps counting with the screen off or another app in front.

## Ready-made grinders (R24, 2026-12-25)
- Ready-made grinders in "Sync online": "ok".
- Microns: "non so bene per i micron l'utente normale non credo sappia i micron"; "se li vuoi usare tu i micron, ma
  non tutti li conoscno specialmente se inseriscono loro il macinino, io mi baserei sugli scatti" → microns are
  internal only: never shown, never asked. Users see and type clicks.
- Dial notation: "potrebbe essere utile, ma non so testarlo vedi tu" → coordinator decision: shown after the clicks,
  "30 scatti (0.6.0)", only for ready-made grinders with a documented notation; plain clicks elsewhere.
- Coordinator decisions (to validate on the device; spec r24 §8): a suggestion moves the clicks nearest to 45 µm (6 on
  a J-Ultra, 3 on a C5 ESP Pro, 1 on a C5 Pro); editing a ready-made grinder keeps this data unless the click step
  changes or the click range is removed.
- Reversed dial: in R24 (spec r24 §9). "ok per le ghiere al contrario", confirmed after learning that the AeroPress
  grinder is not one ("No, aggiungila lo stesso"). A switch on the grinder, "Numero più alto = più fine", off by
  default; no ready-made grinder sets it. CD: it sits in the form's Clicks section, after the step.

## TDS at the end of the form (R25, 2026-12-31)
- Owner: "il TDS è un parametro davvero di nicchia, non ha senso che stia lì in mezzo alla zona caffè" → picked mockup
  A: a small "Aggiungi TDS" button after Note, the last thing in the brew form, opens the field; a brew that already
  has a TDS shows the field open. No setting, detail and Diary unchanged.

## Recovery screen (2026-12-31)
- When the diary does not open, everything is in view (first mockup, variant A), not behind "Altre opzioni".
- Owner: "e se non ha nulla da ripristinare o non funziona come esce da questo loop?" → "Ricomincia da zero" opens an
  empty diary without a backup; current data is set aside, never deleted, and found in Backup ed esportazione.
- Owner approved the second mockup ("Sì, falla così"): a cancelled or failed restore changes nothing; when a new diary
  cannot be created either, the page says so and why (ADR-0064).

## Tests
- Tests grow with features but each must check real behaviour, and the suite must stay fast; slow tests are fixed
  or removed.
