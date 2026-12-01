import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

/// The native screen channel: the brew timer wake lock and the Android
/// 13+ splash theme.
///
/// Best effort: a missing handler (tests, unsupported platform) or a native
/// failure is swallowed, because the app works without it.
class ScreenChannel {
  /// Creates the channel wrapper; [channel] is injectable for tests.
  const ScreenChannel({this.channel = defaultChannel});

  /// The channel the native side listens on.
  static const MethodChannel defaultChannel = MethodChannel(
    'coffee_diary/screen',
  );

  /// The channel used.
  final MethodChannel channel;

  /// Calls [method] with [argument], ignoring a missing or failing handler.
  Future<void> invoke(String method, [Object? argument]) async {
    try {
      await channel.invokeMethod<void>(method, argument);
    } on PlatformException {
      // Best effort.
    } on MissingPluginException {
      // No native handler on this platform.
    }
  }

  /// Makes the next launches' splash light, dark or follow the system
  /// (`ThemeMode.name`). Android 13+ only; elsewhere the splash follows the
  /// system (DESIGN.md).
  Future<void> setSplashTheme(ThemeMode mode) =>
      invoke('splashTheme', mode.name);
}

/// The screen channel; tests may override it.
final screenChannelProvider = Provider<ScreenChannel>(
  (ref) => const ScreenChannel(),
);
