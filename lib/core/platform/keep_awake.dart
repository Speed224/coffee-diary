import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'screen_channel.dart';

/// Keeps the screen on while the brew timer runs (ADR-0014), best effort.
class KeepAwake {
  /// Creates the service; [screen] is injectable for tests.
  const KeepAwake({this.screen = const ScreenChannel()});

  /// The native channel used.
  final ScreenChannel screen;

  /// Turns the screen wake lock on or off.
  Future<void> set(bool on) => screen.invoke('keepAwake', on);
}

/// The keep-awake service; tests override it with a recording fake.
final keepAwakeProvider = Provider<KeepAwake>((ref) => const KeepAwake());
