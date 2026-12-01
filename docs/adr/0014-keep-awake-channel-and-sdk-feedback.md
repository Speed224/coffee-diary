# ADR-0014: Keep-awake through a small platform channel; timer haptics and sound from the SDK

- Status: Accepted · 2026-11-30 (to be implemented in M4). Haptics and sound superseded by ADR-0034 (F1);
  keep-awake still accepted.
- Replaces the *planned* `wakelock_plus` entry in ARCHITECTURE (never added).

## Context
F1 has three timer settings: haptics, sound and keep-screen-awake (all default on). Golden rule 3 asks
for few, small dependencies; the owner asked for SDK-only when possible. The app targets Android and
iOS only.

## Keep-awake options
- **A. `wakelock_plus` 1.8.x** (Flutter Community, maintained).
  - Pro: one call, no native code of ours.
  - Con: pulls `package_info_plus`, `dbus`, `win32`, `web` and a platform interface for desktop/web
    platforms we do not ship; requires Kotlin 2.2 / AGP 8.12+ toolchain bumps over time.
- **B. Our own `MethodChannel('coffee_diary/screen')`. (chosen)**
  - Android (`MainActivity.configureFlutterEngine`): `keepAwake(bool)` adds or clears
    `WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON` on the activity window.
  - iOS (`AppDelegate.didInitializeImplicitFlutterEngine`, channel on
    `engineBridge.applicationRegistrar.messenger()`): sets `UIApplication.shared.isIdleTimerDisabled`.
  - Pro: about 30 lines of Kotlin + Swift over APIs stable for a decade; no transitive packages; no
    permission (the flag is window-scoped and ends when the app leaves the foreground).
  - Con: native code we own and must test by hand on devices; a channel mock in widget tests.

## Haptics and sound options
- **Haptics:** `HapticFeedback.heavyImpact()` / `mediumImpact()` from `flutter/services`. No plugin and no
  `VIBRATE` permission (Android uses view haptics, which follow the system touch-feedback setting).
  **(chosen)**
- **Sound:** a bundled tone needs an audio plugin (`audioplayers`/`just_audio`, several MB with
  ExoPlayer/AVFoundation glue). `SystemSound.play(SystemSoundType.click)` is in the SDK: a short click on
  Android (follows the system "touch sounds" setting) and the keyboard click on iOS (follows the ringer
  switch). `SystemSoundType.alert` is desktop-only. **Chosen: the SDK click**, accepted as a quiet cue
  that confirms a tap.

## Decision
- `lib/core/platform/keep_awake.dart`: `KeepAwake` with `Future<void> set(bool on)` over the channel;
  `PlatformException` and `MissingPluginException` are swallowed (keep-awake is best-effort, and tests
  or unsupported platforms have no handler). `keepAwakeProvider` is overridable in tests.
- Timer feedback (spec m4 §3.2) plays haptics and the SDK click per settings. Timer buttons set
  `enableFeedback: false`, so Material's own tap click does not bypass the sound setting.
- Keep-awake is on only while the timer runs (and the setting is on); it is released on stop, clear and
  when the brew screen is disposed.

## Consequences
- No new dependency in M4. A louder or custom timer sound (and alerts at target times) would need a new
  ADR for an audio plugin.
- The owner's device test checks keep-awake, haptics and sound on Android and iOS; widget tests check the
  channel calls and the `SystemChannels.platform` messages.
