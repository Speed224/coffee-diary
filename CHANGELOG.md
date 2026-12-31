# Changelog

All notable changes to this project are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [Unreleased]

## [1.0.0-rc.35] - 2026-12-31

### Added
- If the diary does not open, a page explains it and offers to try again, save a copy of the data, restore a backup or start from scratch. Your data is set aside, never deleted: you find it in Backup & export.
  After a restore or a fresh start from that page the automatic backup is paused, so your last good backup is kept. "Reset local data" also deletes the diary set aside.

### Fixed
- If an update of the app's database is interrupted (app closed, phone off, storage full), the next launch starts it again instead of failing every time.
- When a page cannot read its data, it says so instead of staying blank (Stock, details and forms).
- Android: choosing a cloud folder that is slow to list no longer risks overwriting a backup already in it.
- Android: if the new backup file is missing, the old backup stays as it was.

### Changed
- Libraries updated, with SQLite 3.55.0.

## [1.0.0-rc.34] - 2026-12-31

### Changed
- In every form, Save stays above the open keyboard: one tap saves. A button beside it only closes the keyboard.
- The key of the number keyboard now closes it. Between two fields side by side, such as Dose and Water grams, it still moves to the next one.
- TDS is no longer in the middle of the brew form: "Add TDS" at the end opens the field.

## [1.0.0-rc.33] - 2026-12-25

### Added
- Nine ready-made hand grinders in "Sync online" (1Zpresso, AeroPress, KINGrinder, Millab, Timemore), with click range, burr type and burr size.
- On some ready-made grinders the dial number is shown with the clicks, for example "30 clicks (0.6.0)".
- A switch on the grinder form marks grinders where a higher number is finer. It is off by default.

### Changed
- Suggestions on a ready-made grinder propose a number of clicks that suits that grinder, so the change is big enough to taste.
- Database v23→v24 and export v24 (older backups still import).

## [1.0.0-rc.32] - 2026-12-20

### Fixed
- Guided recipes: the voice coach now says how long to wait after each pour, so you know when the next pour comes.
- At the end of a guided recipe the voice says to wait for the drawdown to finish.

### Changed
- Before each step the voice counts "3, 2, 1" and then says the step, instead of saying it three seconds early.

## [1.0.0-rc.31] - 2026-12-20

### Added
- Suggestions: a lightbulb on the brew and coffee screens opens a Suggestions page with the next grind change, based on your past brews. It proposes one change at a time and explains it in words first.
- "How was it?" quick taste: after a brew, tell how it tasted in one tap. It is saved with the brew and included in the export.
- The method form has two families, Flow-through and Immersion, so suggestions know how each method behaves.

### Changed
- "Brew again" moved to the ⋮ menu on the brew detail.
- Database v22→v23 and export v23 (older backups still import).

## [1.0.0-rc.30] - 2026-12-10

### Changed
- The add (+) button sits at the same height on every screen, including the Save button of forms and the pages opened from Settings.
- On Stock, the search, the camera button and the + share one bottom row.
- On the origins map the zoom buttons sit at the side of your hand, and you can zoom out to see the whole world.

## [1.0.0-rc.29] - 2026-12-10

### Changed
- The filter button sits in the top bar on every screen. On Stats and the origins map it no longer floats at the bottom over the content.
- The filter icon is now sliders and the sort icon is up and down arrows, so the two no longer look alike.

## [1.0.0-rc.28] - 2026-12-10

### Fixed
- Sheets that slide up from the bottom (Stock filters, sorting, removing grams, the bag picker) open above the camera and add buttons, the Stock search bar and the bottom navigation, so their buttons such as "Clear filters" are no longer covered.

## [1.0.0-rc.27] - 2026-12-09

### Changed
- A bag's remaining grams show their decimal (for example "0,4 su 250 g rimasti") everywhere.

### Fixed
- A bag with a few tenths of a gram left no longer shows "0 g" while still listed as running out. It is finished and archived only when it reaches exactly 0.

## [1.0.0-rc.26] - 2026-12-08

### Added
- Live ratio: Dose and the water (or the coffee in the cup, for methods that use it) sit side by side, and the ratio shows right under them. It updates while you type, even with the keyboard open.
- Brew blends: a brew can use up to 5 bags, each with its own grams. Dose becomes the sum, and a bar shows each coffee's share in percent.
- Each bag's stock goes down by the grams taken from it in a blend.
- Stats and cost per cup count each coffee's share of a blend.
- Roaster blends: a coffee can have several origins, each with an optional percentage, shown as a bar and a legend.
- Coffee species per origin: Arabica, Robusta, Liberica or Excelsa, with the species mix shown on the coffee. Species are also read from labels.

### Changed
- Database v21→v22 and export v22 (older backups still import). Brews keep their list of bags and grams, and coffee origins are stored one by one.
- CSV export has a coffeeGrams column with the grams of every coffee in a brew, and a species column.

### Fixed
- Saving a coffee with an empty second origin no longer fails.

## [1.0.0-rc.25] - 2026-12-05

### Added
- Brew again: "Rifai questa estrazione" starts a new brew with the values of a past one. Rating, notes and time are not copied.
- TDS and extraction yield: enter the TDS of a brew to see its extraction yield.
- Compare two brews side by side, with the differences highlighted.
- Voice coach: reads the steps of guided recipes aloud, using only voices installed on the phone (offline).
- Maintenance reminders for grinder cleaning, descaling and similar tasks, every N days or every N kg ground, with a progress bar and a 09:00 notification when due.
- "Your year" card in Stats with your brews, coffees and spend, shared as an image.
- Grinders have a burr type (conical, flat or blade) and a burr size.
- Favourite coffee: mark a coffee with a star and filter Stock and Stats by favourites.
- Grind setting hints: chips under "Grado di macinatura" show the settings you used with this coffee and grinder, best rated first.
- The guided brew screen shows a pour timeline under the timer, with done, current and upcoming pours.

### Changed
- Database v20→v21 and export v21 (older backups still import).

### Fixed
- The low-stock warning chip fix from 1.0.0-rc.24 ships to Play with this release.

## [1.0.0-rc.24] - 2026-12-05

### Fixed
- The low-stock warning chip keeps its icon inside the label: even space from the border on both sides, and a small gap before the grams.
- Compact chips grow with large system text, so their text no longer spills over the chip border.

## [1.0.0-rc.23] - 2026-12-05

### Added
- Bag rows in the brew form show the coffee name on one line. A name that is too long slides sideways; in the list only the selected row slides.
- Bag rows show chips for roaster, grams left, roast date and opened date, when each is known.
- Bag rows show the bag's notes and the coffee's notes on one line. Long notes slide back and forth, with a soft fade at the edges.
- Bags have an optional "Date opened". When it is empty, the day of the first brew counts.
- Stock shows "opened N days ago" on active bags with grams left.

### Changed
- Database v20 and export v20: bags keep an optional opened date. Backups from v19 still import.
- The low-stock warning chip is tighter, with a small warning icon. Finished and overdrawn bags show it too.
- The stock math test runs in the Europe/Rome time zone in CI.

## [1.0.0-rc.22] - 2026-12-04

### Fixed
- The label colour dot in the coffee form stays inside its field and no longer spills over the border. This applies to every picker field with an icon.

## [1.0.0-rc.21] - 2026-12-04

### Added
- Remove grams from a bag, from the bag's menu or the coffee's menu (asking which bag if there are several). Add an optional reason, such as gave away or spilled. Undo is in the SnackBar. A bag that empties is archived, and Undo restores it.
- The bag screen has a History section with brews and removals, newest first. A removal can be deleted, with Undo.

### Changed
- Database v19 and export v19: backups keep removed grams. Older backups still import. Removed grams do not count in Stats.

## [1.0.0-rc.20] - 2026-12-04

### Added
- Choosing a backup folder that already holds a backup asks first: Restore (recommended), Replace with this phone's data, or Cancel. Nothing is overwritten until you choose.

### Changed
- Buttons, action bars and floating buttons keep a margin from the screen sides, so curved-screen phones no longer cut them. Sheet texts line up with the buttons.

### Fixed
- Undoing a restore from "Undo the last import" now keeps the backup on hold, so the next automatic backup cannot overwrite it. This applies to Google Drive too.
- Backup folder detection asks first when the app cannot read the found file's details.

## [1.0.0-rc.19] - 2026-12-04

### Added
- Restore from Google Drive: "Restore from Google Drive" next to "Import a backup" lists the versions Drive keeps, newest first, with date and size, and a "(previous)" copy of the backup before a replace.
- Connecting Drive when a backup is already there asks first: Restore (recommended), Replace with this phone's data, or Cancel.
- Empty Home shows "Already have a backup? Restore it".

### Changed
- The QR card's logo area follows the cup's shape, with a red outline.
- The QR preview frame follows the card's rounded corners.

### Fixed
- Reconnecting Drive after a reinstall no longer overwrites your Drive backup.
- The generated label's handle no longer shows through the cup.
- Empty lists scroll at large text instead of overflowing.
- A stalled Drive download reports an error instead of hanging.
- "Back up now" no longer claims success while the backup is held.

## [1.0.0-rc.18] - 2026-12-04

### Added
- Share a coffee so others can import it: the coffee share card now includes an import link.
- A QR card of the coffee, with the app logo in the centre, in light or dark, saved as a 5×5 cm print label. The phone's own camera can scan it.
- Opening the link with Coffee Diary installed (Android) shows "Import coffee", one tap to add the coffee. Without the app, a web page on speed224.dev shows the coffee.
- Coffees without a photo show a generated label, in one of 8 colours or Automatic. Choose the colour in the coffee form.
- The coffee details travel after the "#" of the link and never reach a server.

### Changed
- The share card's "Photo" switch is now "Image".
- Database v18 and export v18 (label colour).

## [1.0.0-rc.17] - 2026-12-04

### Changed
- The guided brew screen keeps the timer and timeline at the top. It lists every step already done above the current step and every step to come below it, as many as fit, in the compact size.
- The current step card is more compact and never moves.
- "+0:12 over the plan" now shows inside the current step card.

### Fixed
- A recipe with two identical steps at the same time no longer breaks the guided screen.
- The current step no longer grows or overflows at the end of the plan, in Italian or with large text.

## [1.0.0-rc.16] - 2026-12-03

### Added
- Guided recipes: reorder steps by drag or with Move up and down. A step takes the time of the slot it lands in and keeps its length; Blooming stays at 0:00.

### Changed
- The guided brew screen shows the current step big in the middle, the last step done smaller above and the next steps smaller and smaller below. How many steps show depends on the screen height.

### Fixed
- A step after an action inside a pour no longer shows a wait that does not exist.

## [1.0.0-rc.15] - 2026-12-03

### Added
- Guided recipes: a "Guided" switch in the recipe form plans each step's time and grams. The brew timer then shows "Pour 105 g" with an estimate of the water poured so far, records the times for you and gives a cue before each step.
- Guided brews have Next step, Pause and Undo; the rest of the plan moves with them.
- Recipe steps: blooming and pours, fixed actions with icons (swirl, stir, press, flip, steep, drawdown ends) and free-text notes of up to 80 characters.
- Guided recipes are marked with a "Guided" chip.
- Three guided recipes in the sync dataset: V60 "Classic, 2 pours", V60 "4:6" and Chemex "Classic, 3 pours".

### Changed
- A recipe's pour plan is one step list: database v17 and export v17. Existing grams-only plans convert automatically.

## [1.0.0-rc.14] - 2026-12-03

### Added
- Brew methods can use any of 30 library icons or a single emoji, chosen from a sheet in the method form (ADR-0048).

### Changed
- Time fields open the number keyboard and add the colons as you type ("316" = 3:16); "." and "," also work as separators.

### Fixed
- Editing a saved timed brew no longer turns the form blank when the keyboard opens (the compact timer bar filled the screen).

## [1.0.0-rc.13] - 2026-12-03

### Added
- Grams of water per pour: entered after the brew in the pours list and on Edit times, with the blooming water too; the brew detail shows them next to each pour (ADR-0047).
- Recipes plan their pours in grams (blooming water plus each pour, drag to reorder, planned total); picking a recipe pre-fills the brew's pour grams.
- Total water is filled from the pours when it is empty, and a hint shows when the pours add up to something else; a typed value is never overwritten.
- The brew detail shows the water retained by the grounds ("Retained by the grounds: 35 g (2.1 g per g)"); an empty "Coffee in cup" shows an estimate from your own brews (or 2 g per g of coffee).
- Database schema v16.

### Changed
- "Yield" is now "Coffee in cup" / "Caffè in tazza" and is available on every brew method.
- Reset timer also brings the pours' grams back to the recipe plan.

## [1.0.0-rc.12] - 2026-12-03

### Added
- Stats: a "Cost per cup" card with the average cost of a brew (dose × price per kg), the total for the coffee brewed and how many brews have no price; every filter applies. The brew detail shows its cost too.
- Long-press the app icon for a "New brew" shortcut (Android) or quick action (iOS) that opens the brew form.
- Label reading recognises the coffees, roasters and waters you already have despite OCR misreadings (0/O, 1/l, "rn" for "m", spaced-out letters); ordinary words are not taken for short names.
- Reading a water label in a new water offers "Update this water" when it is one you already have: its form opens with the values read, keeping what you had typed.

### Changed
- Italian UI: drawdown is now "Percolazione" everywhere (brew detail, edit times, CSV).
- Water labels: the grams field is "Water grams" / "Grammi acqua" and the water picked is "Water" / "Acqua" (brew form, brew detail, CSV, Stats and map filter).
- Waters: a "?" next to Sync explains how waters are judged; it stays inside each water too.
- Stats: the Spending card now lists the bags bought; the brewed coffee moved to "Cost per cup".

## [1.0.0-rc.11] - 2026-12-03

### Added
- Online sync: a "Sync online" button in Waters, Grinders, Methods, Recipes and catalog values. Sources are configurable in Settings (default: this repository's data folder), and every record shows its source. Records you edit stay yours, records you only used are frozen when the source would change them, and records you delete are never re-added.
- New brew timer: icon-only buttons, pours recorded as start–end intervals, pause and resume, undo last tap, reset while paused, and a small "start pour" button that closes the open bloom or pour automatically. Pour durations, gaps, blooming and drawdown are derived.
- Reset local data, with a backup offered first and a confirmation. Automatic backup stays paused afterwards until you resume it.
- Coffee altitude as a single value or a range in metres, also read from bag labels.
- Accent- and case-insensitive search and sorting, and "Search or add" where you can create a new item.
- Notifications: the reminder delay can be any minute from 1 to 60.

### Changed
- The app ships without preset waters: they come from sync, and untouched, unused presets are removed.
- Forms use a floating Save button instead of a bottom bar.
- Label review "Fill" is a floating button.
- The Rate button is a star.
- Every search is at the bottom of its screen.
- Long explanations are behind a "?" button.
- Secondary buttons sit on the side of the hand you set.
- Filter sheets have no OK button.
- Archive wording for methods is clearer.
- Pencil means edit, star means rate.
- The share card PNG has a transparent background.
- Release notes link straight to the phone APK.
- English says "Blooming".
- Database schema v15.

### Fixed
- The origins map was a grey box on some screen sizes.
- Tapping the current option no longer leaves a single-choice sheet open.
- Sync errors now show a message.
- The test suite runs faster.

## [1.0.0-rc.10] - 2026-12-03

### Changed
- Save buttons show a floppy-disk icon and add buttons a "+"; their names appear on long press and for screen readers.
- In forms, with the keyboard open, the first tap outside a field only ends editing; Save, the brew timer buttons and Back still act on the first tap.

### Fixed
- A slider no longer moves on the tap that only ends editing.

## [1.0.0-rc.9] - 2026-12-03

### Added
- 12 preset Italian bottled waters, ready to pick and editable.
- Water conductivity (µS/cm), also read from labels, with an estimated TDS-meter reading.
- A coffee suitability verdict for every water (Excellent, Good, Light, Only for blending, Not recommended), computed from hardness, alkalinity and TDS. Tap the "?" to see the ranges and the sources (SCA water standard, Hendon et al. 2014, "Water for Coffee" 2015, Navarini & Rivetti 2010).
- A Notifications section in Settings with a master switch.
- Database schema v11 (ADR-0040).

### Changed
- Button placement has four positions (Left, Center-left, Center-right, Right). The old Center becomes Center-left.
- Merging a backup reconciles untouched preset waters, and the import sheet recommends Replace on a new phone.
- The Stats water filter appears only once a brew has a water.

### Fixed
- In forms, closing a picker no longer reopens the keyboard, so one tap acts on the next field.
- Water labels printed with "º" are read correctly.

## [1.0.0-rc.8] - 2026-12-03

### Added
- Waters: a new Settings section, like grinders, to record brand, type, TDS at 180 °C, calcium, magnesium, bicarbonate, pH and other minerals. Hardness (°f) and alkalinity are calculated for you.
- Read a bottle label with the camera to fill in a water.
- Pick the water in every brew. It shows in the brew, the diary, the share card and the Stats filters.
- Bags inside a coffee can be sorted by roast date, purchase date, grams left or price per kg. The choice is remembered and included in exports.
- Stats periods: 1 day, 3 days, 7 days, 1 month, 3 months, 6 months, 9 months, 12 months and All, with day, week or month bars.
- Database schema v10 (ADR-0039) for waters.

### Changed
- Page transitions are faster.
- The filter button is small and floats over the list: grey when no filter is on, coloured with a count when filters are active.
- The origins map has a margin above it. It shrinks while you scroll the list and grows back when you touch it, keeping your zoom and selection.
- The Save bar has a border that separates it from the page.
- The rating edit button is an icon next to the "Rating" heading.

### Fixed
- Slowdown and scroll lag introduced in rc.7 are fixed. Lists no longer rebuild every row on each navigation.

## [1.0.0-rc.7] - 2026-12-03

### Added
- Map: every country has a border, and tapping any country shows its brews (or "no brews").
- Map: neutral Filters button.
- Stats now uses the map's filters (period, method, roaster, process), replacing the period bar.
- Stock can be sorted by name, roaster, purchase date, roast date or grams left, ascending or descending.
- Stock advanced filters: status, origin, roaster, process, roast level and low stock.
- Stock sort and filters are remembered and included in exports with your settings.
- Settings: reorder brew methods and grinders by dragging or with Move up / Move down.

### Changed
- Buttons at the bottom respect rounded screens with a safe margin.
- Floating buttons show only an icon.
- With centre handedness, the "+" and camera buttons sit on one row.
- Long-press and 3-dot menus open above the buttons and close when you switch tabs.
- Clearer message when deleting a coffee that is used in brews.
- Price per kg shows the hint "Enter the weight to calculate it" until a weight is entered.
- Share card: the theme switch moved to the bottom.
- Share card appears as soon as the photo has loaded.
- Brew timer: the main button turns green while the next mark ends the bloom.
- Rating: taste details are always visible, with a hint.
- Settings and exports include the brew method and grinder order (database v9).

### Fixed
- Extra blank band below the navigation bar is removed on every tab.

## [1.0.0-rc.6] - 2026-12-02

### Added
- Google Drive backup is now an explicit entry in Settings, with its own status row.
- Edit and share a coffee or bag straight from list rows and from long-press menus.
- New share card: rounded, with a bigger photo, icon buttons and a "Save to Gallery" action.
- Add bag recognizes coffees you already have and prefills roast date, weight and price.
- Website link in About.

### Changed
- Popup menus are rounded.
- Save is hidden while you type, so the keyboard has room.
- Navigation buttons are centred when handedness is set to centre.
- Tabs switch without the button animation.
- Origins map reworked: framed, tappable on the first tap, tappable countries are coloured, larger, with filters.
- Stock shows at most five bags per coffee, oldest first.
- SnackBars dismiss automatically.
- Coffee detail opens faster.
- Release files have readable names (phone, old phone, emulator, Google Play).

### Fixed
- Share card no longer produces a blank or black image.
- The splash screen follows the app theme on Android 13 and later.

## [1.0.0-rc.5] - 2026-12-01

### Added
- Google Drive backup (F2) on Android: sign in with your Google account and the app keeps one backup file in a "Coffee Diary" folder in your Drive, updated after changes.
- Google Drive backup waits for internet and uploads when you are back online; the status turns red if no backup succeeded for more than 7 days.
- "Disconnect Google Drive" removes the app's access; the backup file stays in your Drive.
- The app only sees Drive files it created itself.

### Changed
- Android asks for internet access only for the optional Google Drive backup; the label reader's usage diagnostics stay blocked.
- Release notes start with a single "Download for your phone" link.

## [1.0.0-rc.4] - 2026-12-01

### Fixed
- Release signature check reads apksigner's output case-insensitively and prints it on failure (rc.3 was never published).

## [1.0.0-rc.3] - 2026-12-01

### Fixed
- Release signature check compares the distinct certificate digests printed by apksigner (rc.2 was never published: the check rejected a correctly signed APK).

## [1.0.0-rc.2] - 2026-12-01

### Fixed
- Release builds no longer depend on downloading SQLite during the build: it is compiled from a vendored source (rc.1 was never published because that download failed).

## [1.0.0-rc.1] - 2026-12-01

### Added
- Project documentation, architecture, conventions and roadmap.
- AI agent team definitions with per-agent memory.
- Flutter 3.50.1 app skeleton: Android minSdk 26, iOS 15, app id `io.github.speed224.coffeediary`, display name "Coffee Diary".
- Strict lint configuration for `flutter analyze`.
- GitHub Actions CI running format, analyze and test checks.
- Placeholder app screen with a smoke test.
- Bottom navigation with Diary, Stock and Settings screens, each with an empty state.
- "New brew" button placed on the left, centre or right according to your handedness.
- Settings screen: theme (light, dark, system), language (system, English, Italian), handedness, low-stock alert, rating reminder, and timer vibration, sound and keep-screen-on.
- Settings are saved on the device and applied immediately.
- "Carta" visual style: cherry-red primary actions, coffee-brown ink, plant-green accents and pill buttons.
- English and Italian translations, including system dialogs.
- Local SQLite database (drift) for offline data storage.
- CI now runs code generation before analyze and test.
- Stock tab lists your coffees with remaining grams per bag and low, finished or overdrawn badges.
- Stock search and an "In stock / All" filter.
- Add a coffee with roaster, name, origin, process, roast level, varieties, flavor notes, region, farm and notes, optionally with a first bag.
- Origin, process, roast level, variety and flavor are picked from localized lists (47 producing countries), with search; new values can be added on the spot.
- Coffee detail with bags, archived bags, archive and unarchive, edit, and delete (blocked when brews exist, so archive instead).
- Bag form with weight, roast and purchase date, price and low-stock threshold.
- "Auto-archive finished bags" setting; otherwise the app offers to archive a bag when it runs out.
- Forms validate every field and keep Save within thumb reach.
- Search in pickers sits at the bottom of the screen, within thumb reach.
- Settings › Equipment: 9 built-in brew methods (V60, Chemex, Espresso, AeroPress, French Press, Moka, Siphon, Hoop, Cold Brew), each with its own icon and fields.
- Brew methods can change icon, choose which fields are shown, take the ratio from water or yield, be hidden or shown, and be reset to defaults.
- Custom brew methods with your own name.
- Grinders: add, edit and archive; a grinder used by recipes cannot be deleted.
- Recipes per brew method: dose, water or yield, temperature, grinder, grind setting and notes; the fields follow the method.
- Settings › Coffee lists: rename or delete your own origins, processes, roast levels, varieties and flavor notes.
- Deleting a value used by coffees lets you pick a replacement or remove it from those coffees.
- Duplicate names are refused, including names matching built-in values in your language.
- Log a new brew from the Diary: choose method, bag and optional recipe, which fills in the values.
- The bag picker shows grams left after the brew and warns when a brew overdraws the bag.
- Big one-hand brew timer: Start, End bloom, Pour 1, 2…, Stop, with a smaller Stop beside it and Resume after Stop.
- Accidental double taps on the timer are ignored.
- The timer keeps running with the screen locked.
- Screen stays on while timing, with vibration and click sound, all controlled in Settings.
- Edit brew times afterwards or enter them manually, as m:ss or h:mm:ss (for example, cold brew).
- Diary groups brews by day and shows method, dose, ratio and time.
- Brew detail screen with edit (stored values are never dropped) and delete; deleting returns the grams to the bag.
- When a bag runs out, one message appears with an Undo action.
- Compact timer bar when the keyboard is open.
- Rate each brew from 1 to 10 with a one-hand bar: tap or slide, with light vibration.
- Optional taste details: aroma, acidity, body, sweetness and aftertaste.
- Flavor notes from the SCA coffee flavor wheel, grouped by category (111 notes), plus your own.
- Notes on each rating.
- Diary shows the score (for example 8/10), or a star to rate the brew.
- Brew detail shows the rating, with edit and remove.
- "How was the coffee?" reminder after the number of minutes set in Settings: a notification if the app is in the background, a message with a "Rate" button if it is open.
- Tapping the reminder notification opens the rating.
- Notification permission is requested after your first brew.
- Settings shows "Notifications are off" with a shortcut to fix it.
- Settings › Data › Backup & export: export everything as a ZIP you can re-import, or your brews as CSV for spreadsheets.
- Exports go through the share sheet or "Save to…".
- Restore from a backup with Merge (keeps your settings) or Replace (asks first).
- Restore shows a summary of what the file contains before anything changes.
- Undo right after an import, or later from the Data page (asks first, and the undo can itself be undone).
- Clear messages when a backup file is damaged, comes from a newer app version or is inconsistent.
- Automatic backup to a folder or file you choose (iCloud Drive, Google Drive and similar), saved 2 minutes after changes and when you leave the app.
- Automatic backup status is shown in Settings and turns red if the chosen location stops working.
- Take or choose a photo of a coffee bag, up to 3 sides per coffee.
- For a new coffee, the app reads the bag label on your phone, without internet, and proposes roaster, name, origin, process, roast, varieties and flavor notes as chips you accept or reject.
- Suggestions fill only empty fields, and nothing is saved until you tap Save.
- Camera button above "Add coffee" on the Stock tab, placed according to your handedness.
- Photo thumbnails on Stock cards and a photo on the coffee page, with a full-screen viewer and pinch zoom.
- Photos are stored without location or camera data.
- Photos are included in the ZIP backup and restored on import.
- If camera access is denied, a shortcut opens the settings to turn it on.
- New Stats tab with a period selector: last 12 weeks, last 12 months or all time.
- Stats summary: brews, coffee used, average score and cost (when your bags have prices).
- Consumption chart in grams or brews, with the value of each bar when tapped.
- Average score by coffee, method, origin or roaster, best rated first.
- Brew time by method, with the median and the middle half of your brews.
- Spending on coffee brewed and bags bought, in the period.
- Stats cards keep their data and scroll position while you switch period.
- Stats update live when you log, edit or delete brews, ratings or bags.
- Stats work fully offline, using only the data on your phone.
- Share card: a share icon on brew and coffee details opens a portrait image card in the Carta style, with photo, scores, origin, recipe, taste, flavor notes and the Coffee Diary mark.
- Share card preview with Light or Dark, and switches for the photo and the notes.
- Share card: "Share…" opens the system share sheet, "Save to…" opens the file picker; both create a 1080×1350 PNG.
- Long share cards shrink the text to fit, so nothing is cut off.
- Share cards are created on the fly and never stored; they work offline.
- Origins card on the Stats tab with the top 3 countries and an "Open map" action.
- Origins map, fully offline: countries are coloured on a green scale by the number of brews made with their coffees.
- Small countries with brews show a dot, so they can be seen and tapped.
- Origins map supports pinch and double-tap zoom.
- Tap a country on the map to see its coffees, and tap a coffee to open its detail.
- Origins map page lists countries by brews, your own origins (not on the map) and coffees with unknown origin.
- The Origins map uses the same period selector as Stats.
- Natural Earth map data is credited in the app's licenses.
- New app icon and splash screen.
- Settings → About shows the app version, the privacy policy and the open-source licenses.

- Everything else in the app still works fully offline.

### Changed
- The app runs in portrait orientation only.
- Release builds are signed with the release key and checked before they are published.
- App id is now `dev.speed224.coffeediary` (was `io.github.speed224.coffeediary`): a fresh install is needed; export your data first and import it after.
- iOS asks for photo-add permission with a clear explanation when you save a share card to Photos.
- Local database upgraded to version 6 with a tested migration; existing data is migrated automatically.
- Local database upgraded to version 7 with a faster index on brew dates; existing data is migrated automatically.
- The app grows by about 13 MB for the offline text recognizer.
- Local database upgraded to version 8 with grinder clicks and RPM; existing data is migrated automatically.

### Fixed
- Forms keep Save above the keyboard.
- The keyboard can be dismissed by tapping outside a field or by scrolling, in all forms.
- Section headers are aligned consistently across all screens.
- Bag dates before 2000 can be edited.
- Stats Consumption metric and Average group choices stay selected while you scroll and switch period.

### Owner feedback (F1)
- Bottom navigation follows your handedness, so Diary sits next to your thumb.
- Grinders can have an optional range of clicks (min and max) with a click step of 1, 0.5, 0.25 or 0.1.
- Grinders can have an optional RPM range for electric models.
- Brew and recipe forms show sliders with −/+ buttons for clicks and RPM when the grinder has a range; grind settings are stored with the brew.
- Grinders without a range keep the free-text grind setting.
- Origins are listed by world coffee production.
- Multi-choice sheets (varieties, flavor notes, rating flavors) apply your ticks when closed, with no Done button; tap outside to close.
- A bag can take either a price or a price per kg; the other is calculated.
- The edit-times page shows bloom first (tinted), the time split since the previous mark, and Total at the bottom.
- The brew screen shows a compact timeline strip instead of a long list of marks.
- Timer vibration and sound use the app's own sounds, so they work even with system touch sounds off.
- Timer sound follows the phone's silent mode.
- Backup location offers an explicit Google Drive option, or a folder where the app creates a "Coffee Diary" folder for you (no Google sign-in, no internet).
