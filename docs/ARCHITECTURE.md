# Architecture

Owner: **Arturo**. Decisions with trade-offs go to [adr/](adr/).

## Stack

| Concern | Choice | Notes |
|---|---|---|
| Framework | Flutter 3.50.1 (pinned in `pubspec.yaml`, CI uses the same) | ADR-0001 |
| Language | Dart, sound null safety | |
| Material widgets | `material_ui` | Material library decoupled from the framework since 3.50 |
| State management | Riverpod (no codegen) | Compile-safe DI + state, testable |
| Formatting dates/numbers | `intl` | Locale-aware, used by l10n |
| Navigation | go_router | Declarative, deep-link ready (notification → rating via `push`) |
| Persistence | drift + `drift_flutter` (SQLite) | ADR-0002, ADR-0007. Also stores settings (one storage, one export path) |
| l10n | `flutter_localizations` + `gen-l10n` (ARB) | EN template, IT |
| IDs | UUID v4 strings (`core/utils/ids.dart`, no package); built-in rows use `<kind>:<key>`; synced rows `<sourceId>:<target>:<recordId>` (`core/sync/sync_ids.dart`, ADR-0043); kept old preset waters keep `water:<key>` | Merge-safe import/export (ADR-0008); route-safe (no `/`) |
| App directories | `path_provider` (direct since M6; already pulled by `drift_flutter`, zero added code) | Temp dir (exports, backup build, `captures/` photo originals), app-support dir (import snapshot, `backup_state.json`) and documents dir (`photos/`). ADR-0019, ADR-0022 |
| ZIP and CSV | Own encoders on `dart:io` (raw zlib + CRC-32, RFC 4180 CSV) | No `archive`. ADR-0018 |
| Share / save / open / backup location | Own platform channel `coffee_diary/files` | No `share_plus`/`file_selector`. ADR-0019; backup location ADR-0036 (F1) |
| Share card | Widget captured with `RepaintBoundary.toImage` into a 1080 x 1350 PNG, shared or saved through `coffee_diary/files` | No `share_plus`, no image package. ADR-0030 |
| Timer vibration and sound | Own platform channel `coffee_diary/timer_cues` + two generated WAVs (`assets/sounds/`, `tool/sounds/make_timer_sounds.dart`) | Not the SDK `HapticFeedback`/`SystemSound.click` (muted by system touch settings). Android `VIBRATE` (normal permission). ADR-0034 |
| Photos | Own platform channel `coffee_diary/photos` — capture (camera intent / `UIImagePickerController`, system photo picker), upright + resize to 1600 px + strip metadata (JPEG q85) | No `image_picker`. ADR-0022 |
| OCR | Own platform channel `coffee_diary/ocr` — Android bundled ML Kit Latin (`com.google.mlkit:text-recognition`, Gradle, no Flutter plugin), iOS Vision | No `google_mlkit_text_recognition`. Android arm64 release APK +13.37 MB (22,087,235 → 35,457,199 B; M7 budget 14 MB). ML Kit telemetry blocked by network_security_config pins (ADR-0037); the datatransport scheduler and `ACCESS_NETWORK_STATE` stay (uploads fail the pin). ADR-0023 |
| Google Drive backup (Android, optional, online) | Own channel `coffee_diary/google_auth` (`play-services-auth` AuthorizationClient, `drive.file`) + Drive REST v3 on `dart:io` `HttpClient` | No `googleapis`/`http`/`google_sign_in`. Arm64 release +279,709 B (dex +78 KB; Dart +192 KB, mostly the dart:io HTTP client that was tree-shaken before). ADR-0037 |
| QR codes | `qr` ^4.0.1 (pure Dart encoder, level H) painted by our `QrCodeView` with the brand mark in the centre; dev-only `zxing2` decodes it back in a test | No `qr_flutter`. ADR-0051 |
| Coffee import links | `https://speed224.dev/coffee-diary/c/#1~…` (data in the fragment), own codec; Android App Links on the `coffee_diary/launch` channel via an exported alias of `LaunchTrampolineActivity`; Flutter deep linking off | No `app_links`. iOS universal links later. ADR-0050 |
| Online dataset sync (optional, manual) | `dart:io` `HttpClient` behind `HttpsFetcher` (`core/sync/https_fetcher.dart`), own JSON format (manifest + datasets), one generic engine | No `http` package. HTTPS enforced in Dart (Dart ignores the Network Security Config). iOS gains the Dart HTTP stack (~190 KB). ADR-0043 |
| Voice coach (text-to-speech) | Own platform channel `coffee_diary/speech` (`core/platform/speech.dart`: `Speech`, `ChannelSpeech`, `SpeechStatus`, `speechProvider`); Android `SpeechChannel.kt` (`TextToSpeech`, offline voices only, ducking focus) + manifest `<queries>` `TTS_SERVICE`; iOS `SpeechChannel.swift` (`AVSpeechSynthesizer`) | No `flutter_tts`. No permission. Arm64 release APK +292 B. ADR-0056 |

Rating and maintenance reminders: own local-notification channel `coffee_diary/reminders` (ADR-0017, no
`flutter_local_notifications`). Since R19 (ADR-0057) `ReminderScheduler.schedule` takes a `channelId`
(`ratingChannelId` = `rating_reminders`, default; `maintenanceChannelId` = `maintenance`); maintenance ids are
`maintenance:<itemId>` (`maintenanceNotificationPrefix`) and iOS shows them in the foreground too (rating ids stay
silent there). Native code carries only the id; one Dart dispatcher `notificationTapRoute(id)` (`app/routes.dart`)
maps `maintenance:` to the Maintenance list and anything else to the rating route.
Timer keep-awake uses our own small platform channel (`coffee_diary/screen`, ADR-0014, no `wakelock_plus`).
Home-screen "New brew" shortcut: static Android shortcut / iOS quick action, routed on our own
`coffee_diary/launch` channel; on Android through a no-UI `LaunchTrampolineActivity` so a running app keeps its
stack (ADR-0045, no `quick_actions`). Coffee links (R15, ADR-0050) use the same channel and trampoline (exported
alias `.CoffeeLinkActivity` with the `autoVerify` filter); the pending value is `{action, link}` and Dart pushes
`/coffees/import` (replacing an import already on top) so open forms survive. `flutter_deeplinking_enabled` is
false on `MainActivity`.
Timer vibration and sound: own channel `coffee_diary/timer_cues` + generated WAVs (ADR-0034); sound follows the
notification stream (muted in silent/vibrate mode), vibration uses alarm usage on Android (works with touch
feedback off).

## Source layout (feature-first)

```
lib/
  main.dart
  app/                  # App widget, router, theme wiring
  core/
    coffee_link/        # coffee_link.dart (+ its encode and decode parts): link format v1 codec, pure Dart (ADR-0050)
    data/               # local_reset.dart: LocalReset, deletes the local data, backup paused (ADR-0041);
                        # user_data.dart: hasUserDataProvider (any coffee/bag/brew/grinder/water/recipe; R16)
    db/                 # drift database, tables (tables/), migrations (app_database.steps.dart),
                        # built_ins.dart (built-in ids/timestamp), repository_exceptions.dart
    catalog/            # built-in + custom values: origin, process, roast level, variety, flavor (ADR-0008);
                        # catalog_label_index.dart (built-in labels in every locale → key; sync + import)
                        # country_flag.dart (emoji flag of a built-in origin, share card)
    stock/              # lots, remaining math, depletion check — shared by stock and brew (ADR-0009);
                        # label_color.dart (LabelColor, Automatic default) + coffee_label.dart (label data)
                        # (ADR-0052); lot_field.dart + lot_choice_row.dart = the brew form's bag picker
                        # (one row widget for sheet and field, R18); coffee_origins.dart (origin
                        # percents, shares, species mix; ADR-0060)
    equipment/          # brew fields, built-in methods, methods/grinders/waters/recipes repos, pickers,
                        # brew value fields, grind_scale.dart + grind_setting_fields.dart (ADR-0035);
                        # ordered items shared by grinders and waters (OrderedItem, OrderedRows,
                        # orderedSections, OrderedItemField); brew_style.dart (BrewStyle, R22, ADR-0061);
                        # water_params.dart (pure: limits, units, derived
                        # hardness/alkalinity/TDS-meter estimate) + water_values.dart (column mapping) (ADR-0039);
                        # water_judgement.dart (pure: coffee judgement) (ADR-0040);
                        # grinder_burrs.dart (BurrType, burrSizesMm, checkGrinderBurrs; ADR-0058)
                        # — shared by equipment and brew (ADR-0011)
    brew/               # brews repository, timing rules, brew labels — shared by brew, rating,
                        # stats, export, share (ADR-0013); R19: extraction.dart (checkTds, extractionYield),
                        # brew_defaults.dart brewAgainStart, grind_hints.dart, guide_text.dart
                        # (guideStepInstruction: now card and voice), guide_speech.dart (guideCues, guideSpeechAt;
                        # R23, ADR-0062);
                        # R20: blend.dart (checkBlend, blendPercents, blendByCoffee; ADR-0059);
                        # R22 (ADR-0061), pure engine: dial_in.dart (suggestNext: the rules in order, one
                        # function each), dial_in_reading.dart (the newest cup and the moves: grind, ratio),
                        # dial_in_trial.dart (input), dial_in_targets.dart (bands), suggestion.dart (result,
                        # applySuggestion), dial_in_config.dart (per-method/roast numbers as const data),
                        # cup_taste.dart (CupTaste: quick taste and the engine's taste reading)
    maintenance/        # maintenance_rules (checkMaintenance), maintenance_math (MaintenanceStatus, pure),
                        # maintenance_repository (the only writer), maintenance_reminders (notifications),
                        # maintenance_providers (ADR-0057)
    rating/             # rating domain, ratings repository, reminder service — shared by brew, rating,
                        # stats, export, share (ADR-0015, ADR-0017)
    platform/           # small platform channels (keep-awake ADR-0014, timer_cues.dart ADR-0034,
                        # reminder_scheduler.dart ADR-0017, launch_actions.dart = coffee_diary/launch
                        # ADR-0045,
                        # file_transfer.dart = coffee_diary/files ADR-0019, google_auth.dart =
                        # coffee_diary/google_auth ADR-0037, photo_capture.dart =
                        # coffee_diary/photos ADR-0022, text_recognizer.dart = coffee_diary/ocr ADR-0023,
                        # speech.dart = coffee_diary/speech ADR-0056;
                        # ocr_page.dart = OcrLine/OcrPage, pure Dart, re-exported by text_recognizer.dart)
    photos/             # PhotoStore, PhotoJanitor, photo providers, photo flow (takePhoto) (ADR-0022)
    export/             # export table registry, data.json writer, ZIP, CSV, export steps, import reader/
                        # normalizer/checks/importer, DataTransfer; exportSerializer
                        # (ADR-0010, ADR-0018, ADR-0020)
    backup/             # automatic backup state + service (ADR-0021); drive_backup.dart = Drive
                        # REST client (ADR-0037) with parts drive_session.dart (the only HttpClient site
                        # for Drive) and drive_versions.dart (versions, download, "(previous)" copy; ADR-0053);
                        # drive_ref.dart (gdrive: location ref)
    sync/               # optional online dataset sync (ADR-0043): sync_ids (ids, default source, URL
                        # normalization), sync_format (manifest/dataset parsing), sync_targets (registry, data),
                        # sync_content + sync_plan (pure diff rules), https_fetcher (the only network file
                        # besides drive_backup.dart), sync_engine (run) = sync_fetch (network phase) +
                        # sync_apply (write phase), sync_report (result types), sync_repository (sources, tags),
                        # sync_providers, sync_button + sync_report_sheet (shared by equipment and settings)
    l10n/               # ARB files, l10n.dart (context.l10n); generated/ is git-ignored
    settings/           # AppSettings model + repository + providers
    ui/                 # SHARED UI KIT (Dario) — buttons, fields, cards, handed layout;
                        # coffee_mark.dart = the brand mark painter (ADR-0031); qr_code_view.dart (ADR-0051);
                        # coffee_label_art.dart = the generated label (ADR-0052); marquee_text.dart =
                        # one-line text that scrolls only when it does not fit (R18);
                        # slim_progress_bar.dart = SlimProgressBar (EntityRow.progress) and
                        # favorite_star.dart = FavoriteStar, FavoriteName (name + star), FavoriteToggle (R19);
                        # ratio_pill.dart = RatioPill, split_bar.dart = SplitBar (blend bar + legend) (R20);
                        # charts/ = BarChart (optional target band), RangeBar, ChartStyle (moved from stats, R22)
    utils/              # ids, calendar dates, decimal parsing, durations, clock.dart (nowProvider, M8;
                        # dayTickProvider, R19), mass_format.dart (formatMass, R19)
  features/
    stock/              # coffees, lots (F2); coffee link import: data/coffee_link_import.dart,
                        # ui/coffee_import_screen.dart (R15, ADR-0050); remove grams (R17, ADR-0054):
                        # ui/widgets/remove_grams_sheet.dart, data/bag_history.dart + ui/widgets/bag_history_tile.dart
    equipment/          # methods, grinders, waters, recipes (F3, R4); maintenance list + form (R19, ADR-0057)
    brew/               # diary, brew form, timer (ui/timer/) (F4); R19: compare (data/brew_compare.dart,
                        # ui/brew_compare_screen.dart + brew_compare_pick.dart), brew_form_save.dart (saveBrew),
                        # ui/widgets/ brew_tds_field, brew_grind_hints_field + grind_hint_chips, brew_copied_line,
                        # brew_voice (+ ui/timer/guide_voice.dart), brew_timeline_layout
                        # (pure strip geometry of BrewTimeline); R22 suggestions (ADR-0061):
                        # data/suggestions_providers.dart, ui/suggestions/ (screen, card, trial list, texts,
                        # help), ui/widgets/quick_taste_sheet.dart
    rating/             # rating screen, reminder host (F5)
    scan/               # label reading: word lists, lexicon (+ buildLabelLexicon), parser, service,
                        # OcrPages cache, water label parser + words (data/); review screens and the shared
                        # LabelReading life cycle (ui/) (F7, ADR-0024; waters ADR-0039)
    stats/              # statistics: period/range + SQL aggregates (data/), tab, cards (charts: core/ui/charts/)
                        # (F8, ADR-0025, ADR-0026); origins map (F10): asset decoder + hit test
                        # (data/world_map.dart), origin rows (data/origin_stats.dart), painter (ui/map/),
                        # map page (ui/origins_map_screen.dart) (ADR-0027, ADR-0028); year in review
                        # (data/year_review.dart, ui/widgets/year_review_card.dart; R19)
    share/              # share card: data (model, mappers, coffee_link_mapper), ui (card, capture, preview,
                        # image_share_actions shared with the QR card, qr_card + qr_card_screen) (F9, ADR-0030,
                        # ADR-0051); year card (data/year_card_mapper.dart, ui/year_card.dart +
                        # year_card_screen.dart; R19)
    settings/           # settings screen (F1), custom catalog value screens (ADR-0012),
                        # "Backup & export" data page and import sheet (F6); data_actions.importPlan (the one
                        # import continuation), backup_guard + found_backup_sheet (connect guard, Drive and
                        # folder) + drive_restore (Drive version list) (ADR-0053)
drift_schemas/          # committed drift schema snapshots (ADR-0007)
data/                   # the default sync source: manifest.json + dataset files (waters, recipes) + README (ADR-0043);
                        # validated by test/data/data_files_test.dart
assets/sounds/          # timer_edge.wav, timer_mark.wav (generated, stored uncompressed in the APK; ADR-0034)
tool/sounds/            # make_timer_sounds.dart: deterministic WAV generator (byte test in test/tool/)
assets/map/world_110m.bin  # generated by tool/world_map (ADR-0027)
tool/world_map/         # map asset build script + README (source, SHA-256, licence)
```

Each feature: `data/` (repository, queries) and `ui/` (screens, feature widgets, providers).
No feature imports another feature's `ui/`; cross-feature reuse goes through `core/`.
What several features show lives in `core/ui/`: `share_or_save.dart`, `import_error_dialog.dart`,
`guide_voice_toggle.dart`; what several features read lives in a feature's `data/` (`stats/data/stats_providers.dart`).
A screen imports `app/routes.dart` (paths and `leaveMissing`), not `app/router.dart`, which imports every screen.
Full-screen pages (detail, forms) are top-level go_router routes outside the tab shell.

## Data model

All tables have `id TEXT PK (uuid)`, `createdAt`, `updatedAt` (UTC) via the `EntityColumns` mixin,
except `settings`, `ratings` (keyed by `brewId`; declares its own `createdAt`/`updatedAt`) and link tables
(`coffee_catalog_items`, `rating_flavor_tags`, `brew_lots`, `coffee_origins`, `coffee_origin_items`), which belong to
their parent row.
DateTimes are stored as ISO-8601 UTC text (ADR-0007). Schema version: **24** (R24:
`grinders.clickMicrons`/`clicksPerNumber`/`clicksPerTurn`/`dialReversed`, ADR-0063; one step `from23To24`; v23 = R22:
`brew_methods.brewStyle` and `brews.quickTaste`, ADR-0061; one step `from22To23`; v22 = R20: the `brew_lots` table, a brew's
bags with their grams, replaces `brews.lotId`, ADR-0059; `coffee_origins` + `coffee_origin_items` and the catalog kind
`species`, ADR-0060; one step `from21To22`; v21 = R19: `brews.tdsPercent`,
`coffees.favorite`, `grinders.burrType`/`burrSizeMm`, the `maintenance_items` table, ADR-0058, ADR-0057; one step
`from20To21`; v20 = R18: `lots.openedDate`, ADR-0055; v19 = R17: `lot_withdrawals`, ADR-0054;
v18 = R15: `coffees.labelColor`, ADR-0052; v17 = R12: guided recipes, the recipe
plan as one `recipes.steps` list, ADR-0049; v16 = grams per pour, bloom water
grams, recipe pour plan, the yield on every built-in method, ADR-0047; v15 = removed sync sources kept; v14 = sync
sources and records, no preset waters, ADR-0043; v13 = pours as intervals, ADR-0044; v12 = coffee altitude, ADR-0042;
v11 = water conductivity, ADR-0040).

| Table | Key fields |
|---|---|
| `catalog_items` | kind (`origin` \| `process` \| `roastLevel` \| `variety` \| `flavor` \| `species` (v22: built-ins `arabica`, `robusta`, `liberica`, `excelsa`; ADR-0060)); `CatalogKind.perOrigin` = `species, origin, process, variety` live on a coffee origin, the others on the coffee; builtInKey (nullable; origin key = ISO 3166-1 alpha-2), label (custom only). Unique (kind, builtInKey). Flavor built-ins follow the SCA wheel (3 tiers, wheel order) with parents in `CatalogKind.builtInParents`, not in the schema (ADR-0016). Custom origins have no ISO code and are listed beside the map, not on it (ADR-0028). ADR-0008 |
| `coffees` | roaster, name, farm, notes, photoPath (nullable, relative `photos/<uuid>.jpg`, ADR-0022), labelColor (v18, nullable text: a `LabelColor` name, null = Automatic; unknown names kept and drawn as Automatic; ADR-0052), favorite (v21, bool NOT NULL default false; written only by `CoffeesRepository.setFavorite`, which bumps `updatedAt`; not in coffee links or CSV; ADR-0058). Region and altitude moved to `coffee_origins` in v22 |
| `coffee_origins` | (v22, R20) a coffee's origins: id (uuid; `<coffeeId>:origin` when made by the v22 migration), coffeeId → coffees (cascade; index `coffee_origins_coffee`), position (0-based), percent (int 1–100, nullable = equal share of the rest), region, altitudeMinM/altitudeMaxM (int m a.s.l., both or none, 0–6000, `checkAltitude`, ADR-0042). 0..5 per coffee: 1 = single origin, 2+ = blend (derived). Rules `checkOriginPercents`, `originShares`, `speciesMix` (`core/stock/coffee_origins.dart`). ADR-0060 |
| `coffee_origin_items` | (v22) originId → coffee_origins (cascade), itemId → catalog_items (restrict; index `coffee_origin_items_item`); PK (originId, itemId). Species, country, process (single) and varieties (several) of an origin. ADR-0060 |
| `coffee_catalog_items` | coffeeId → coffees (cascade), itemId → catalog_items (restrict). Roast level and flavor notes (since v22; origin, process and varieties are per origin) |
| `lots` | coffeeId → coffees (cascade), weightGrams, roastDate, purchaseDate, openedDate (v20, nullable; date-only; null = the day of the first brew counts, ADR-0055), price, lowStockThresholdGrams (nullable = use default), archived, notes |
| `lot_withdrawals` | (v19, R17) grams removed from a bag without a brew: lotId → lots (cascade; index `lot_withdrawals_lot`), grams (real, 0.1–100,000, ≤ 1 decimal), removedAt (UTC, set on create), reason (nullable, ≤ 100 chars). Rule `checkWithdrawal` (`core/stock/lot_rules.dart`); written only by `LotsRepository`. Not consumption: Stats ignore it. ADR-0054 |
| `grinders` | name, notes, archived, clickMin/clickMax/clickStep (real, nullable; all or none), rpmMin/rpmMax (int, nullable; both or none), burrType (v21, nullable text: a `BurrType` name `conical` \| `flat` \| `blade`, ≤ 32 chars; unknown kept, shown as unset, kept by an edit that leaves the chips alone), burrSizeMm (v21, int 10–150, nullable; null for `blade`; `checkGrinderBurrs` in `core/equipment/grinder_burrs.dart`, the list 38–98 mm is UI data), clickMicrons (v24, real 1–200, nullable), clicksPerNumber (v24, int 2–10, nullable), clicksPerTurn (v24, int, nullable; a multiple of clicksPerNumber): facts of ready-made grinders, written only by sync and import, never shown as such (`checkGrinderCalibration`, ADR-0063), dialReversed (v24, bool, default false: higher numbers are finer; set in the grinder form or by sync), sortOrder (user order). Data class extends `OrderedItem`. ADR-0035, ADR-0038, ADR-0039, ADR-0058, ADR-0063 |
| `maintenance_items` | (v21, R19) name (trimmed, 1–60), grinderId (nullable → grinders cascade; index `maintenance_items_grinder`; required with grams), intervalDays (int 1–3650) **or** intervalGrams (int 100–1,000,000, multiple of 100), exactly one; lastDoneAt (UTC instant). Rule `checkMaintenance` (`core/maintenance/maintenance_rules.dart`); written only by `MaintenanceRepository`. No history of past "done" events. ADR-0057 |
| `waters` | name (may repeat), brand, kind (`bottled` \| `tap` \| `filtered` \| `recipe`, default `bottled`), tdsMgL (dry residue at 180 °C), calciumMgL, magnesiumMgL, bicarbonateMgL, ph, conductivityUsCm (µS/cm as printed, v11), sodiumMgL, potassiumMgL, chlorideMgL, sulfateMgL, nitrateMgL (real, all nullable; mg/L and µS/cm 0–20,000, pH 0–14, ≤ 2 decimals), notes, sortOrder (user order), archived. Data class extends `OrderedItem`. No preset waters since v14 (ADR-0043): the v13 → v14 step deleted the untouched, unused `water:<key>` presets seeded by v11 (ADR-0040); kept ones are user rows. ADR-0039, ADR-0040 |
| `brew_methods` | builtInKey (unique, nullable; built-in id `method:<key>`), name (custom only), icon (plain text: a `MethodIcon` name or `emoji:<one emoji>`; unknown values kept, shown as the cup; ADR-0048), fields (set of `BrewField`, text via converter), ratioBasis (`water` \| `beverage`), brewStyle (v23, nullable text: a `BrewStyle` name `percolation` \| `immersion`, ≤ 32 chars; null = no suggestions; built-ins seeded from `BuiltInMethod.style`; unknown kept, read as null, kept on edit via `MethodDraft.keepBrewStyle` unless the user picks a style; ADR-0061), archived (UI: hidden), sortOrder (user order). ADR-0011, ADR-0038 |
| `recipes` | methodId → brew_methods (cascade), name, doseGrams, waterGrams, beverageGrams, waterTempC, grinderId → grinders (restrict), grindSetting, grindClicks (real?), grindRpm (int?), notes, steps (v17: JSON text `[{"kind":"bloom","startMs":0,"endMs":10000,"grams":45}, {"kind":"swirl","startMs":10000}, ...]` via `RecipeStepsConverter`, nullable: null = no plan; replaces v16 `bloomPourGrams` + `pourGrams`; ADR-0049) |
| `brews` | methodId (→ brew_methods restrict), recipeId (nullable, → recipes set null), grinderId (nullable, → grinders restrict), waterId (nullable, → waters restrict; index `brews_water`, ADR-0039), doseGrams, waterGrams, beverageGrams, tdsPercent (v21, real?, 0.01–30, ≤ 2 decimals, `checkTds`; a brew-level measurement, not a `BrewField`, ADR-0058), quickTaste (v23, nullable text: a `CupTaste` name `sour` \| `bitter` \| `weak` \| `flat` \| `good`, ≤ 32 chars; unknown kept, read as null; written only by `BrewsRepository.setQuickTaste`, which bumps `updatedAt`; never copied by Brew again; ADR-0061), waterTempC, grindSetting, grindClicks (real?), grindRpm (int?), totalTimeMs, bloomPourEndMs (int?, v13), bloomEndMs, bloomPourGrams (real?, v16, needs a bloom end), pours (v13: JSON text `[{startMs, endMs?}]` via `PourIntervalsConverter`, replaces `pourMarksMs`; ADR-0044; v16: optional `grams` per item, key left out when none, ADR-0047), notes, brewedAt. No photo column (brew photos deferred, ADR-0022). Index `brews_brewed_at` (M8, ADR-0025). The bags are in `brew_lots` (v22; `lotId` and index `brews_lot` removed). ADR-0009, ADR-0013 |
| `brew_lots` | (v22, R20) a brew's bags: brewId → brews (cascade), lotId → lots (restrict; index `brew_lots_lot`), grams (real, 1–1000, ≤ 1 decimal), position (0-based order). PK (brewId, lotId). One row for a single-bag brew (grams = dose), 2–5 for a blend (dose = Σ grams rounded to 0.1); no row = no bag. Rule `checkBlend` (`core/brew/blend.dart`); written only by `BrewsRepository` with the brew row (bumps its `updatedAt`). ADR-0059 |
| `ratings` | brewId (PK → brews cascade; one rating per brew), overall (1–10), aroma, acidity, body, sweetness, aftertaste (1–10, nullable), notes. ADR-0015 |
| `rating_flavor_tags` | brewId → ratings (cascade), itemId → catalog_items (restrict, kind `flavor`); PK (brewId, itemId). ADR-0015 |
| `settings` | key (PK), value (JSON-encoded). One row per `AppSettings` field; see [specs/m1-app-shell.md](specs/m1-app-shell.md) |
| `sync_sources` | name, baseUrl (normalized `https://…/`), enabled, lastSyncedAt (nullable), removed (v15, default false: removed by the user but kept, hidden and never synced, while it holds released records; adding its address again lists it again). Default row `coffee-diary` seeded once (onCreate, v13 → v14, local reset, replace of a pre-v14 file). ADR-0043 |
| `sync_records` | id = `<sourceId>:<target>:<recordId>` (= the local row's id while linked), sourceId → sync_sources (cascade), target (`SyncTarget.key`), recordId, state (`linked` \| `released`), baseline (canonical content as sync last wrote it; null when released), goneUpstream. Index `sync_records_source`. Released rows = the dismissed list. ADR-0043 |

### Rules
- **Remaining grams are derived**, never stored: `lot.weightGrams − (Σ brew_lots.grams + Σ lot_withdrawals.grams)`
  of the bag (`LotStock.takenGrams`, ADR-0054; since v22 a brew takes its part's grams, ADR-0059), rounded to 0.1 g,
  computed only in `LotStock.remainingGrams` and read only through `LotsRepository` (`brew_lots` → `brews` joined as
  a chain, removals as a correlated subquery: never two joined child tables of `lots`).
  Negative is allowed; the UI warns. Removals run inside `DepletionService.track` like brews.
  Status: `< 0` overdrawn, `= 0` finished, `< threshold` low (threshold = lot override or setting; 0 = off).
- **Depletion** (remaining crossing from > 0 to ≤ 0) is detected only by `DepletionService.track`;
  auto-archive or "Archive this bag?" per setting (ADR-0009). Archived lots are hidden from pickers.
- **Catalog values** (built-in + custom) live in `catalog_items`; built-ins are seeded on open with
  deterministic ids, labelled via one ARB `select` per kind, never renamed or removed (ADR-0008).
- **Date-only fields** (roastDate, purchaseDate, openedDate) store `DateTime.utc(y, m, d)`; never `toLocal()`.
- **Opened date is derived at read** (ADR-0055): `openedDateOf(lot.openedDate, firstBrewedAt)`
  (`core/stock/stock_math.dart`, the only derivation; `LotStock.effectiveOpenedDate`) = the stored date, else the
  local calendar day of the bag's first brew (`min(brews.brewedAt)` over the bag's parts, read by the one stock query
  next to the sums; a blend opens every bag in it),
  else none. Removals do not open a bag; nothing is written when a brew is saved; the effective date is never
  stored or exported.
- **Optional text** is trimmed; blank is stored as `null`. `price` is a plain number (no currency).
- A lot or coffee referenced by brews (through `brew_lots`) cannot be deleted (`StockInUseException`); archive instead.
- **Blends** (R20, ADR-0059): `BrewEntry.parts` (`BrewPart`: lot, coffee, grams; position order) is the only way to
  read a brew's bags. Titles join the coffee names with " + "; "same coffee" (compare, grind hints) = the same set
  of coffees (`BrewEntry.coffeeIds`). A brew's cost = `partsCost` (`core/stock/stock_math.dart`): Σ grams × price ÷
  weight, null unless every bag has a price.
- **Method behaviour is data** (ADR-0011). `BrewField` enum (`dose, water, beverage, temperature,
  grinder, grindSetting, bloom, pours`; `beverage` = UI "Coffee in cup", R10) drives which fields the brew form and
  recipe form show and which timer phases exist. `dose` is always on (stock needs it); `bloom` and
  `pours` are timer phases — there is no `hasBloom` column. Ranges and decimals live on the enum and are checked
  by `checkBrewValues` (too many decimals is rejected, never rounded). There are **no** `if (method == espresso)` branches anywhere.
- **Built-in methods** are seeded rows `method:<key>` (fixed timestamps, `name` null, label from l10n
  `brewMethodName`). Users may edit icon/fields/ratio basis, hide and reset them; never rename or delete.
  A later default change migrates only rows whose icon, fields and ratio basis still equal the previous
  release's defaults (content check; `archived` and `updatedAt` ignored, since hide/show and reset bump it).
- Ratio is computed — `water / dose` or `beverage / dose` per the method's `ratioBasis` — not stored.
- **Grinder scales** (ADR-0035): `checkGrinderScales` (`core/equipment/grind_scale.dart`) is the one rule (repository,
  import, form): clicks 0–999, step 1 · 0.5 · 0.25 · 0.1, max > min, whole steps, ≤ 2,000 steps; RPM 10–5,000,
  multiples of 10. **Grind clicks/RPM belong to the `grindSetting` field** (`BrewValues.only`/`present`);
  checked with fixed limits by `checkBrewValues`, never against the grinder's current scale (editing a grinder
  never invalidates old brews, recipes or imports; the UI widens the slider for off-range stored values).
- **Click calibration** (R24, ADR-0063, [spec](specs/r24-ready-grinders.md)): clicks are the only value stored, typed
  and shown; microns are internal. `dialText` (`grind_scale.dart`, pure) turns whole clicks into the dial's reading
  (`0.6.0`, `6.5`), shown only in parentheses after the clicks through `withDialText`; never parsed, never localized,
  not in the CSV. `GrindersRepository.update` keeps the three columns unless the click step changes or the range goes.
  `dialReversed` belongs to the draft (an edit never clears it); it only turns "finer" into a higher dial value in the
  suggestions (`GrinderScale.reversed`).
- **Waters** (ADR-0039): `checkWaterValues` (`core/equipment/water_params.dart`, pure Dart) is the one rule for
  the analysis values (repository, import, form, label parser plausibility); limits live on the `WaterParam`
  enum; too many decimals are rejected, never rounded. **Hardness and alkalinity are derived, never stored**:
  hardness as CaCO₃ = 2.497·Ca + 4.118·Mg (needs both), French degrees = ÷ 10; alkalinity as CaCO₃ = 0.8202·HCO₃.
  The param ↔ column mapping lives only in `water_values.dart`. Each `WaterParam` has a `unit` (`mgPerL`, `none`,
  `microSiemensPerCm`); formatting and the label parser's accepted units follow it (ADR-0040). The **TDS meter
  estimate** = conductivity × `tdsMeterFactor` (0.5) and the **coffee judgement** (`judgeWater`,
  `core/equipment/water_judgement.dart`: hardness, alkalinity and TDS rounded to whole mg/L, ranges as data on
  `WaterMetric`, worst level wins, at least two measures) are derived, never stored or exported.
  **No preset waters** since v14 (ADR-0043, superseding ADR-0040's seeding): the same 12 waters are the first
  online dataset (`data/waters.json`). The frozen ADR-0040 data lives only in `core/db/legacy_preset_waters.dart`
  for the v13 → v14 step and `exportSteps[13]`. A brew's water is brew-level (not in
  `BrewValues`, not on recipes, not a `BrewField`); a new brew starts with the water of the most recent brew while
  it is active. Grinders and waters share the ordered-item code (`OrderedItem`, `OrderedRows`, `orderedSections`,
  `OrderedItemField`); never a per-entity copy.
- **Online sync** (ADR-0043): optional and manual (a Sync button per section; no background sync). One engine:
  fetch (`HttpsFetcher`, HTTPS only, redirects by hand to HTTPS only, same-origin dataset paths, size limits,
  timeouts) → parse (`sync_format.dart`) → rows built through the import path (`normalizeRow` →
  `ExportTable.fromJson` → `checkRow`; no second validator) → `planTarget` (pure, the only place the diff rules
  live) → apply every target of every source in **one** transaction. Targets are data (`syncTargets`: fields,
  name fields, `SyncUse` references, fixed values); a guard test compares the uses with `exportReferences`.
  **Never overwrite:** a linked row whose content (export JSON minus id, timestamps, `sortOrder`, `archived`)
  differs from its baseline, or that is used, is released for good; a released record is never updated or
  added again; a deleted row is released at the next sync. Removed at the source = kept with `goneUpstream`.
  A new record whose name (folded, `syncNameKey`) or id is taken is skipped. Built-in methods and catalog values
  are never synced. **Tags:** `SyncRepository.watchTags(target)` lists rows that are still the source's
  (linked, present, unedited, unused); every other non-built-in row is "Yours".
- **Price per kg is derived, never stored** (`pricePerKg` / `priceFromPerKg` in `core/stock/stock_math.dart`);
  only the bag `price` is persisted and exported.
- **References:** a referenced row cannot be deleted (`InUseException`, base of `StockInUseException`);
  the UI suggests archive/hide. Recipes cascade with their method. Methods, grinders and waters used by brews
  throw `InUseException`. Deleting a recipe unlinks its brews (`recipeId = null`) and bumps their
  `updatedAt` in the same transaction (the FK `SET NULL` is only the backstop). Pickers show active items
  plus the current selection, even if archived or hidden.
- **Brew timing** (ADR-0013, ADR-0044 from v13, 2026-12-02): times are ms from the start, stored on the brew
  row (`totalTimeMs`, `bloomPourEndMs`, `bloomEndMs`, `pours` as start–end intervals; no marks table).
  `checkBrewTiming` (`core/brew/brew_timing.dart`) is the only place the invariants live (total ≤ 48 h,
  `bloomPourEnd ≤ bloomEnd ≤ total`, pours sorted, `bloomEnd ≤ start < end ≤ total`, non-overlapping, ≤ 30,
  any mark needs a total; v16: pour and bloom water grams 0–5000 g, ≤ 1 decimal via `checkPourGrams`
  (`core/brew/pour_grams.dart`), bloom grams need a bloom end). Pour durations, gaps, bloom, drawdown are derived getters on `BrewTiming` (null
  when an end is unknown). The timer runs, pauses (paused time not counted), undoes and resets; elapsed of a
  running span = max(monotonic, wall clock).
- **Pour grams** (ADR-0047): the grams of each pour and of the bloom water ride on the timing (`PourInterval.grams`,
  `BrewTiming.bloomPourGrams`).
- **Recipe plan** (ADR-0049): `RecipePlan` (`core/brew/recipe_plan.dart`) = one ordered list of `RecipeStep`s
  (`bloom`, `pour`, fixed actions `swirl, stir, press, invert, steep, drawdownEnd`, `note`); times all or none
  (none = the grams-only plan, times = a **guided** recipe, derived, no flag). `checkRecipePlan` is the only rule
  (repository, import, sync, form); water steps follow the method (`only`), actions fit every method; stored
  sorted by time. Brews store no plan data: a guided run records ordinary marks and grams. The guided timer is a
  mode of `BrewTimer` driven by `GuidedPlan` / `guideProgress` (`core/brew/guided_plan.dart`, pure): events fire
  at planned instants (`atMs + shift`), Next step shifts every later event, Pause holds; the live gram estimate
  is derived, never stored. The water rule (`adviseWater`, pure): all parts with grams and water empty → fill with the
  sum; different → hint; never an overwrite. Retained water and the yield estimate (`core/brew/retention.dart`) are
  derived, never stored; no rule compares the yield with the water.
- **Editing a brew never drops stored values or marks**: create keeps only what the method shows;
  update keeps the method's fields and phases plus every one the brew already has a value for.
- `brewedAt` = when the timer was started, else when the brew is saved (not editable in M4).
- **Ratings** (ADR-0015): one per brew; `checkRating` (`core/rating/rating.dart`) is the only score rule
  (1–10, overall required, notes trimmed, flavor ids de-duplicated). Only `RatingsRepository` writes
  ratings and their tags — except `CatalogRepository.replace`, which moves/drops `rating_flavor_tags`
  rows and bumps the affected ratings' `updatedAt` (m5 §2.5); the attribute ↔ column mapping lives only
  in `RatingsRepository`. Missing brew or flavor →
  `NotFoundException`; a non-flavor catalog item → `ArgumentError`. Catalog usage, delete and replace count
  coffee **and** rating links (one link-table list in `CatalogRepository`).
- **Reminder** (ADR-0017): derived, never stored — `dueAt = brew.createdAt + ratingReminderMinutes`
  (≤ `maxRatingReminderMinutes` = 240), scheduled by `RatingReminders` from the unrated-brews stream and
  settings (`activeReminderMinutes`: 0 while the `notifications` master switch is off); restarts re-sync from the DB.
- **Import** (ADR-0020) = read (isolate) → migrate (`exportSteps`) → normalize → check → apply in **one**
  transaction (`PRAGMA defer_foreign_keys = ON`); refused whole on any problem, references must resolve
  inside the file. Merge = upsert (`ON CONFLICT DO UPDATE`), strictly newer `updatedAt` wins (compared at
  millisecond precision; export may carry microseconds when the DB has them, sub-ms differences are ties,
  so merging the same file twice is a no-op), ties keep the device, link rows
  follow their parent; never `INSERT OR REPLACE`/`insertOrReplace` (it deletes the row and cascades to
  children).
- **Export registry:** `exportTables` (`core/export/export_tables.dart`) is the only per-table list for
  export, import, merge and their tests; a new table = one entry (per-table rules go in its `check` /
  `columnNormalizers` hooks, never in a `switch`). Every `schemaVersion` bump adds an `exportSteps` entry
  (identity allowed) and a fixture `test/fixtures/export/vN.json`.
- **Device-local state** (backup location/grant — Android folder tree URI or Drive ref
  `gdrive:<email>?folder=<id>&file=<id>` (ADR-0037), iOS folder bookmark (ADR-0036); never a token — last backup, pending flag, the `paused` flag a local
  reset sets (ADR-0041)) lives in
  `<app-support>/backup_state.json`, never in the DB and never exported (ADR-0021) — the one exception to
  golden rule 4. It is also kept out of the OS device backup on Android (`backup_rules.xml` for Auto Backup,
  `data_extraction_rules.xml` for Android 12+ cloud backup and device transfer; ADR-0053): an OS restore brings
  back the DB and photos but no backup location. iOS still includes it in the iCloud device backup (ADR-0053
  Open items).
- **Recovery** (ADR-0064): `launch()` opens the diary through `DiaryRecovery`; when it does not open, `RecoveryApp`
  runs instead. Its files are set aside in `<app-support>/set_aside/<epoch ms>/`, with `moving.json` until the new
  diary works.
- **Local reset** (ADR-0041): `LocalReset.run()` pauses the automatic backup first (strict save of the
  device-local `paused` flag, waits for a write in flight), cancels reminders, deletes every row and reseeds
  the fresh-install rows in one transaction (`deleteAllRows` + `AppDatabase.seedFreshInstall`), deletes the
  photo directory, backup build copy, import safety copy and diaries set aside, and publishes default settings. While paused only
  explicit "Back up now" writes; a confirmed Resume or "Back up now" lifts it, and on Drive so does an applied
  import from the connected Drive backup (ADR-0053); any other import or undo keeps it (amended 2026-12-03).
- **Drive connect guard and restore** (ADR-0053, R16; Android with Play services only): the hold is ADR-0041's
  `paused` (no new field). `DriveBackup.choose` returns the backup file it finds in the app folder; when it is not
  the file this location already writes, or the backup is held, `BackupService.chooseLocation` commits the
  location with that file id and `paused: true`, writes nothing, and the UI downloads it to
  `<temp>/backup-restore/`, reads it with `readImport` and shows the guard sheet (Restore / Replace / Cancel). The
  write path never PATCHes a same-named file it did not know: `put()` returns `BackupWriteStatus.exists` (Dart
  only) and the service pauses; "Back up now" then shows "paused", not "saved". Every confirmed overwrite of a
  held Drive backup (Replace, Resume, Back up now) first calls `keepPrevious`: server-side `files.copy` to
  `coffee-diary-backup (previous).zip` (`BackupService.previousFileName`, source `modifiedTime` kept), then deletes
  older copies; a failed copy keeps the hold. "Restore from Google Drive" (`restoreTiles`: next to "Import a
  backup" on the data page and in the paused rows; shown whenever Drive is available, unconnected it runs the
  connect flow) lists `driveVersions()` = current file + Drive revisions + the "(previous)" copy, newest first;
  a revision Drive refuses (403) is pinned, downloaded, unpinned. Every Drive restore goes through
  `importPlan(…, restore: true)`: applied → the hold ends without a copy; any Undo → held again. Read and
  copy errors are `DriveFailure(status)`, a stalled download included; one SnackBar mapping
  (`driveFailureText`: offline, Drive access, storage full, else generic). The empty Diary shows "Already have a
  backup? Restore it" (`EntityListPage.emptyAction`) while `hasUserDataProvider` is false.
- **Folder connect guard** (ADR-0053 addendum, 2026-12-04; Android tree and iOS folder): the same guard for a device
  folder. `FileTransfer.chooseBackupLocation` returns a `BackupChoice` = `(location, existing)`: the native side
  leaves a non-empty `coffee-diary-backup.zip` already in the "Coffee Diary" folder untouched and reports it as
  `existing` (`FolderBackup`: last-modified, size; an empty file left by an earlier pick does not count).
  `FoundBackup` is the neutral interface of a found backup (`FolderBackup`, `DriveBackupVersion`).
  `chooseLocation` holds (`paused`) and writes nothing when the folder is not the one this location already
  writes (another tree URI / bookmark) or when the backup is held. `BackupService.downloadBackup(found, to)` copies
  either kind locally (`FileTransfer.readBackup` for folders: read only, into the app's cache), then one guard
  (`backupGuard`, `showFoundBackupSheet` with per-location texts `foundBackupTexts`) and one apply path
  (`applyRestoredPlan`: applied → resume without a copy). Any Undo of such a restore (SnackBar or the persistent
  row, after a restart too) holds the backup: `importPlan(restore: true)` leaves a device-local marker
  `safety/before-import.restore` next to the undo copy and `undoLastImport()` reports it. No "(previous)" copy in a folder. Automatic
  runs and "Back up now" on the chosen folder overwrite as before.
- **Photo files** (ADR-0022) are immutable, uuid-named files under `<documents>/photos/` (`.jpg` from the app; import also accepts PNG); `photoPath` is
  relative (`photos/<name>`, shape `PhotoStore.pathPattern`) in the DB and in the export. A replaced or
  removed photo is deleted only **after the commit** and only when no row references it and no open form has
  it pinned; a sweep at start and after every import removes orphans, `photos/.staging-*/` and
  `<temp>/captures/*`. `photoColumns` (`core/export/export_tables.dart`) is the one list of photo columns
  (export, import, janitor); a new photo column = one entry. Stored photos: long edge 1600 px, JPEG q85,
  upright, no metadata (no GPS, camera model or date). Capture originals live only in
  `<temp>/captures/` (Android `cacheDir/captures`, the only directory the channel accepts).
- **Label reading** (ADR-0024) = catalog lexicon (every item, built-in labels in every locale, the user's
  roasters) + word lists as data (`features/scan/data/label_keywords.dart`, `label_aliases*.dart`, tested) +
  a scored review of chips. The parser is pure Dart (no Flutter/l10n/drift import) and runs in an isolate;
  it has no `switch` over catalog keys or languages. Nothing is saved without the coffee form's Save.
  Water labels (ADR-0039): `readWaterLabel` (pure, `features/scan/data/label_water.dart`) with names, formulas,
  "below"/"absent" words and units as data (`label_water_words.dart`); exact name matching (no edit distance);
  reviewed as chips, nothing saved without the water form's Save. Coffee and water reviews share `OcrPages`
  (page cache) and `LabelReading` (sides, generation guard).
- **Statistics are derived, never stored** (ADR-0025): SQL aggregates only in `StatsRepository`
  (`features/stats/data/`) over bucket edges computed in Dart on the local calendar (`statsRange`, local
  `DateTime(y, m, d)` constructors, never `add(Duration)`) and bound as UTC `Variable<DateTime>`; no
  `strftime`/`localtime` in SQL. Range queries on `brews.brewedAt` use `brews_brewed_at` (query-plan test).
  "Now" comes from `nowProvider` (`core/utils/clock.dart`), overridden in tests. State derived from "now" that must
  not go stale while the app stays open (maintenance due state) also watches `dayTickProvider` (same file, R19),
  which refreshes on app resume and at the next local midnight. The stats period is in memory only (not persisted,
  not exported). The Stats "Favourites" filter (`StatsFilter.favoritesOnly`, in memory) adds `c.favorite = 1` in
  the one coffee `WHERE` builder.
  **Blends** (R20, spec r20 BL15–BL18): stats read one row per brew part; grams and cost count each coffee's share
  (part grams), brew counts stay whole (a blend counts once in each coffee it used), a coffee's average score
  weights each brew by its share (grams ÷ dose), and a brew is priced only when every bag it used has a price. A
  coffee filter keeps only the matching parts. **Origins** (R20, ADR-0060): in the origin group (and the map) a
  country's grams and score weight = bag share × origin share (`originShares`; missing percentages = equal shares of
  the rest); counts stay whole. Origin and process filters keep a coffee when any of its origins matches.
- **Charts** are own `CustomPainter`s with one semantics node per bar (ADR-0026, no chart package); colors and
  label styles come only from `ChartStyle` (`lib/core/ui/charts/`, moved there in R22), also used by the origins
  map, the year card and the Suggestions trial-time chart (`BarChart` with a target band).
- **Suggestions** (R22, ADR-0061, [spec](specs/r22-suggestions.md)): one pure engine (`core/brew/dial_in.dart`)
  reads the brews of one coffee set on one method, tries its rules in order (the first answer wins) and returns
  exactly one change with a reason and a confidence.
  Method family = `brewStyle` (flow-through / immersion); per-method and per-roast numbers are const data in
  `dial_in_config.dart` keyed by `BuiltInMethod` (others use the family default), never code branches. Taste reading:
  quick taste, else the rating, else none. The personal grind slope is used only when it agrees with a taste
  direction; a time-only change moves one grinder step. One grinder step (`GrinderScale.tasteStep`) = the clicks
  nearest to `tasteTravelMicrons` when the grinder has `clickMicrons`, else one or two clicks by the scale's size
  (R24, ADR-0063). Nothing derived is stored or exported.
- **Generated images** are widgets captured at a fixed logical size with no text scaling; nothing about them
  is persisted (ADR-0030). The QR card is 360 × 360 captured to 1181 × 1181 px with a 600 dpi `pHYs` chunk
  (`core/export/png_density.dart`) = 5 × 5 cm (ADR-0051).
- **Generated label** (ADR-0052): a coffee without a usable photo is drawn by `CoffeeLabelArt` through the
  `fallback` slot of `PhotoField`/`PhotoThumb`; never stored. Its colour = `effectiveLabelColor` (the stored
  `labelColor`, else FNV-1a of folded name + roaster); swatch hex values only in `theme.dart`, ink contrast ≥ 4.5.
- **Coffee links** (ADR-0050): `lib/core/coffee_link/coffee_link.dart` is the only codec in the app (the web page has
  a JS twin kept equal by `test/fixtures/coffee_link/vectors.json`). Link ≤ 280 bytes (QR v17 at level H); fixed
  cap and drop order; decode never throws. Built-in values travel as keys, customs as labels. Import
  (`CoffeeLinkImporter`) resolves key → built-in, label → built-in in any locale → existing custom/synced value →
  new custom, and creates the coffee through `CoffeesRepository.create` in one transaction; nothing is written by
  the preview. An imported coffee is an ordinary row (no provenance).
- **Persisted enums:** adding a value to `BrewField`, `RatioBasis`, `CatalogKind`, `WaterKind`, `SyncState` or `RecipeStepKind` bumps `schemaVersion`
  (an empty step is fine) so older apps reject the export; `MethodIcon`, `LabelColor` and `BurrType` are plain text
  with a fallback.
- **Method icon value** (ADR-0048): `brew_methods.icon` is `<MethodIcon name>` (`pourOver`) or `emoji:<emoji>`
  (`emoji:👩‍🍳`), one grapheme cluster, ≤ 16 UTF-16 units, with an emoji mark (`methodEmoji`). Import and sync
  keep any text (unknown names fall back to the cup when shown); the `icon` column normalizer canonicalizes a
  valid emoji value. Parsed by `MethodIconValue.parse`, drawn by `MethodIconView`.
- **TDS and extraction yield** (R19, ADR-0058): `checkTds` and `extractionYield` (`core/brew/extraction.dart`) are
  the only rule and the only formula (EY = TDS % × Coffee in cup g ÷ dose g, never stored; ideal 18–22 % as data,
  `idealExtraction`). The form shows it last, behind "Add TDS" (R25), when the method has Coffee in cup or the brew
  already has a TDS. Text through
  `brewTdsText` / `brewExtractionText` (`core/brew/brew_labels.dart`). Brew again never copies TDS.
- **Brew again** (R19): `brewAgainStart` (`core/brew/brew_defaults.dart`, pure) is the one start; route
  `/brews/new?from=<id>` on the same `BrewForm`. Copies method, bag (same if active with grams, else the newest
  active bag of the coffee with grams), recipe link, values, grinder and water; never notes, TDS, timing or rating.
  R20: copies every part of a blend with its grams (the bag rule per part; parts landing on one bag merge). A new
  brew starts with the first bag of the latest brew only.
- **Compare** (R19): `compareBrews` (`features/brew/data/brew_compare.dart`, pure) builds rows only from the brew
  text helpers; "different" = the two displayed texts differ.
- **Grind hints** (R19): `grindHints` (`core/brew/grind_hints.dart`, pure) over the diary the form already
  watches: same coffee (R20: the same set of coffees) and grinder, grouped by the stored (setting, clicks, rpm), ≤ 4,
  average score first.
- **Voice coach** (R19, ADR-0056): `guideStepInstruction` (`core/brew/guide_text.dart`) builds the now card text
  and the spoken text. R23 (ADR-0062, spec r23): `guideCues` (`core/brew/guide_speech.dart`, pure) builds the
  plan's voice timeline once, unshifted (say cues: instructions and/or a wait or the drawdown phrase; count cues:
  3-2-1 in the `stepLead` before a step); `guideSpeechAt` says what is due at the shifted time and the next cue's
  time; `guideSpeechText` / `guideSpokenDuration` (`guide_text.dart`) build the words. `GuideVoice` is updated on
  every timer event and, while the voice is on and the run is running, keeps one injectable one-shot `Timer` to the
  next cue (cancelled on pause, reset, stop, release). Offline voices only, in the app language; the `guideVoice`
  setting is exported.
- **Maintenance** (R19, ADR-0057): due state, grams ground and notify time are derived, never stored
  (`maintenanceStatus`, `core/maintenance/maintenance_math.dart`, pure): grams = Σ dose of the grinder's brews after
  `lastDoneAt`; days on local calendar dates (never `add(Duration)`); notify at the first 09:00 local
  (`maintenanceNotifyHour`) at or after due, once per cycle. `MaintenanceRepository.watchAll` = items + one brews
  query (index `brews_grinder`). `MaintenanceReminders` (reactive, like `RatingReminders`) schedules
  `maintenance:<itemId>` on the reminders channel only for future instants, cancels on delete/done/switch off, and
  `cancelAll()` runs with the rating reminders before a replace import. A maintenance item is a `SyncUse` of a
  grinder (a used synced grinder is released, like brews and recipes).
- **Year in review** (R19, spec r19 §3.6; image rules of ADR-0030): `YearReview` (`features/stats/data/year_review.dart`)
  is built from the existing Stats aggregates over `yearRange(year)` with `StatsFilter.none` (the Stats period and
  filters never apply). Offered years = `StatsRepository.watchYearsWithBrews(lastReviewYear(now))`: years with at
  least one brew, up to last year, plus the current year in December. The card stays above the "no brews for these
  filters" state. `YearCard` is drawn at the share card size and captured through `ImageShareActions`; nothing is
  stored or exported.
- **Masses** (R19): `formatMass` (`core/utils/mass_format.dart`) is the one display rule for a gram total: under
  1,000 g in grams ("850 g"), from 1,000 g in kg with one decimal (rounded to 0.1 g first). Stats, origins,
  maintenance and the year card use it.
- **Favourites** (R19): a coffee flag, never a bag. Bag pickers sort favourite coffees' bags first
  (`sortLotChoices`); `FavoriteName` draws name + star everywhere; the Stock filter `stockFavoritesOnly` is a
  `StockView` setting (exported).

## Export format

Specs: [specs/m6-export.md](specs/m6-export.md) (ADR-0010, ADR-0018, ADR-0020, ADR-0021).
User export: ZIP file `coffee-diary-YYYYMMDD-HHmm.zip` (local time); automatic backup: one rolling file
`coffee-diary-backup.zip` (ADR-0021) in a "Coffee Diary" folder the app creates inside the folder the user
picks (Android folder option, iOS; ADR-0036), or in a "Coffee Diary" folder the app creates in My Drive
(Android Google Drive option, Drive API; ADR-0037). On Drive the same folder may also hold one
`coffee-diary-backup (previous).zip`, a server-side copy of the backup made before a confirmed overwrite
(ADR-0053); same format.

```
data.json
photos/<uuid>.jpg      # one per referenced photo whose file exists; stored, not deflated, sorted by name
```

`data.json`:

```json
{"format":"coffee-diary","schemaVersion":24,"exportedAt":"2026-11-29T20:00:00.000Z","appVersion":"0.1.0",
"settings":{...},
"catalogItems":[
{...one row...},
{...one row...}
],
"coffees":[],
...
"ratingFlavorTags":[]
}
```

- Arrays in registry order: `catalogItems, coffees, coffeeOrigins, coffeeOriginItems, coffeeCatalogItems, lots, lotWithdrawals, grinders,
  maintenanceItems, waters, brewMethods, recipes, brews, brewLots, ratings, ratingFlavorTags, syncSources, syncRecords` (parents first = import order). Layout is fixed so diffs and
  round trips are byte-stable: one compact row per line, rows ordered by primary key (link tables by both
  columns), one consistent snapshot (one transaction).
- Rows are drift's generated `toJson`/`fromJson` with `exportSerializer` (ADR-0010): field names are the
  camelCase column getters, enums by name, durations in ms. Date-times are written as ISO-8601 **UTC**
  whatever zone the value was read in; date-only columns (`lots.roastDate`, `purchaseDate`, `openedDate`) as UTC midnight.
- Field lists per milestone: M2 `catalogItems` (built-ins included), `coffees`, `coffeeCatalogItems`,
  `lots`, `brews` ([m2](specs/m2-stock.md#27-export-implications-adr-0010)); M3 `grinders`, `brewMethods`
  (built-ins included; `fields` = JSON array of `BrewField` names in enum order), `recipes`
  ([m3](specs/m3-equipment.md#26-export-adr-0010)); M4 completes `brews` (`pourMarksMs` = JSON array of
  ints, ADR-0013, replaced in v13 by `pours`; [m4](specs/m4-brew.md#28-export-adr-0010)); M5 `ratings` (key `brewId`) and
  `ratingFlavorTags`, reminders not exported ([m5](specs/m5-rating.md#28-export-adr-0010)).
- `settings` is `AppSettings.toJson()` (flat; unknown/missing keys fall back to defaults on import). It
  includes the Stock tab's sort and filters and the sort of the bags inside a coffee (`stock*` keys,
  `StockView`; `stockBagSort` / `stockBagDescending` default to roast date ascending, the use order, for
  older backups), so they travel with a backup.
  Device-local backup state is not exported (ADR-0021), including the `paused` flag of a local reset
  (ADR-0041).
- `photoPath` is relative (`photos/<uuid>.jpg`) in the DB and in the export. A ZIP carries `photos/<name>`
  entries (after `data.json`) for every photo column value whose file exists; a missing file is exported as
  `photoPath: null`. A bare `data.json` carries no photos: on replace its photo paths import as `null`; on merge
  a row the file wins keeps the device row's photo paths (new rows get `null`), so a merge never drops a device
  photo. On import a ZIP photo must match the name
  whitelist (`invalidData`), exist (`brokenReference`), be ≤ `maxPhotoBytes` (`tooLarge`) and start with
  JPEG/PNG magic bytes (`invalidData`); photos are staged in `<documents>/photos/.staging-<epochMs>/` before
  the transaction and moved into place after the commit (an existing same-name file is kept). M7 fields:
  `coffees.photoPath` ([m7 §2.4](specs/m7-photo-ocr.md));
  `exportSteps[5]` is identity. CSV has no photo column.
- M8 adds no field and no array (index `brews_brewed_at` only; `exportSteps[6]` is identity, fixture
  `v6.json`).
- F1 adds grinder scales (`grinders.clickMin`, `clickMax`, `clickStep`, `rpmMin`, `rpmMax`) and
  `grindClicks`, `grindRpm` on `brews` and `recipes` (`exportSteps[7]` identity: null in v7; fixture `v7.json`).
  Import runs `checkGrinderScales` and `checkBrewValues` on them (`invalidData`). Price per kg is not exported.
- v9 adds `sortOrder` to `grinders` and `brewMethods` (`exportSteps[8]` gives v8 rows their default order;
  fixture `v8.json`; ADR-0038).
- v10 (R4) adds the `waters` array (after `grinders`; `kind` by name, the ten value columns as numbers or null) and
  `brews.waterId` (`exportSteps[9]` identity: a v9 file has neither; fixture `v9.json`; ADR-0039). Import runs
  `checkWater` (name + `checkWaterValues`, `invalidData`); `brews.waterId` must resolve inside the file. Hardness
  and alkalinity are not exported (derived).
- v11 (R5) adds `waters.conductivityUsCm` (`exportSteps[10]` identity: null in v10; fixture `v10.json`; ADR-0040).
  Preset waters were ordinary rows in the `waters` array (until v14). The TDS meter estimate and the coffee
  judgement are not exported.
- v12 adds `coffees.altitudeMinM` / `altitudeMaxM` (`exportSteps[11]` identity: null in v11; fixture `v11.json`;
  ADR-0042). Import runs `checkAltitude` (`invalidData`).
- v13 (R8, 2026-12-02) replaces `brews.pourMarksMs` with `pours` (`[{"startMs": int, "endMs": int|null}]`,
  sorted by start) and adds `brews.bloomPourEndMs`. `exportSteps[12]` turns each old mark into a pour starting
  there with `endMs: null` and sets `bloomPourEndMs: null` (fixture `v12.json`; ADR-0044). Import runs
  `checkBrewTiming` (`invalidData`).
- v14 (R8) adds `syncSources` and `syncRecords` (ADR-0043). `exportSteps[13]` drops from a v11–v13 file the legacy
  preset waters that are untouched and used by no brew of the file (mirrors the DB step, so a merge cannot bring
  them back; fixture `v13.json`). A **replace** of a pre-v14 file seeds the default source afterwards; a merge
  never adds sources. Import checks: `checkSyncSource` (name, normalized HTTPS URL), `checkSyncRecord` (target
  known, id shape, baseline iff linked); a linked record's local row is not checked (a missing row = deleted).
- v15 adds `syncSources[].removed` (ADR-0043 amendment 2026-12-03); `exportSteps[14]` sets it `false` on every
  source of a v14 file (fixture `v14.json`).
- v16 (R10, ADR-0047) adds `brews.bloomPourGrams`, `grams` inside `brews.pours` items (left out when none),
  `recipes.bloomPourGrams` and `recipes.pourGrams` (array of numbers or null). `exportSteps[15]` adds `beverage` to
  the `fields` of the built-in methods that had no yield by default (all but espresso; stamps unchanged), mirroring
  the DB step (which also bumps `updatedAt`); the new keys are absent (none) in v15 (fixture `v15.json`). Import runs
  `checkBrewTiming` (grams) and `checkRecipe` (`checkPourPlan`). The `recipes` sync target is record schema 2 with
  `bloomPourGrams` and `pourGrams` (`data/README.md`).
- v18 (R15, ADR-0052) adds `coffees.labelColor` (string or null). `exportSteps[17]` is identity (absent = null;
  fixture `v17.json`). Import check: null or 1–32 characters. CSV unchanged.
- v19 (R17, ADR-0054) adds the `lotWithdrawals` array after `lots` (`id, createdAt, updatedAt, lotId, grams,
  removedAt, reason`). `exportSteps[18]` is identity (a v18 file has none; fixture `v18.json`). Import: `reason`
  normalized (trimmed, blank → null), `checkLotWithdrawal` (`invalidData`), `lotId` must resolve in the file; merge by
  id like every entity. CSV unchanged; not a sync target.
- v20 (R18, ADR-0055) adds `lots.openedDate` (date-only like `roastDate`/`purchaseDate`, in `dateOnlyColumns`; string
  or null). `exportSteps[19]` is identity (absent = null; fixture `v19.json`). No new check; CSV, sync and coffee links
  unchanged.
- v21 (R19, ADR-0058, ADR-0057) adds `coffees.favorite` (bool), `brews.tdsPercent` (number or null, after
  `beverageGrams`), `grinders.burrType` (string or null) and `burrSizeMm` (int or null, after `rpmMax`), and the
  `maintenanceItems` array after `grinders` (`id, createdAt, updatedAt, name, grinderId, intervalDays,
  intervalGrams, lastDoneAt`; `lastDoneAt` is an instant, not date-only; `name` normalized by trim;
  `exportReferences` `grinderId → grinders`). `exportSteps[20]` (`_v20To21`) sets `favorite: false` on every coffee
  row that lacks it (drift `fromJson` needs the key; mirrors the DB default); TDS and burrs absent = null,
  `maintenanceItems` absent = none (fixture `v20.json`). Import checks (`invalidData`): `checkTds` in `checkBrew`,
  `checkGrinderBurrs` in `checkGrinder`, `checkMaintenanceItemRow`. Merge is the generic upsert (star, "Done today"
  and edits bump `updatedAt`). Settings gain `guideVoice` and `stockFavoritesOnly` (new keys, defaults on import).
  The `grinders` sync target is record schema 2 (`burrType`, `burrSizeMm`; schema 1 records read as null) and lists
  `maintenanceItems.grinderId` as a use. Not exported (derived): extraction yield, grams ground, due state, grind
  hints, year review. Coffee links unchanged (favourite does not travel).
- v22 (R20, ADR-0059) moves a brew's bag to the `brewLots` link array right after `brews` (`brewId, lotId, grams,
  position`, rows by `(brewId, lotId)`; parent `brews`, so merge replaces a brew's parts only when the file's brew
  wins) and removes `brews.lotId`. `exportSteps[21]` (`_v21To22`) turns each brew's `lotId` into one row (grams =
  `doseGrams`, position 0) and drops the key (fixture `v21.json`). Import: `checkBrewLotRow`, `_checkBlends`
  (`checkBlend` per brew: positions 0..n-1, ≤ 5 parts, one part = dose, 2+ = Σ = dose; `invalidData`), references
  `brewId → brews`, `lotId → lots`; `_checkLinks` applies catalog-kind rules only to catalog links.
  The same v22 (ADR-0060) adds `coffeeOrigins` (`id, coffeeId, position, percent, region, altitudeMinM,
  altitudeMaxM`) and `coffeeOriginItems` (`originId, itemId`) right after `coffees`, both registry links (origin items
  follow their origin, which follows its coffee: the merge records a link table's inserted keys as winners), and
  removes `region`, `altitudeMinM`, `altitudeMaxM` from coffees. `exportSteps[21]` makes one origin
  `<coffeeId>:origin` per coffee with origin data and moves its origin/process/variety links (no species). Link kinds:
  `ExportLink.onlyKinds` (`coffeeCatalogItems`: roast level, flavor; `coffeeOriginItems`: species, origin, process,
  variety); `_checkCoffeeOrigins` (positions, ≤ 5, `checkOriginPercents`). Catalog sync targets gain `species` and the
  use `coffeeOriginItems.itemId`. Coffee links (v1) carry the first origin only.
- v23 (R22, ADR-0061) adds `brewMethods.brewStyle` (after `ratioBasis`) and `brews.quickTaste` (after
  `tdsPercent`), strings or null; no new array. `exportSteps[22]` (`_v22To23`) sets the default style on built-in
  method rows that lack the key (mirrors the DB step); `quickTaste` absent = null (fixture `v22.json`). Import checks
  (`invalidData`): both null or 1–32 chars; blank → null. Merge: generic upsert. The `methods` sync target is record
  schema 2 (`brewStyle`; schema 1 reads as null). CSV: `quickTaste` ("How was it" / "Com'era", localized choice)
  right before `overall`. Not exported (derived): suggestions, time/strength targets, taste readings, grind slopes.
- v24 (R24, ADR-0063) adds `grinders.clickMicrons` (number or null), `clicksPerNumber` and `clicksPerTurn` (int or
  null) and `dialReversed` (bool) after `burrSizeMm`. `exportSteps[23]` sets `dialReversed: false` on every grinder
  (the calibration is absent = null; fixture `v23.json`). Import check
  (`invalidData`): `checkGrinderCalibration` in `checkGrinder`. Merge: generic upsert; CSV unchanged. The `grinders`
  sync target is record schema 3 (schema 1 and 2 records read the calibration as null and `dialReversed` as false).
- v17 (R12, ADR-0049) replaces `recipes.bloomPourGrams` + `recipes.pourGrams` with `recipes.steps` (array of
  `{kind, startMs?, endMs?, grams?, text?}`, null keys left out, or null). `exportSteps[16]` converts each recipe
  row and each `syncRecords` baseline of target `recipes` with `upgradeLegacyRecipeJson` (the DB step does the same;
  `updatedAt` unchanged; fixture `v16.json`). Import runs `checkRecipe` (`checkRecipePlan`). The `recipes` sync
  target is record schema 3 (`steps`); records of schema ≤ 2 datasets are upgraded by the same function. CSV
  unchanged.
- `schemaVersion` always equals the DB `schemaVersion` (ADR-0010). Import accepts a `.zip` backup or a bare
  `data.json`; older versions are migrated forward by `exportSteps`, newer ones are refused ("update the app").
- Import normalization: zone-less date-times are read as **UTC** (a hand-written `2026-02-21` is that day on
  every phone); blank optional text → null; method `fields` gain the always-on fields; settings go through
  `normalizeSettings`.
- Import modes: **replace** (wipe + load, applies the file's settings) and **merge** (upsert by key, newer
  `updatedAt` wins, keeps the device's settings; link rows follow their parent). Before every import a
  safety copy `<app-support>/safety/before-import.zip` is kept for Undo (replaced only when the import
  succeeds). Undo swaps: it snapshots the current data first, so an undo can be undone.
- CSV export `coffee-diary-brews-YYYYMMDD-HHmm.csv`: one row per brew; columns in
  [specs/m6-export.md](specs/m6-export.md#211-csv--csvdart-brews_csvdart-adr-0018), plus (F1) `grindClicks`
  (numeric, up to 2 decimals) and `grindRpm` (numeric) right after `grindSetting`, plus (R4) `brewWater` (the
  water's name) right after `grindRpm`, plus (v12) `altitudeMin` / `altitudeMax` (numeric, metres) right after
  `variety`. v13: `bloomPourEnd` (s) before `bloomEnd`; `pours` is text `0:45–1:05; 1:15–1:40` (a pour with an
  unknown end shows its start only); derived `drawdown` (s) after it. v16: `bloomPourGrams` ("Blooming water (g)")
  after `bloomPourEnd`; a pour with grams reads `0:45–1:05 · 100 g`; the yield header is "Coffee in cup (g)".
  v21: `tdsPercent` ("TDS (%)", 2 decimals) and the derived `extractionYield` ("Extraction yield (%)" /
  "Estrazione (%)", 1 decimal, `brewEntryExtraction`) right after the yield column, before `ratio`. No favourite
  or burr column. v22 (blends): `coffee`, `roaster`, `roastDate` list each part joined `; ` in position order; new
  `coffeeGrams` ("Coffee grams (g)" / "Grammi per caffè (g)") after `roaster`; catalog columns = the union of the
  coffees' (and their origins') values; new `species` after `origin`; `altitudeMin`/`Max` = lowest min / highest max
  over the origins.
- Every backup ZIP (export, automatic backup build, import snapshot) is assembled as `<name>.part` (the
  snapshot as `before-import.zip.new`) and renamed into place when complete: never a half-written ZIP under
  the final name.
- A round-trip test (export → import → export, byte-identical `data.json`) is mandatory.

## Offline policy
Nothing requires network. No analytics, no crash reporting SDKs, no remote fonts
(fonts are bundled). The origins map uses a bundled
Natural Earth 1:110m asset (public domain, Equal Earth, ~18 KB) built by `tool/world_map` (ADR-0027).
OCR runs on the device (bundled ML Kit on Android, Vision on iOS; works in airplane mode and without Google
Play services). ML Kit telemetry is blocked by a Network Security Config pin (ADR-0037, gate 1b).
Reminders (rating and maintenance) are local notifications scheduled on the device; no push service.
The voice coach (ADR-0056) speaks only with voices installed on the phone: Android voices that need the network
or whose data is not installed count as missing; nothing is downloaded or sent.
Nothing requires network. Two optional online features: the Google Drive backup (ADR-0037): network only
when the user picks it, for its uploads and for the user's restore actions (list versions, download, keep the
"(previous)" copy; ADR-0053); no token stored; and the dataset sync (ADR-0043): network only
while a sync the user started runs, public files only, nothing about the user sent. Only `drive_backup.dart`
and `core/sync/https_fetcher.dart` open connections (guard test `test/core/network_guard_test.dart`, which also
asserts no ATS exception in `Info.plist`). Dart's `HttpClient` ignores the Network Security Config, so HTTPS is
enforced in Dart; the NSC `base-config` (no cleartext, system CAs only) covers the Java stack and is checked by
gate 1b. Offline, the Drive backup waits ("Waiting for internet") and retries on the next trigger; a sync
says "No internet connection" and changes nothing. The release build has `INTERNET` for these two; ML Kit telemetry is blocked by a Network
Security Config pin (gate 1b). Every other backup location uses the OS file pickers (ADR-0021, ADR-0036).
Timer cues add only `VIBRATE` (normal permission, ADR-0034).
Coffee links (ADR-0050) need no network in the app: App Links are verified by the OS, the data sit in the URL
fragment, import is local. The only server part is the static page `speed224.dev/coffee-diary/c/` for people without
the app; it receives no coffee data (fragments are never sent) and makes no external request.
