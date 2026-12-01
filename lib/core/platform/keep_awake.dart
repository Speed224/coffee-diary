import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../settings/settings_providers.dart';

/// The screen channel: keeps the screen on while the brew timer runs
/// (ADR-0014) and tells Android 13+ which splash theme to show next launch.
///
/// Best effort: a missing handler (tests, unsupported platform) or a native
/// failure is swallowed, because the app works without it.
class KeepAwake {
  /// Creates the service; [channel] is injectable for tests.
  const KeepAwake({this.channel = defaultChannel});

  /// The channel the native side listens on.
  static const MethodChannel defaultChannel = MethodChannel(
    'coffee_diary/screen',
  );

  /// The channel used.
  final MethodChannel channel;

  /// Turns the screen wake lock on or off.
  Future<void> set(bool on) => _invoke('keepAwake', on);

  /// Makes the next launches' splash light, dark or follow the system
  /// (`ThemeMode.name`). Android 13+ only; elsewhere the splash follows the
  /// system (DESIGN.md).
  Future<void> setSplashTheme(ThemeMode mode) =>
      _invoke('splashTheme', mode.name);

  Future<void> _invoke(String method, Object? argument) async {
    try {
      await channel.invokeMethod<void>(method, argument);
    } on PlatformException {
      // Best effort.
    } on MissingPluginException {
      // No native handler on this platform.
    }
  }
}

/// The keep-awake service; tests override it with a recording fake.
final keepAwakeProvider = Provider<KeepAwake>((ref) => const KeepAwake());

/// Sends the theme setting to the native splash whenever it changes; the app
/// root watches it.
final splashThemeSyncProvider = Provider<void>((ref) {
  final mode = ref.watch(settingsProvider.select((s) => s.themeMode));
  unawaited(ref.read(keepAwakeProvider).setSplashTheme(mode));
});
