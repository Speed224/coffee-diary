# ADR-0045: "New brew" home-screen shortcut on an own launch channel

- Status: Accepted · 2026-12-03 (R9, owner request). No schema change, no new permission, no dependency.
- Builds on ADR-0017 (the reminder tap flow it copies: native keeps, Dart takes).

## Context
The owner wants a long-press on the app icon to offer "New brew" / "Nuova estrazione" and open the brew form
directly, on cold and warm start. The project uses no plugins for small native features (ADR-0014, ADR-0017),
so `quick_actions` is out. There is no deep-link or share-intent routing yet; the only "open a screen from
outside" flow is the reminder tap, which is bound to notifications on both platforms.

## Decision
1. **Static shortcuts.** Android: `res/xml/shortcuts.xml` (`android.app.shortcuts` meta-data on
   `MainActivity`), intent action `dev.speed224.coffeediary.NEW_BREW`, labels in `values/` and `values-it/`
   `strings.xml`, a 48 dp vector icon in the brand colours. iOS: `UIApplicationShortcutItems` in Info.plist
   (type `dev.speed224.coffeediary.newBrew`, system "add" icon), title localized in `InfoPlist.strings` (en,
   it). Static, so nothing to register at runtime and nothing to keep in sync with the app language beyond
   the two string files.
2. **Channel `coffee_diary/launch`.** Native keeps one pending action (the Dart `LaunchAction` name, today
   only `newBrew`), calls `launched` when one arrives, and answers `take` (returns it, then clears).
   Android: `LaunchChannel.kt`, fed by `MainActivity` in `configureFlutterEngine` (cold) and `onNewIntent`
   (warm), skipping a recreated activity or a Recents relaunch like the reminder tap. iOS: `LaunchChannel.swift`
   is a `FlutterSceneLifeCycleDelegate` added with `addSceneDelegate` (the app uses UIScene): the cold
   launch arrives in `scene(_:willConnectTo:options:)`'s `shortcutItem`, a running app in
   `windowScene(_:performActionFor:)`.
3. **Dart.** `core/platform/launch_actions.dart` (channel wrapper, best effort: a missing handler or an unknown
   name is ignored) and `app/launch_action_host.dart` (takes at start, on `launched` and on resume; pushes the
   route from `launchActionRoute`, the one action-to-route switch; skips the push when that route is already on
   top, so a second tap does not stack a second form).
4. Rejected: putting the action on `coffee_diary/reminders` (notification-specific on both platforms) or
   `coffee_diary/screen` (no Dart-side handler today, unrelated concerns). A future share intent or deep link
   adds a `LaunchAction` value and one native mapping each, not a new channel.

## Consequences
- Tests: the Dart side runs over a fake channel (`test/app/launch_action_host_test.dart`: cold start, warm
  start, unknown action, no double push). The native sides need a device (launcher long-press); not covered
  by CI. `flutter build apk --debug` checks the Android resources compile.
- No permission (the release allowlist is unchanged), a few hundred bytes of resources.
- To check on a device: Android documents that a static shortcut starts its intent with `NEW_TASK |
  CLEAR_TASK`, so with the app open it may restart the activity (handled: the cold path reads the action) and
  drop an unsaved form that was open. If that bites, a trampoline activity or a dynamic shortcut is the
  follow-up.
