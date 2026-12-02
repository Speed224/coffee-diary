# M1 — App shell (spec)

Owner: **Arturo** · F1 · Branch `feat/m1-app-shell` · ADR-0002, ADR-0007.

Goal: the app starts from a drift DB and applies persisted settings (theme, language, handedness).
It shows a 3-tab shell (Diary, Stock, Settings) with a handed "New brew" action, and all settings are
editable. Everything below is reused by later milestones: extend it, never fork it.

## 1. Dependencies (`flutter pub add <names>`; let pub resolve versions)

| Package | Kind | Why |
|---|---|---|
| `flutter_localizations` (`--sdk=flutter`) | dep | Imported by gen-l10n output only. Never import it in our code. |
| `intl` | dep | Required by gen-l10n; plurals, number/date formatting. |
| `flutter_riverpod` | dep | State + DI without codegen. |
| `go_router` | dep | `StatefulShellRoute` tabs; deep links later (notification → rating). |
| `drift` | dep | Typed SQLite, streams, migrations (ADR-0002). |
| `drift_flutter` | dep | `driftDatabase(name:)`; brings `sqlite3` 3.x (bundled SQLite via build hooks) + `path_provider`. |
| `drift_dev`, `build_runner` | dev | Codegen + schema snapshots. |

Not added (ADR-0007): `sqlite3_flutter_libs` (EOL), direct `path_provider`, `shared_preferences`,
`uuid` (M2), `riverpod_generator`/`riverpod_lint`.

## 2. Config

- `pubspec.yaml` → `flutter: generate: true`.
- `l10n.yaml`: `arb-dir: lib/core/l10n`, `template-arb-file: app_en.arb`,
  `output-dir: lib/core/l10n/generated`, `output-localization-file: app_localizations.dart`,
  `output-class: AppLocalizations`, `preferred-supported-locales: [en]`, `nullable-getter: false`,
  `required-resource-attributes: true`.
- `build.yaml`:
  ```yaml
  targets:
    $default:
      builders:
        drift_dev:
          options:
            databases: { app_database: lib/core/db/app_database.dart }
            schema_dir: drift_schemas/
            test_dir: test/drift/
            store_date_time_values_as_text: true
  ```
- `.github/workflows/ci.yml`: replace the codegen comment. Format runs before codegen because
  generated files are not committed.
  ```yaml
      - run: flutter pub get --enforce-lockfile
      - run: dart format --output=none --set-exit-if-changed .
      - run: flutter gen-l10n
      - run: dart run build_runner build
      - run: flutter analyze
      - run: flutter test
  ```
- Committed: `drift_schemas/**` (and from v2 on, `lib/core/db/app_database.steps.dart` + `test/drift/**`
  from `make-migrations`). Git-ignored (already): `*.g.dart`, `lib/core/l10n/generated/`.

## 3. Design

### 3.1 Database — `lib/core/db/`
- `tables/settings_table.dart`: `@DataClassName('SettingRow') class SettingsTable extends Table`,
  `tableName => 'settings'`, `key TEXT` PK, `value TEXT` (JSON). Only table without id/timestamps.
- `app_database.dart`: `@DriftDatabase(tables: [SettingsTable]) class AppDatabase`:
  `AppDatabase(super.executor)`; `factory AppDatabase.open()` → `driftDatabase(name: 'coffee_diary')`;
  `factory AppDatabase.inMemory()` → `DatabaseConnection(NativeDatabase.memory(),
  closeStreamsSynchronously: true)`. `schemaVersion => 1`; `migration`: `onCreate: m.createAll()`,
  `beforeOpen: PRAGMA foreign_keys = ON`. From v2: `onUpgrade: stepByStep(...)` (generated steps).
  Run `dart run drift_dev make-migrations` once now and commit the v1 snapshot.
- `database_provider.dart`: `appDatabaseProvider = Provider<AppDatabase>` (`open()`,
  `ref.onDispose(db.close)`); tests override with `inMemory()`.

### 3.2 Settings — `lib/core/settings/`
- `app_settings.dart`: `enum Handedness { left, center, right }`, immutable `AppSettings`:

  | Field = JSON key | Type | Default | Used in |
  |---|---|---|---|
  | `themeMode` | `ThemeMode` | `system` | M1 |
  | `locale` | `Locale?` (language code, `null` = system) | `null` | M1 |
  | `handedness` | `Handedness` | `right` | M1 |
  | `lowStockDefaultGrams` | `int` 0–5000 | `50` | M2 |
  | `ratingReminderMinutes` | `int` 1–60 (R8; old 0 = off becomes `notifications` false + 15, above 60 clamps) | `15` | M5 |
| `notifications` | `bool` (master switch; off = `activeReminderMinutes` 0) | `true` | owner feedback 5 |
  | `timerHaptics`, `timerSound`, `timerKeepAwake` | `bool` | `true` | M4 |
  | `stockView` → flat keys `stockStatus` (`inStock`/`all`/`archived`), `stockOriginId`, `stockRoaster`, `stockProcessId`, `stockRoastLevelId` (`String?`), `stockLowStockOnly`, `stockDescending` (`bool`), `stockSort` (`name`/`roaster`/`purchaseDate`/`roastDate`/`gramsLeft`), `stockBagSort` (`roastDate`/`purchaseDate`/`gramsLeft`/`pricePerKg`), `stockBagDescending` (`bool`) | `StockView` | in stock, by roaster, ascending | owner feedback 3 |

  `const AppSettings({...defaults})`, `copyWith`, `==`/`hashCode`, `Map<String, Object?> toJson()`
  (enums `.name`, locale `'it'`/`null`), `factory AppSettings.fromJson(Map<String, Object?>)`.
  **`fromJson` never throws**: a missing, unknown, wrong-type or out-of-range value falls back to the
  default, so old exports and corrupt rows still load. The presets are data:
  `lowStockGramsPresets = [25, 50, 100, 150, 200, 250]`,
  a `StepSliderField` (slider and ± buttons, "{n} min") over 1–60 whole minutes (R8).
- `settings_repository.dart`: `SettingsRepository(AppDatabase)`. `Future<AppSettings> load()`
  decodes every row (bad JSON skips that key) and then calls `fromJson`. `Future<void> save(AppSettings)`
  upserts one row per `toJson()` key in one batch.
- `settings_providers.dart`: `settingsRepositoryProvider`. `initialSettingsProvider`
  (`Provider<AppSettings>` that throws `UnimplementedError`, overridden in `main`/tests, so the first
  frame has the right theme). `settingsProvider = NotifierProvider<SettingsController, AppSettings>`:
  `build()` reads the initial settings, and `Future<void> change(AppSettings Function(AppSettings) edit)`
  applies `edit` to the current state, sets `state` immediately, then saves (so overlapping changes
  compose; review fix 2026-11-29). Locales not in `AppLocalizations.supportedLocales` are normalized
  to `null` (system) in `build()` and `change()` (M6 import reuses `change((_) => imported)`). `handednessProvider` is a
  `select` on `settingsProvider`.
- `lib/main.dart`: `ensureInitialized` → `AppDatabase.open()` → `await SettingsRepository(db).load()`
  → `runApp(ProviderScope(overrides: [appDatabaseProvider.overrideWithValue(db),
  initialSettingsProvider.overrideWithValue(settings)], child: const CoffeeDiaryApp()))`.

### 3.3 Theme + tokens — `lib/core/ui/`
- `tokens.dart`: `abstract final class Spacing { xs 4, s 8, m 16, l 24, xl 32 }`,
  `Radii { field 12, card 16 }`, `Sizes { minTouch 48, timerHeight 72, timerMinWidth 160 }`.
- `theme.dart`: `abstract final class AppTheme { static ThemeData light(); static ThemeData dark(); }`.
  Both call ONE private `_build(ColorScheme, AppColors)`, so there is no light/dark copy. Each scheme is
  `ColorScheme.fromSeed(seedColor: primary, brightness)` (only to fill unlisted roles), then
  `copyWith` sets **every** DESIGN.md role. Hex constants exist only in this file.
  `ThemeExtension<AppColors>` holds `tertiaryOutline`.
- Component themes:
  - Every button variant and the FAB use `StadiumBorder`.
  - Chips: stadium, `outline` side.
  - Cards: radius 16, `surfaceContainer`, elevation 0.
  - Sheets: 16 dp top radius, `surfaceContainer`.
  - Inputs: `OutlineInputBorder` radius 12.
  - NavigationBar: selected icon and label `primary`, indicator `primary` at 12 % alpha.
  - Switch and Radio selected states use `secondary`: red is only for the primary action and the
    active nav item.
  - Fonts: platform default in M1.

### 3.4 Handedness kit — `lib/core/ui/handed.dart` (one mechanism)
- `extension HandedLayout on Handedness`: `Alignment get alignment` (`Alignment.centerLeft` /
  `center` / `centerRight`, **physical**: RTL does not mirror a hand) and
  `FloatingActionButtonLocation get fabLocation => HandedFabLocation(alignment.x)`.
- `HandedFabLocation extends StandardFabLocation with FabFloatOffsetY`: x interpolates between the
  left and right float positions (16 dp margin, respects padding) by `(x + 1) / 2`.
- `HandedActionArea extends ConsumerWidget({required Widget child})`: `SafeArea` + `Spacing.m` +
  `Align(alignment: handedness.alignment)`. Used for in-page save, add and timer buttons (M2+).
- Rule (Rita checks): a primary action is either a FAB with
  `floatingActionButtonLocation: ref.watch(handednessProvider).fabLocation` or a child of
  `HandedActionArea`. No other placement code for actions.

### 3.5 Shared widgets — `lib/core/ui/`
- `setting_tile.dart`: **the one settings row**, `SettingTile<T>({required String title,
  IconData? icon, required T value, List<T>? options, required String Function(T) labelOf,
  required ValueChanged<T> onChanged})`. If `T` is `bool`, it is a `SwitchListTile`. Otherwise it is
  a `ListTile` with `labelOf(value)` as subtitle, and tap opens `showChoiceSheet` (an assert requires
  `options`).
- `choice_sheet.dart`: `Future<T?> showChoiceSheet<T>({required BuildContext context,
  required String title, required List<T> options, required T selected,
  required String Function(T) labelOf})`. It is a modal sheet with `RadioGroup<T>` + `RadioListTile<T>`
  (Radio `groupValue` is deprecated). A `selected` value that is not in `options` is inserted in
  sorted order.
- `section_header.dart`: `SectionHeader(String title)`. `empty_state.dart`:
  `EmptyState({required IconData icon, required String title, required String message, Widget? action})`.

### 3.6 l10n — `lib/core/l10n/`
- `app_en.arb` (template; every key has a `@key.description`) and `app_it.arb`. The minimum keys are:
  - Shell and screens: `appTitle`, `languageNativeName` ("English"/"Italiano"),
    `navDiary|Stock|Settings`, `brewNew`, `commonComingSoon`, `diaryEmptyTitle|Message`,
    `stockEmptyTitle|Message`.
  - Settings: `settingsSectionAppearance|Stock|Brewing`, `settingsThemeMode`,
    `settingsThemeSystem|Light|Dark`, `settingsLanguage`, `settingsLanguageSystem`,
    `settingsHandedness`, `settingsHandednessLeft|Center|Right`, `settingsLowStockDefault`,
    `settingsRatingReminder`, `settingsTimerHaptics|Sound|KeepAwake`.
  - Units: `unitGrams` (`{grams} g`, int), `unitMinutes` (`{minutes} min`).
- `l10n.dart` re-exports the generated file and adds
  `extension L10nContext on BuildContext { AppLocalizations get l10n; }`. Code imports only this file.
- **Flutter 3.50 gotcha:** never use `AppLocalizations.localizationsDelegates`. It holds the
  deprecated `flutter_localizations` delegates, so Material strings break outside English. Use
  `[AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates]` (from `material_ui`).
  The generated folder is excluded from analysis, so no `header:` ignore is needed.
- The language picker options are `[null, ...AppLocalizations.supportedLocales]`, with labels from
  `lookupAppLocalizations(locale).languageNativeName`. A new ARB adds a language with no code.

### 3.7 App, router, screens
- `lib/app/app.dart`: `CoffeeDiaryApp extends ConsumerWidget`, `MaterialApp.router`:
  `routerProvider`, `AppTheme.light()/dark()`, `themeMode`/`locale` from `settingsProvider`, the
  delegates above, `supportedLocales`, `onGenerateTitle: (c) => c.l10n.appTitle`. Drop `appName`.
- `lib/app/router.dart`: `abstract final class AppRoutes { diary, stock, settings }` (`/diary` …).
  `routerProvider = Provider<GoRouter>` (`ref.onDispose(dispose)`), `initialLocation: diary`, one
  `StatefulShellRoute.indexedStack` with 3 branches.
- `lib/app/app_shell.dart`: `AppShell(StatefulNavigationShell)` builds its `NavigationBar` from a
  const destination list (icon, selected icon, label getter, `showNewBrew`). On Diary and Stock it
  shows `FloatingActionButton.extended(brewNew)` at `handedness.fabLocation`. In M1 the FAB shows a
  `commonComingSoon` SnackBar (it becomes a route in M4).
- `lib/features/brew/ui/diary_screen.dart` and `lib/features/stock/ui/stock_screen.dart`: an AppBar
  and an `EmptyState`.
- `lib/features/settings/ui/settings_screen.dart`: a `ListView` of `SectionHeader`s and 8
  `SettingTile`s:
  - Appearance: theme, language, handedness.
  - Stock: low-stock grams.
  - Brewing: reminder minutes, haptics, sound, keep-awake.

  Each `onChanged` calls `ref.read(settingsProvider.notifier).change(...)`.

## 4. Export implications
`data.json.settings` = `AppSettings.toJson()`, a flat object with the keys above. A new setting is a
new key with a default. It needs no DB migration, but this table and ARCHITECTURE change in the same
PR. Settings have no `updatedAt`. M6 proposal: **replace** applies the imported settings; **merge**
keeps the device's settings.

## 5. Tasks (order S1 → D1 → S2; Tommaso's unit tests can start after S1)

**S1 — Sergio: DB + settings core.** Covers §1, §2 (except `l10n.yaml`), §3.1, and §3.2 without
`main.dart`. AC:
- `dart run build_runner build` is clean.
- The v1 schema snapshot is committed.
- `AppSettings` imports nothing UI-related except `ThemeMode`.

**D1 — Dario: theme, tokens, handedness kit, shared widgets, l10n.** Covers `l10n.yaml`, ARB EN+IT
and §3.3–3.6. AC:
- No hex values or magic spacing outside `theme.dart`/`tokens.dart`.
- Dark mode is checked for every widget.
- `SettingTile`/`showChoiceSheet` contain no setting-specific code.

**S2 — Sergio: app wiring.** Covers `main.dart` and §3.7. AC:
- A cold start shows the persisted theme with no flash.
- Changes to theme, language or handedness apply at once and survive a restart.
- Diary and Stock show their empty states, and there is no FAB on Settings.
- No hard-coded strings.
- No `package:flutter/material.dart` or `flutter_localizations` imports in `lib/`.

**T1 — Tommaso: tests.** `test/helpers/pump_app.dart` pumps `CoffeeDiaryApp` with an in-memory DB and
the given `AppSettings`, and returns the DB. Tests:
- `test/core/settings/app_settings_test.dart`: defaults; `toJson`→`fromJson` round-trip;
  missing, unknown, wrong-type and out-of-range keys fall back to defaults.
- `test/core/settings/settings_repository_test.dart`: an empty DB gives defaults; save→load is equal;
  a corrupt row falls back to its default.
- `test/core/db/app_database_test.dart`: `schemaVersion` 1 and the `settings` table exists. It must pass
  on ubuntu CI with no apt packages.
- `test/core/ui/handed_test.dart`: x-positions of the `HandedActionArea` child and of the FAB for all
  3 modes, also under `TextDirection.rtl` (they stay physical).
- `test/core/ui/setting_tile_test.dart`: bool toggles; a choice sheet returns the tapped option; an
  off-preset value is listed.
- `test/core/l10n/arb_keys_test.dart`: EN and IT have the same non-`@` keys.
- `test/app/app_shell_test.dart` (replaces `app_test.dart`):
  - Tabs navigate and the empty states show.
  - In IT, the app strings *and* the Material strings are Italian
    (`MaterialLocalizations.cancelButtonLabel` ≠ "Cancel").
  - A changed setting persists to the DB.
  - The FAB follows handedness.

## 6. Definition of done
- CI is green with the new steps.
- EN and IT are complete.
- ARCHITECTURE and CHANGELOG are updated.
- Rita's checklist passes.
- No dependency outside §1.
