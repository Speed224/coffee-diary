import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Keeps the screen on while the brew timer runs (ADR-0014).
///
/// Best effort: a missing handler (tests, unsupported platform) or a native
/// failure is swallowed, because the timer works without it.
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
  Future<void> set(bool on) async {
    try {
      await channel.invokeMethod<void>('keepAwake', on);
    } on PlatformException {
      // Best effort.
    } on MissingPluginException {
      // No native handler on this platform.
    }
  }
}

/// The keep-awake service; tests override it with a recording fake.
final keepAwakeProvider = Provider<KeepAwake>((ref) => const KeepAwake());
