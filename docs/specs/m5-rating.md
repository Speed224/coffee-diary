# M5 — Rating, flavor tags and "How was the coffee?" reminder (spec)

Owner: **Arturo** · F5 (+ F1 reminder delay, F4 reminder) · Branch `feat/m5-rating` (off `main` after M4 is
merged) · ADR-0008 (catalog), ADR-0010 (row JSON), ADR-0012 (entity scaffold), ADR-0013 (brew row),
**ADR-0015** (ratings table, flavor links), **ADR-0016** (flavor wheel as catalog config),
**ADR-0017** (reminder: own notification channel + reactive service).

Assumes M4 landed as in [m4-brew.md](m4-brew.md), especially §9: `ratings.brewId` cascades from brews,
`/brews/:brewId` exists, and the brew detail's handed FAB becomes "Rate".

Goal: the user rates a brew in a few thumb taps — overall 1–10, optional taste attributes, flavor tags from
the SCA wheel (or their own), notes. N minutes after logging a brew the app asks "How was the coffee?"
(system notification in the background, in-app prompt in the foreground); tapping opens the rating.
Everything is offline and exportable.

## 0. Product decisions (owner delegated until the first final version)
Each item is a **Coordinator decision — validate at final test**.

| # | Decision |
|---|---|
| R1 | **Rating has its own screen** (`/brews/:brewId/rate`), opened from the brew detail FAB, the diary row star, the notification and the in-app prompt. It is not part of the brew form. |
| R2 | **Overall 1–10 is required** to save a rating; whole numbers only. Attributes, tags and notes are optional. |
| R3 | **Score input = a 10-segment bar** (numbers 1–10 visible in the segments): tap a segment or slide across; each change gives a selection haptic. 1 is always on the left (no mirroring by handedness: the bar is full width). |
| R4 | **Attributes** (aroma, acidity, body, sweetness, aftertaste) sit in a collapsed "Taste details" section, open when the rating already has any. Tapping the selected segment again clears an attribute. |
| R5 | **Flavor tags use the same list as coffee flavor notes** (one list), grouped by wheel category in the picker, searchable, custom tags created on the spot (they appear under "Added by you"). |
| R6 | **Built-in flavors = the SCA wheel vocabulary** (3 tiers; inner terms like "Fruity", "Berry" are selectable), keeping all M2 terms; laboratory terms (acetic/butyric/isovaleric/citric/malic acid, sour aromatics) left out. Flavor lists follow wheel order, no longer A–Z. |
| R7 | **Rating notes are separate from brew notes** (taste vs. process). |
| R8 | **Diary:** a rated row shows its overall score as a chip (`8/10`) on the trailing side; an unrated row shows a star "Rate" button there instead. |
| R9 | **Brew detail:** handed FAB "Rate" (unrated) / "Edit rating" (rated). App-bar menu: Edit brew, Remove rating (rated only, confirm), Delete. A "Rating" section shows score, attributes, tags and notes, or "Not rated yet". |
| R10 | **Reminder time = brew saved + delay** (setting, default 15 min, 0 = off). Only brews created with the reminder on, and only before they are rated. Editing a brew does not move the time (texts are refreshed). |
| R11 | **App in the foreground at that time → in-app prompt** (SnackBar "How was Ethiopia Guji?" + "Rate"), no system banner. App in the background → system notification "How was the coffee?" / "Ethiopia Guji · V60"; tap opens the rating screen (back returns to where the app was, or the Diary). |
| R12 | **Notification permission** is requested (system prompt, no pre-prompt) when a new brew is saved with the reminder on, and when the delay is switched from Off to a value. The OS caps repeats (Android twice, iOS once). If notifications are off, Settings shows a "Notifications are off" row that asks again or opens system settings; the in-app prompt still works. |
| R13 | **Changing the delay** applies to brews still waiting (same rule as R10); setting it to Off cancels pending reminders. |
| R14 | **Rating, opening the rating screen, or deleting the brew cancels its reminder.** A missed reminder is never re-sent after its time. |
| R15 | **Android timing is inexact** (may arrive a few minutes late in battery saving); reminders pending during a reboot come back when the app is next opened. |
| R16 | No half points, no per-method attributes, no reminder for imported brews (their save time is in the past). |

## 1. Dependencies and permissions
- **No new Dart dependency** (ADR-0017). Native code: Kotlin + Swift on platform APIs only.
- Android manifest: `<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>` and
  `<receiver android:name=".ReminderReceiver" android:exported="false"/>`. **No** `SCHEDULE_EXACT_ALARM`,
  `USE_EXACT_ALARM`, `RECEIVE_BOOT_COMPLETED` or `VIBRATE`.
- iOS: no Info.plist change (local notifications need no usage string).

## 2. Data — schema v5

### 2.1 Tables — `lib/core/db/tables/` (ADR-0015)
- `ratings_table.dart` — `@DataClassName('Rating') class Ratings extends Table` (no `EntityColumns`: no `id`):

  | Column | Type | Notes |
  |---|---|---|
  | `brewId` | text | **PK**, → brews **CASCADE** |
  | `overall` | int | 1–10 |
  | `aroma`, `acidity`, `body`, `sweetness`, `aftertaste` | int? | 1–10 |
  | `notes` | text? | trimmed, blank → null |
  | `createdAt`, `updatedAt` | dateTime | declared here with the same doc comments as `EntityColumns` (do not refactor the mixin: column order would change every snapshot) |

- `rating_flavor_tags_table.dart` — `RatingFlavorTags`, `@TableIndex(name: 'rating_flavor_tags_item', columns: {#itemId})`:
  `brewId` → ratings(`brewId`) **CASCADE**, `itemId` → catalog_items **RESTRICT**, PK `{brewId, itemId}`
  (same shape as `CoffeeCatalogItems`).

### 2.2 Rating domain — `lib/core/rating/` (pure Dart, Sergio)
`rating.dart`:
```dart
enum RatingAttribute { aroma, acidity, body, sweetness, aftertaste } // UI order; ARB select ratingAttribute
const int minScore = 1;
const int maxScore = 10;
class RatingDraft {
  const RatingDraft({required this.overall, this.scores = const {}, this.flavorIds = const [], this.notes});
  final int overall;
  final Map<RatingAttribute, int> scores; // absent key = not rated
  final List<String> flavorIds;
  final String? notes;
}
/// The only score rule: overall and every score in 1..10 (RangeError.value), notes trimmed/blank→null,
/// flavorIds de-duplicated (order kept). Returns the normalized draft.
RatingDraft checkRating(RatingDraft d);
```

### 2.3 Repository — `lib/core/rating/ratings_repository.dart`
```dart
class RatingEntry { // a rating with its tags (detail, rating screen, M9 share)
  const RatingEntry({required this.rating, required this.flavors});
  final Rating rating; final List<CatalogItem> flavors; // flavors unsorted: sort with sortCatalog
  Map<RatingAttribute, int> get scores;
  RatingDraft toDraft();
}
class RatingsRepository {
  RatingsRepository(AppDatabase db, {DateTime Function()? now});
  Stream<RatingEntry?> watch(String brewId); // one query: ratings LEFT JOIN tags JOIN catalog_items
  Future<void> save(String brewId, RatingDraft d);
  Future<void> delete(String brewId);        // tags cascade; unrated brew → NotFoundException
}
```
- `RatingEntry` lives here, not in `rating.dart` (S1): `scores`/`toDraft` read the score columns, and the
  attribute ↔ column mapping exists only in this file. `rating.dart` stays free of the database.
- `save`, in one transaction, **before** writing: brew exists (else `NotFoundException`);
  `d = checkRating(d)` (`RangeError`); every flavor id exists (else `NotFoundException`) and has
  `kind == flavor` (else `ArgumentError`). Nothing is written on failure. Then upsert
  (insert with `createdAt = updatedAt = now`, or update keeping `createdAt`, bumping `updatedAt`), delete
  the brew's tag links and insert the new ones.
- `delete` on a brew with no rating throws `NotFoundException` (same as other repositories' missing rows).
- The `RatingAttribute` ↔ column mapping (read and write) exists only in this file.
- Only this repository writes `ratings` and `rating_flavor_tags`.
- Providers `lib/core/rating/rating_providers.dart`: `ratingsRepositoryProvider`,
  `ratingEntryProvider = StreamProvider.family<RatingEntry?, String>`.

### 2.4 Flavor wheel — `lib/core/catalog/catalog_kind.dart` (ADR-0016, Sergio; labels Dario)
- `CatalogKind` gains `final Map<String, String> builtInParents` (child → parent; default `const {}`) and
  `String rootOf(String key)` (walks parents; unknown key → itself).
- `flavor`: `sortByLabel: false`; `builtInKeys` in the depth-first order below; `builtInParents` from the
  indentation. `*` = existing M2 key (never renamed or removed); the rest are new. EN labels in brackets
  where they are not obvious from the key; IT by Dario.

```
fruity
  berry: blackberry* raspberry* blueberry* strawberry* blackcurrant*
  driedFruit: raisin* prune
  otherFruit: coconut cherry* pomegranate pineapple* grape* apple* peach* pear* apricot* plum* mango* passionFruit*
  citrusFruit: grapefruit* orange* lemon* lime* bergamot*
sourFermented [Sour/Fermented]
  sour
  alcoholFermented [Alcohol/Fermented]: winey* whiskey fermented overripe
greenVegetative [Green/Vegetative]
  oliveOil raw underRipe [Under-ripe] peapod fresh darkGreen vegetative hayLike [Hay-like] herbLike [Herb-like] beany
paperyMusty [Papery/Musty]
  stale cardboard papery woody cedar* moldyDamp [Moldy/Damp] mustyDusty [Musty/Dusty] mustyEarthy [Musty/Earthy] animalic meatyBrothy [Meaty/Brothy] phenolic
chemical
  bitter salty medicinal petroleum skunky rubber
roasted
  pipeTobacco tobacco*
  burnt: acrid ashy smoky brownRoast [Brown roast]
  cereal: grain malt
spices
  pungent
  pepper: blackPepper*
  brownSpice: anise nutmeg cinnamon* clove*
nuttyCocoa [Nutty/Cocoa]
  nutty: peanut* hazelnut* almond*
  cocoa*: chocolate* darkChocolate* milkChocolate*
sweet
  brownSugar*: molasses* mapleSyrup caramel* honey*
  vanilla* vanillin overallSweet [Overall sweet] sweetAromatics [Sweet aromatics]
floral
  blackTea* chamomile rose* jasmine* hibiscus*
```
  Lines with `x: a b` mean `a`, `b` are children of `x`; a line of bare keys under a root are children of
  that root. 10 roots, 111 keys (43 kept + 68 new), depth ≤ 3. New keys are seeded on open (no migration).
- `catalog_labels.dart` (Dario): `String? catalogGroupLabel(AppLocalizations l10n, CatalogItem item)` —
  null when `item.kind.builtInParents.isEmpty`; built-in → label of `rootOf(key)`; custom →
  `l10n.catalogCustomGroup`. No flavor-specific branch.

### 2.5 Catalog usage covers ratings — `lib/core/catalog/catalog_repository.dart` (ADR-0012, ADR-0015)
- One private list of link tables (`coffee_catalog_items` → coffees, `rating_flavor_tags` → ratings);
  `watchUsage`, `deleteCustom` and `replace` iterate it — no copied queries.
- `watchUsage(kind)`: count of links across both tables per item (`Map<String, int>`, unchanged type).
- `deleteCustom`: in use when any link exists in either table.
- `replace(id, withId)`: moves/drops links in both tables (insert-or-ignore), deletes the item, bumps
  `updatedAt` of affected coffees **and** ratings.

### 2.6 Brews — `lib/core/brew/` (M4 code)
- `BrewEntry` gains `final Rating? rating`; the private joined query adds `LEFT JOIN ratings`.
- `Stream<List<BrewEntry>> BrewsRepository.watchUnratedSince(DateTime since)`: the same private query
  with `ratings.brewId IS NULL AND brews.createdAt >= since`, `createdAt` ascending.
- Reuse M4's `lib/core/brew/brew_labels.dart` (`brewTitle`, `brewSubtitle`) for the rating screen header
  and the reminder texts — the diary wording in one place; no new label function.
- `lib/core/settings/app_settings.dart`: `const int maxRatingReminderMinutes = 240;` used by `fromJson`
  (replaces the literal) and by the reminder service (`start()` looks back this far). Confirmed in S1.

### 2.7 Database, migration, CI — `lib/core/db/app_database.dart`
- `@DriftDatabase` adds `Ratings`, `RatingFlavorTags`. `schemaVersion => 5`.
- `from4To5: (m, schema) async { create schema.ratings, schema.ratingFlavorTags, schema.ratingFlavorTagsItem }`
  — **v5 `schema` argument only**.
- Run `dart run drift_dev make-migrations`; commit `drift_schema_v5.json`, steps and `test/drift/**`.
  CI drift step unchanged.

### 2.8 Export (ADR-0010)
`data.json.schemaVersion` = **5**. New arrays (drift `toJson(serializer: exportSerializer)`):
- `ratings`: `brewId, overall, aroma, acidity, body, sweetness, aftertaste, notes, createdAt, updatedAt`.
- `ratingFlavorTags`: `brewId, itemId`.
- `catalogItems` now includes the 68 new flavor built-ins. `settings.ratingReminderMinutes` is already
  exported (M1). Nothing about reminders is persisted (they are derived, R10).

## 3. Reminder (ADR-0017)

### 3.1 Dart channel — `lib/core/platform/reminder_scheduler.dart` (Sergio)
```dart
abstract interface class ReminderScheduler {
  Future<void> schedule({required String id, required DateTime at, required String title,
    required String body, required String channelName}); // same id replaces
  Future<void> cancel(String id);   // pending and delivered
  Future<bool> areEnabled();
  Future<bool> request();           // shows the system prompt when the OS allows; true if enabled
  Future<void> openSettings();      // app notification settings
  Future<String?> takeTap();        // brew id of the last tapped notification, then cleared
  Stream<void> get tapped;          // native says "a tap is waiting"
}
class ChannelReminderScheduler implements ReminderScheduler { … } // MethodChannel('coffee_diary/reminders')
final reminderSchedulerProvider = Provider<ReminderScheduler>(…);  // overridable in tests
```
- Methods: `schedule {id, atMs (UTC epoch ms), title, body, channelName}`, `cancel {id}`, `areEnabled`,
  `request`, `openSettings`, `takeTap`; native → Dart: `tapped` (no arguments).
- `PlatformException`/`MissingPluginException` swallowed: `areEnabled`/`request` → false, `takeTap` → null.

### 3.2 Native (Sergio)
- **Android** `android/app/src/main/kotlin/io/github/speed224/coffeediary/`:
  - `ReminderChannel.kt` (registered in `MainActivity.configureFlutterEngine` next to M4's keep-awake):
    - `schedule`: create/update the channel `rating_reminders` (name = `channelName`, `IMPORTANCE_DEFAULT`);
      `AlarmManager.setAndAllowWhileIdle(RTC_WAKEUP, atMs, pi)` where `pi` = `PendingIntent.getBroadcast`
      of an explicit `ReminderReceiver` intent with data `coffeediary://reminder/<id>` (makes it unique per
      id), extras id/title/body/channelName, `FLAG_IMMUTABLE or FLAG_UPDATE_CURRENT`.
    - `cancel`: same intent with `FLAG_NO_CREATE` → `alarmManager.cancel(pi)` + `pi.cancel()`, and
      `NotificationManager.cancel(id /*tag*/, REMINDER_ID)`.
    - `areEnabled`: `NotificationManager.areNotificationsEnabled()` (and the permission on API 33+).
    - `request`: enabled → true; API < 33 → `areEnabled`; else `activity.requestPermissions(
      [POST_NOTIFICATIONS])`, result completed from `MainActivity.onRequestPermissionsResult`
      (a second call while one is pending → false).
    - `openSettings`: `Settings.ACTION_APP_NOTIFICATION_SETTINGS` + `EXTRA_APP_PACKAGE`.
    - Taps: `MainActivity` reads the extra `coffee_diary.reminderBrewId` in `configureFlutterEngine`
      (cold start) and `onNewIntent` (warm), stores it as pending, removes the extra, and invokes
      `tapped`. `takeTap` returns and clears it.
  - `ReminderReceiver.kt`: re-creates the channel, posts `Notification.Builder(ctx, "rating_reminders")`
    (small icon `R.drawable.ic_stat_reminder`, title, body, `CATEGORY_REMINDER`, auto-cancel, content
    intent = `PendingIntent.getActivity` of an explicit `MainActivity` intent with the extra,
    `FLAG_ACTIVITY_SINGLE_TOP`, request code `id.hashCode()`, `FLAG_IMMUTABLE`), tag = id.
    **No data URI on the activity intent** (Flutter deep linking would read it as a route).
  - `res/drawable/ic_stat_reminder.xml`: monochrome vector (Material Symbols "coffee", Apache-2.0).
- **iOS** `ios/Runner/ReminderNotifications.swift` (`NSObject`, `UNUserNotificationCenterDelegate`, shared
  instance): `AppDelegate.didFinishLaunching` sets it as `UNUserNotificationCenter.current().delegate`
  **before** returning (cold-start taps); `didInitializeImplicitFlutterEngine` registers the channel on
  `engineBridge.applicationRegistrar.messenger()`.
  - `schedule`: `UNMutableNotificationContent` (title, body, `userInfo["brewId"]`, default sound),
    `UNTimeIntervalNotificationTrigger(max(1, at − now), repeats: false)`, identifier `rating-<id>`.
  - `cancel`: `removePendingNotificationRequests` + `removeDeliveredNotifications` for the identifier.
  - `areEnabled`: status `.authorized`, `.provisional` or `.ephemeral`. `request`:
    `requestAuthorization([.alert, .sound])`. `openSettings`: `openNotificationSettingsURLString`
    (iOS 16+), else `openSettingsURLString`.
  - `willPresent` → `completionHandler([])` (Dart shows the in-app prompt). `didReceive` → pending =
    `brewId`, invoke `tapped`, call the completion handler.
  - `channelName` is ignored on iOS.

### 3.3 Service — `lib/core/rating/rating_reminders.dart` (pure Dart except `AppLocalizations`, Sergio)
```dart
class RatingReminders {
  RatingReminders({
    required ReminderScheduler scheduler,
    required Stream<List<BrewEntry>> Function(DateTime since) unratedSince, // BrewsRepository.watchUnratedSince
    required bool Function() isForeground,
    DateTime Function()? now,
    Timer Function(Duration, void Function())? startTimer,
  });
  static const Duration promptGrace = Duration(minutes: 1);
  void start();                         // subscribes with since = now − maxRatingReminderMinutes
  void setMinutes(int minutes);         // from settings
  void setL10n(AppLocalizations l10n);  // texts; nothing is scheduled before the first call
  void onResume();
  void markHandled(String brewId);      // rating screen opened: cancel + never reschedule in this process
  Future<void> cancelAll();             // M6 replace-import, before wiping
  Stream<BrewEntry> get prompts;        // in-app prompt requests
  void dispose();
}
final ratingRemindersProvider = Provider<RatingReminders>(…); // wires settings via ref.listen, disposes
```
State: `_scheduled: Map<String, ({DateTime due, String title, String body})>` and `_handled: Set<String>`
(memory only). On every stream emission, `setMinutes`, `setL10n` and timer fire → `_sync()`:
1. `minutes == 0` → `cancel` every scheduled id, clear, stop.
2. For each unrated entry not handled: `due = createdAt + minutes`. If `due > now`: `schedule` when new or
   when due/title/body changed (title `reminderTitle`; body `brewTitle` + ` · methodLabel` when there is a
   bag; channel name `reminderChannelName`).
3. Scheduled ids absent from the emission (rated or deleted) → `cancel`, remove.
4. Scheduled ids with `due ≤ now`: remove **without** cancel (the system notification is delivered); if
   `isForeground()` and `now − due ≤ promptGrace` → add to `prompts` and `cancel` (no double prompt).
5. Re-arm one timer for the earliest `due > now`.
`onResume` runs step 4–5 (items that came due in the background are past the grace → no prompt).

### 3.4 Wiring and permission
- `lib/features/rating/ui/rating_reminder_host.dart`: `RatingReminderHost({required Widget child})`, used
  by `MaterialApp.router(builder: (context, child) => RatingReminderHost(child: child!))` in `app.dart`.
  - `initState`: `start()`; `AppLifecycleListener(onResume: …)` → `reminders.onResume()` and
    `ref.invalidate(notificationsEnabledProvider)`; handles `takeTap()` once and on every `tapped`.
  - `didChangeDependencies`: `setL10n(context.l10n)` (locale change re-texts pending reminders).
  - Tap → `ref.read(routerProvider).push(AppRoutes.brewRate(id))` (no `BuildContext` router lookup: the
    builder sits above the router's inherited widget).
  - `prompts` → `ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: ratingPromptMessage(brewTitle),
    action: SnackBarAction(ratingRate → push brewRate), duration: 10 s))`.
  - `isForeground` = `WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed`.
- `lib/core/rating/rating_providers.dart`: `notificationsEnabledProvider = FutureProvider<bool>` (`areEnabled`).
- **Permission (R12):** `BrewFormScreen` save, after `create` (new brews only) and when
  `activeReminderMinutes > 0` (0 when the Notifications master switch is off, owner feedback 5): `unawaited(scheduler.request())` — not awaited, so pop is not delayed. The
  form schedules nothing: the reactive service does (M4 §9).
  Settings: changing the delay from 0 to > 0 also calls `request()`.

### 3.5 Known limits
- **Reminder state is memory-only.** `_scheduled` and `_handled` are lost on an app restart, so the
  service cannot know a reminder was already delivered or that the rating screen was opened. R14 holds
  within a session; after a restart the only guard is time (step 2 never schedules `due ≤ now`), so a
  brew whose rating screen was opened but left unrated is rescheduled if its `dueAt` is still ahead.
  Persisting reminder state is out of scope (ADR-0017: derived, never stored).
- **Delivered reminders are remembered in memory only** (`_settled`): a brew that is due under the
  current delay is settled at once (also on the first sync after a restart), so raising the delay never
  re-sends it. Only a brew that was not yet due at restart and was delivered by the OS while the app was
  dead could be re-sent if the delay is raised later.
- **In-app prompt and modals.** The host sits above the Navigator, so the in-app SnackBar (10 s) can
  appear behind an open modal sheet's barrier until the sheet closes. Accepted for M5 (coordinator
  decision); a navigator-observer deferral is a possible later improvement.

## 4. UI

### 4.1 Kit — `lib/core/ui/` (Dario)
- `score_bar.dart`:
  - `ScoreBar({required int? value, ValueChanged<int?>? onChanged, bool clearable = false, double height = Sizes.minTouch, required String semanticLabel})`.
    10 equal segments (gap `Spacing.xs`, first/last ends rounded), the number in each (`labelSmall`);
    segments ≤ value filled with `secondary` (text `onSecondary`), others `surfaceContainerHighest`.
    `onTapUp` sets the segment; horizontal drag sweeps (clamped 1–10); every change →
    `HapticFeedback.selectionClick()`; with `clearable`, tapping the selected segment → `null`.
    `onChanged == null` = read-only (no gestures). Semantics: `slider`, value, increase/decrease
    actions, hint `ratingTapToClear` when clearable.
  - `ScoreField({required String label, required int? value, required ValueChanged<int?> onChanged, bool clearable = false, String? Function(int?)? validator, bool large = false})`:
    a `FormField<int>` — label row (label left, value `ratingScoreOutOf` or `–` right; `large` → value in
    `headlineMedium` tabular figures, bar height `Sizes.scoreBarLarge` = 56 dp) + `ScoreBar` + error text.
    Keeps the `FormField` in sync when `value` changes from outside.
- `choice_sheet.dart`: optional `String? Function(T)? groupOf` on the private sheet, exposed by
  `showChoiceSheet`, `showPickSheet` and `showMultiChoiceSheet`. Options keep the caller's order; a
  `SectionHeader` is inserted whenever the group changes; while searching, only groups with matches show
  their header. Null group = no header.
- `entity_list_page.dart`: `EntityRow.trailing` (`Widget?`), shown before the menu button.
- `lib/core/catalog/catalog_chips.dart` (second use → extract): `CatalogChips({required List<CatalogItem> items})`
  = the `Wrap` of positive `StatusChip`s now in `coffee_header.dart`, items in `sortCatalog` order.
  `coffee_header.dart` uses it.
- `catalog_field.dart`: passes `groupOf: catalogGroupLabel` when `kind.builtInParents.isNotEmpty`.

### 4.2 Rating screen — `lib/features/rating/ui/rating_screen.dart` (Sergio)
`RatingScreen({required String brewId})`. Loads `brewEntryProvider(brewId)` and `ratingEntryProvider(brewId)`
once (loading = `Scaffold(appBar: AppBar())`). Missing brew → pop + SnackBar `brewMissing`.
`initState` → `ratingReminders.markHandled(brewId)`.
`FormPage(title: rated ? ratingEditTitle : ratingTitle, guardDiscard: true)` children:
1. Header: `brewTitle` (`titleMedium`) and `brewSubtitle` line + local date-time (`onSurfaceVariant`).
2. `ScoreField(label: ratingOverall, large: true, validator: null → ratingOverallRequired)`.
3. `CatalogField(kind: CatalogKind.flavor, …)` (label "Flavor notes" from `catalogKindTitle`).
4. `ExpansionTile(title: ratingDetails, initiallyExpanded: scores.isNotEmpty, maintainState: true)` with one
   `ScoreField(label: ratingAttribute(a.name), clearable: true)` per `RatingAttribute.values`.
5. Notes (`fieldNotes`, multi-line).
Every change → `markDirty`. Save → `ratingsRepository.save(brewId, RatingDraft(…))` → pop. No own Save
button, discard dialog or try/catch.

### 4.3 Brew detail and diary (Sergio, M4 screens)
- `brew_detail_screen.dart`: handed FAB `ratingRate` / `ratingEdit` → `brewRate(id)`. App-bar menu:
  `brewEdit` (moved from the FAB), `ratingRemove` (rated only; destructive confirm `ratingRemoveTitle` →
  `ratingsRepository.delete`), `commonDelete`. New section after the brew values
  (`features/brew/ui/widgets/rating_section.dart`): `SectionHeader(ratingSection)`; rated → overall
  (`ratingScoreOutOf`, `headlineMedium`), each set attribute as label + read-only `ScoreBar`,
  `CatalogChips(flavors)`, rating notes; unrated → `ratingNotRated` (`onSurfaceVariant`).
- `diary_screen.dart`: `EntityRow.trailing` = `StatusChip(ratingScoreOutOf(overall), neutral)` when rated,
  else `IconButton(Icons.star_outline, tooltip: ratingRate)` → `brewRate(id)`.

### 4.4 Settings (Sergio)
`notifications_section.dart` (the Notifications section, owner feedback 5), under the reminder tile: when `activeReminderMinutes > 0` and
`notificationsEnabledProvider` is `false`, a `ListTile` (warning icon `AppColors.warning`,
`settingsNotificationsOff`, subtitle `settingsNotificationsOffHint`); tap → `request()`; still false →
`openSettings()`; then invalidate the provider. Changing the delay 0 → > 0 calls `request()` (R12).

### 4.5 Routes — `lib/app/router.dart`
`/brews/:brewId/rate` → `RatingScreen(brewId:)`, helper `AppRoutes.brewRate(id)`. Top level, after
`/brews/:brewId/edit`.

## 5. Strings (EN template + IT), Dario
Every key has a description; IT uses ’ for apostrophes.
- **Rating:** `ratingTitle` (How was it? / Com’era?), `ratingEditTitle`, `ratingSection` (Rating /
  Valutazione), `ratingOverall` (Overall / Complessivo), `ratingAttribute` (select: Aroma / Aroma, Acidity /
  Acidità, Body / Corpo, Sweetness / Dolcezza, Aftertaste / Retrogusto), `ratingDetails` (Taste details /
  Dettagli del gusto), `ratingScoreOutOf` (`{score}` int: "{score}/10"), `ratingOverallRequired` (Choose an
  overall score), `ratingTapToClear`, `ratingRate` (Rate / Valuta), `ratingEdit` (Edit rating), `ratingRemove`,
  `ratingRemoveTitle` (Remove this rating?), `ratingNotRated` (Not rated yet), `brewMissing` (This brew was
  deleted).
- **Reminder:** `reminderTitle` (How was the coffee? / Com’era il caffè?), `reminderChannelName` (Rating
  reminders / Promemoria valutazione), `ratingPromptMessage` (`{name}`: "How was {name}?" / "Com’era
  {name}?"), `settingsNotificationsOff`, `settingsNotificationsOffHint` ("Reminders show only while the app
  is open. Tap to allow notifications.").
- **Catalog:** `catalogFlavor` select gains the 68 new keys (§2.4); `catalogCustomGroup` (Added by you /
  Aggiunti da te); `catalogUsage` becomes uses-based ("Used once" / "Used {count} times"; IT "Usato una
  volta" / "Usato {count} volte") and `catalogReplaceTitle` "Replace “{label}” ({count} uses) with…".

## 6. Deferred (not M5)
- Custom flavor tags filed under a wheel category (ADR-0016 option B); a visual wheel picker.
- Suggesting the coffee's flavor notes on the rating screen; "rate again"/compare brews.
- Diary filter "Unrated" and score filters (after M10; M8 ST12). Averages per coffee/method/origin are done
  in M8.
- Repeating or snoozable reminders, notification actions (rate from the shade), exact timing, boot
  rescheduling without opening the app (ADR-0017 revisit).
- Rating screen in the share card (M9).

## 7. Tasks (order: S1 → D1 ∥ S2 → S3; Tommaso starts unit tests after S1/S2)

**S1 — Sergio: data.** §2 (tables, `rating.dart`, `RatingsRepository`, flavor wheel data, catalog link
tables, `BrewEntry.rating`, `watchUnratedSince`, migration, export). AC:
- `build_runner`, `make-migrations` and the CI drift step are clean; v5 snapshot, steps, migration tests committed.
- `checkRating` is the only score rule; the attribute↔column mapping exists only in `ratings_repository.dart`.
- Catalog usage/delete/replace iterate one link-table list; no copied query.
- M2–M4 tests pass (only expected changes: flavor order, `catalogUsage` text, `BrewEntry` constructor).
- Hand-off lists `git diff --stat main...HEAD`; every claim checked against the diff.

**D1 — Dario: kit and strings.** §4.1, §5, `catalogGroupLabel`, DESIGN.md. AC:
- `ScoreBar`/`ScoreField` know no entity; tokens only; dark mode checked; segments readable at 360 dp;
  ≥ 48 dp tall hit area; semantics as a slider.
- Grouped sheets keep search in the thumb zone (M3 rule) and headers follow the filter.
- EN + IT complete, including all 111 flavor labels (label test passes); the longest IT strings fit at 360 dp.

**S2 — Sergio: reminder platform + service.** §3.1–§3.3, manifest, icon. AC:
- `RatingReminders` imports no Flutter widget library and calls no `DateTime.now()`/`Timer` directly
  (injected); no reminder state is persisted.
- No new dependency or permission beyond §1; native code compiles on Android (minSdk 26, target 36) and iOS 15.
- Checked by hand on one Android 13+ device or emulator before hand-off: schedule 1 min (temporary debug
  call, not committed), background → notification, tap → `takeTap` returns the id.

**S3 — Sergio: screens and wiring.** §3.4, §4.2–§4.5. AC:
- Rating screen is a `FormPage`; detail/diary use kit widgets only; no own Save/discard/try-catch.
- Notification tap and in-app prompt both open `/brews/:id/rate` via `push`; back returns to the previous
  screen (Diary on cold start).
- Phone-size smoke test of the rating screen (collapsed and expanded) before hand-off.

**T1 — Tommaso: tests.** Reuse `createTestDb`, `Fixtures` (add `rating(brew, overall, scores, flavors)`),
`pumpCoffeeDiary` (override `reminderSchedulerProvider` with the fake by default), `usePhoneView`. Add
`FakeReminderScheduler` (records schedule/cancel calls, `enabled`/`requestResult` flags, `simulateTap(id)`)
and `FakeTimers` (manual `startTimer` + `advance`) in `test/helpers/`.
- **Unit:**
  - `rating_test`: `checkRating` boundaries (0, 1, 10, 11; missing attribute ok), notes trim, flavor dedupe.
  - `ratings_repository_test`: create/update keeps `createdAt`, bumps `updatedAt`; tags replaced; missing brew or
    missing flavor → `NotFoundException`, non-flavor item → `ArgumentError`, out-of-range score →
    `RangeError` (nothing written); brew delete cascades rating and tags; `delete` removes tags; `delete`
    on an unrated brew → `NotFoundException`; `watch` emits.
  - `catalog_repository_test` (extend): usage counts coffees + ratings; `deleteCustom` blocked by a rating
    link; `replace` moves rating links and bumps rating `updatedAt`.
  - `flavor_wheel_test`: every parent is a key, no cycles, depth ≤ 3, all 43 M2 keys still present,
    `rootOf`; `catalogGroupLabel` (built-in root, custom group, kinds without parents → null). Label test
    (existing) covers EN/IT for all keys.
  - `brews_repository_test` (extend): `BrewEntry.rating` joined; `watchUnratedSince` excludes rated and
    older brews.
  - `rating_reminders_test` (fakes, no real waiting): new brew → `schedule(at: createdAt + 15)`, texts with
    and without bag; edit bag → reschedule same id/time, new body; rate → cancel; delete → cancel; delay 0 →
    cancel all; 15 → 30 → reschedule; 30 → 10 with due passed → cancel; due passes in background → no
    cancel, no prompt; foreground at due → one prompt + cancel; resume 2 min after due → no prompt;
    `markHandled` → cancel and no reschedule on next emission; restart with a brew saved 5 min ago →
    scheduled, 20 min ago → not; locale change → re-texted.
  - `reminder_scheduler_test`: method names/arguments over a mocked channel; `tapped` → `takeTap`;
    missing plugin swallowed.
  - `export_serializer_test` (extend): `ratings` and `ratingFlavorTags` key sets (§2.8).
  - `app_database_test`: schema 5; migrations v4 → v5 and v1–v3 → v5 with `migrateAndValidate`; a v4 brew
    survives unrated.
- **Widget:** `score_bar_test` (tap sets, drag sweeps with one haptic per change via
  `SystemChannels.platform`, clearable tap clears, read-only ignores gestures, semantics increase/decrease),
  `choice_sheet_test` (group headers, search hides empty groups), `entity_list_page_test` (`trailing`),
  `catalog_chips_test`.
- **Flow** `features/rating/rating_flow_test.dart`: diary star → rate overall 8 + aroma 7 + built-in
  "Berry" + new custom tag + notes → Save → diary chip `8/10`, detail section; edit rating; Save without
  overall shows the error; remove rating → star again; delete brew → rating gone; `simulateTap(id)` → rating
  screen; foreground prompt after advancing time → SnackBar → Rate opens the screen; notifications-off row
  in Settings calls `request` then `openSettings`; new brew save with reminder on calls `request`; IT labels.
- **Phone** `features/rating/rating_phone_test.dart` (360×640, EN and IT): rating screen collapsed and
  expanded without overflow, notes field scrolls above the keyboard inset, detail with a full rating, diary
  rows with chip and star, grouped flavor sheet with search.

## 8. Definition of done
- CI green incl. the drift-schema step; `flutter analyze` 0 issues; `dart format` clean.
- No new Dart dependency; Android adds only `POST_NOTIFICATIONS` + the receiver; native channels tested in
  Dart and checked by hand.
- EN and IT complete; every new screen has a phone-size test; no `on Object` in `lib/`.
- The doc updates in §10 are applied on the branch; CHANGELOG has the M5 entry; ROADMAP shows M5 done.
- Hand-offs checked against `git diff`/`git status` by the coordinator; Rita's checklist passes.
- **Device check by the coordinator** before merge (Android 13+ emulator + iOS simulator, results in the PR),
  delay 5 min: permission prompt on the first save; app in background → notification, tap opens the rating;
  app killed → tap cold-starts into the rating, back goes to the Diary; app in foreground → SnackBar only;
  rating or deleting before the time → nothing arrives; deny permission → Settings row; IT texts. R1–R16
  are listed in the PR; the **owner validates them at the final test** (M11 §9 E, K).

## 9. What M6 (export / import) gets from M5
- Arrays `ratings` (key `brewId`) and `ratingFlavorTags`; schemaVersion 5. A v4 export imports with no ratings.
- Import order: `catalogItems` → … → `brews` → `ratings` → `ratingFlavorTags`.
- Merge: ratings upsert by `brewId`, newer `updatedAt` wins; tag links follow their rating (ADR-0010 link
  rule). A rating whose brew is not in the file refuses the import (`brokenReference`: references resolve
  inside the file, ADR-0020).
- Replace: the importer calls `RatingReminders.cancelAll()` before its transaction; afterwards the service re-syncs from the
  stream by itself (imported brews have past save times → no reminders).
- CSV (`coffee-diary-brews-YYYYMMDD-HHmm.csv`, m6 E3): `overall, aroma, acidity, body, sweetness, aftertaste, flavors` (labels in the current
  locale joined with `; `), `ratingNotes`.
- Round-trip test includes ratings and tags.

## 10. Doc updates to apply (on the M5 branch)
Applied 2026-11-30 on `feat/m5` by Arturo: ARCHITECTURE, DESIGN (non-kit notes: rating screen, detail/diary,
reminder SnackBar and icon, l10n flavor line), TESTING, PRODUCT (R1–R16 as coordinator decisions, pending
owner validation). Still open: DESIGN kit entries (Dario, D1), ROADMAP/CHANGELOG (Carlo).
- **ARCHITECTURE.md** (Arturo/Sergio)
  - Stack/planned list: remove `flutter_local_notifications`; add "Rating reminder: own local-notification
    channel `coffee_diary/reminders` (ADR-0017)". Navigation row: "deep-link ready (notification → rating
    via `push`)".
  - Layout: `core/rating/  # rating domain, ratings repository, reminder service — shared by brew, rating,
    stats, export, share (ADR-0015, ADR-0017)`; `core/platform/` also holds `reminder_scheduler.dart`;
    `features/rating/` = rating screen, reminder host.
  - Data model: schema version **5**. `ratings`: `brewId` (PK → brews cascade), `overall` (1–10), `aroma`,
    `acidity`, `body`, `sweetness`, `aftertaste` (1–10, nullable), `notes`. Replace the `brew_flavor_tags`
    row with `rating_flavor_tags`: `brewId` → ratings (cascade), `itemId` → catalog_items (restrict, kind
    `flavor`). Intro sentence: tables without `id` = `settings`, `ratings` (keyed by `brewId`) and link
    tables. `catalog_items`: flavor built-ins follow the SCA wheel with parents in `CatalogKind.builtInParents`
    (ADR-0016).
  - Rules: add "Ratings: one per brew, `checkRating` (1–10, overall required), only `RatingsRepository`
    writes ratings and their tags; catalog usage counts coffee and rating links (ADR-0015)"; add "Reminder:
    derived, never stored — `dueAt = brew.createdAt + ratingReminderMinutes`, scheduled by `RatingReminders`
    from unrated brews (ADR-0017)".
  - Export: example `schemaVersion: 5`; replace `"brewFlavorTags": []` with `"ratingFlavorTags": []`;
    arrays (M5) with a link to [specs/m5-rating.md](specs/m5-rating.md#28-export-adr-0010).
  - Offline policy: "Reminders are local notifications scheduled on the device; no push service."
- **DESIGN.md** (Dario, in D1): `ScoreBar`/`ScoreField` (segments, brown fill, haptic ticks, read-only),
  grouped choice sheets, `EntityRow.trailing`, `CatalogChips`, rating screen layout, in-app reminder
  SnackBar, notification small icon; the l10n line on SCA flavor tags now refers to wheel keys + groups.
- **TESTING.md** (Tommaso): reminders are tested with `FakeReminderScheduler` and injected clock/timers;
  widget tests never hit the `coffee_diary/reminders` channel.
- **PRODUCT.md** (owner approval): after the final test, record validated R-decisions under F5; F4/F1
  reminder wording: "local notification (inexact on Android), in-app prompt while the app is open".
- **ROADMAP.md / CHANGELOG.md** (Carlo): M5 status and entry.
