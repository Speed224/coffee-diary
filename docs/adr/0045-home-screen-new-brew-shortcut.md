# ADR-0045: "New brew" home-screen shortcut on an own launch channel

- Status: Accepted · 2026-12-03 (R9, owner request). No schema change, no new permission, no dependency.
  Partly superseded by ADR-0050 (2026-12-04): pending value `{action, link}`, trampoline renamed
  `LaunchTrampolineActivity` with an exported link alias.
- Builds on ADR-0017 (the reminder tap flow it copies: native keeps, Dart takes).

## Context
The owner wants a long-press on the app icon to offer "New brew" / "Nuova estrazione" and open the brew form
directly, on cold and warm start. The project uses no plugins for small native features (ADR-0014, ADR-0017),
so `quick_actions` is out. There is no deep-link or share-intent routing yet; the only "open a screen from
outside" flow is the reminder tap, which is bound to notifications on both platforms.

## Decision
1. **Static shortcuts.** Android: `res/xml/shortcuts.xml` (`android.app.shortcuts` meta-data on
   `MainActivity`), intent action `dev.speed224.coffeediary.NEW_BREW`, labels in `values/` and `values-it/`
   `strings.xml`, a 48 dp vector icon in the brand colours. The short label stays within the recommended 10
   characters ("Brew" / "Estrai"); the long label is "New brew" / "Nuova estrazione" (Rita, rc.12). iOS:
   `UIApplicationShortcutItems` in Info.plist (type `dev.speed224.coffeediary.newBrew`, system "add" icon),
   title localized in `InfoPlist.strings` (en, it); iOS has a single title, shown on up to two lines, so
   "Nuova estrazione" (16 characters) fits. Static, so nothing to register at runtime and nothing to keep in
   sync with the app language beyond the two string files.
2. **Channel `coffee_diary/launch`.** Native keeps one pending action (the Dart `LaunchAction` name, today
   only `newBrew`), calls `launched` when one arrives, and answers `take` (returns it, then clears).
   Android: `LaunchChannel.kt` reads the `coffee_diary.launchAction` extra, fed by `MainActivity` in
   `configureFlutterEngine` (cold) and `onNewIntent` (warm), skipping a recreated activity or a Recents
   relaunch like the reminder tap. iOS: `LaunchChannel.swift`
   is a `FlutterSceneLifeCycleDelegate` added with `addSceneDelegate` (the app uses UIScene): the cold
   launch arrives in `scene(_:willConnectTo:options:)`'s `shortcutItem`, a running app in
   `windowScene(_:performActionFor:)`.
3. **Dart.** `core/platform/launch_actions.dart` (channel wrapper, best effort: a missing handler or an unknown
   name is ignored) and `app/launch_action_host.dart` (takes at start, on `launched` and on resume; pushes the
   route from `launchActionRoute`, the one action-to-route switch; skips the push when that route is already on
   top, so a second tap does not stack a second form).
4. **Android trampoline.** The launcher starts a static shortcut's intent with `NEW_TASK | CLEAR_TASK`;
   aimed at `MainActivity` it would wipe a running app and an unsaved form. The shortcut therefore targets
   `ShortcutTrampolineActivity` (not exported, translucent, no UI, `noHistory`, `excludeFromRecents`, the same
   empty `taskAffinity` as `MainActivity`). The clear hits only the trampoline's throwaway task; it maps the
   action to the extra, starts `MainActivity` with `NEW_TASK | SINGLE_TOP | REORDER_TO_FRONT` (no `CLEAR_TASK`)
   and finishes in `onCreate`. A running app comes to front with its stack (`onNewIntent`), a stopped one
   starts (`configureFlutterEngine`). Rejected: a dynamic shortcut (runtime registration and relabelling on
   language change for the same result).
5. Rejected: putting the action on `coffee_diary/reminders` (notification-specific on both platforms) or
   `coffee_diary/screen` (no Dart-side handler today, unrelated concerns). A future share intent or deep link
   adds a `LaunchAction` value and one native mapping each, not a new channel.

## Consequences
- Tests: the Dart side runs over a fake channel (`test/app/launch_action_host_test.dart`: cold start, warm
  start, unknown action, no double push). The native sides need a device (launcher long-press); not covered
  by CI. `flutter build apk --debug` checks the Android resources compile.
- No permission (the release allowlist is unchanged), a few hundred bytes of resources.
- To check on a device: with a brew form open and unsaved, Home, long-press the icon, "New brew": the open
  form must still be there with what was typed (an open new-brew form gets no second one on top; any other
  screen keeps its stack under the pushed form); from a stopped app the form opens directly.
  The trampoline is not exported; the launcher starts shortcut intents as the app itself, so this is expected
  to work, but only a device proves it.
