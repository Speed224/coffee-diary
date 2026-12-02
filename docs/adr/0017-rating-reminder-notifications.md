# ADR-0017: Rating reminder through our own local-notification channel and a reactive Dart service

- Status: Accepted · 2026-11-30 (to be implemented in M5)
- Amended 2026-12-03 (owner feedback 5): a `notifications` master switch in a Settings "Notifications" section;
  off makes `activeReminderMinutes` 0, so nothing is scheduled or asked and pending reminders are cancelled.
  Reminders already shown in the tray stay until dismissed.
- Same trade-off as ADR-0014 (own platform channel over a plugin). Replaces the *planned*
  `flutter_local_notifications` entry in ARCHITECTURE (never added).

## Context
F4/F5: N minutes after a brew (setting `ratingReminderMinutes`, 0 = off, default 15) the app asks "How was
the coffee?"; tapping opens the rating. Offline only (no push service). One one-shot reminder per brew;
it must be cancelled when the brew is rated or deleted, and follow setting changes. Android 13+ needs the
runtime `POST_NOTIFICATIONS` permission; iOS needs an authorization prompt. A minute or two of delay is
fine, so exact alarms are not needed.

## Options for the platform side
- **A. `flutter_local_notifications` 23.x** (maintained, feature-rich).
  - Pro: cold-start launch details, permissions, channels, boot rescheduling, all done.
  - Con: needs Android core-library desugaring + multidex, `compileSdk ≥ 37` (Flutter 3.50 defaults to
    36) and AGP ≥ 9.1.1; pulls `timezone`, `clock` and the linux/windows/web implementations (+ their
    deps) into the lockfile; ships GSON on Android; manifest receivers; 23 major versions so far, several
    with toolchain bumps. Scheduling goes through `TZDateTime`. Estimated a few hundred KB on Android.
- **B. Our own `MethodChannel('coffee_diary/reminders')`. (chosen)**
  - Android (~150 lines Kotlin, platform APIs only, minSdk 26): `AlarmManager.setAndAllowWhileIdle`
    (inexact, no exact-alarm permission) → a non-exported `ReminderReceiver` posts a
    `Notification.Builder` notification on channel `rating_reminders`; tap = explicit activity
    `PendingIntent` with the brew id as an extra; `Activity.requestPermissions` for `POST_NOTIFICATIONS`
    on API 33+.
  - iOS (~90 lines Swift, `UserNotifications`): `UNTimeIntervalNotificationTrigger`, a
    `UNUserNotificationCenterDelegate` set in `didFinishLaunching` (taps on cold start), authorization
    via `requestAuthorization([.alert, .sound])`.
  - Pro: no dependency, no build-config change, one new permission (`POST_NOTIFICATIONS`).
  - Con: native code we own and test by hand; alarms are lost on reboot until the app is opened again
    (no `RECEIVE_BOOT_COMPLETED`); Doze/app-standby may delay the reminder by minutes.
- **C. `WorkManager`/`BGTaskScheduler`**: heavier, and iOS background tasks have no timing guarantee.

## Options for the Dart side
- **Imperative calls** from every place that changes a brew or rating (form save, two delete paths,
  rating save/remove, import, settings). Easy to forget one.
- **A reactive `RatingReminders` service (chosen)** that watches "unrated brews created in the last
  `maxRatingReminderMinutes`" and the delay setting. Rule: `dueAt = brew.createdAt + delay`. It schedules
  every unrated brew with `dueAt > now` (same id replaces), cancels brews that got rated or deleted, and
  cancels everything when the delay becomes 0. Restarting the app re-schedules what is still pending
  (this also restores reminders after a reboot). Clock, timers, foreground state and the scheduler are
  injected, so it is unit-tested without devices.

## Decision
- Option B + the reactive service. Channel methods: `schedule{id, atMs, title, body, channelName}`
  (replaces), `cancel{id}` (pending and delivered), `areEnabled`, `request`, `openSettings`, `takeTap`;
  native → Dart: `tapped` (then Dart calls `takeTap`, so cold-start and warm taps share one path).
  `MissingPluginException`/`PlatformException` are swallowed (best-effort, like keep-awake).
- **Foreground:** at `dueAt` with the app resumed, Dart shows an in-app prompt (SnackBar with "Rate") and
  cancels the system notification; iOS `willPresent` returns no presentation options. This also covers
  users who denied notifications. Background: the system notification; tapping it pushes the rating
  route through go_router.
- Texts (title, body, channel name) are localized in Dart and passed at schedule time; native code has
  no strings.
- The activity intent never carries a data URI (Flutter's deep-link handling would treat it as a route).

## Consequences
- Android manifest: `POST_NOTIFICATIONS` and one non-exported receiver; a monochrome small icon
  `ic_stat_reminder`. iOS: no Info.plist change. No new Dart dependency.
- Revisit (new ADR, likely option A) if we need repeating or actionable notifications, exact timing, or
  boot rescheduling without opening the app.
- Owner device test covers background, killed-app (cold start) and foreground cases on Android and iOS.
