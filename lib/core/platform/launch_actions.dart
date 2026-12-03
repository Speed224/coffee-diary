import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the app was asked to open from outside (ADR-0045): today only the
/// home-screen "New brew" shortcut (Android app shortcut, iOS quick action).
///
/// The [name] is the wire value both native sides send.
enum LaunchAction {
  /// Opens the brew form.
  newBrew,
}

/// The launch actions waiting on the native side.
abstract interface class LaunchActions {
  /// The waiting action, then cleared; null when none.
  Future<LaunchAction?> take();

  /// Emits when the native side has an action waiting (warm start).
  Stream<void> get launched;
}

/// The [LaunchActions] on the `coffee_diary/launch` platform channel.
///
/// Best effort: a missing handler (tests, unsupported platform), a native
/// failure or an unknown action is ignored; the app just opens as usual.
class ChannelLaunchActions implements LaunchActions {
  /// Creates the wrapper; [channel] is injectable for tests.
  ChannelLaunchActions({this.channel = defaultChannel}) {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'launched') _launched.add(null);
      return null;
    });
  }

  /// The channel the native side talks on.
  static const MethodChannel defaultChannel = MethodChannel(
    'coffee_diary/launch',
  );

  /// The channel used.
  final MethodChannel channel;

  final StreamController<void> _launched = StreamController<void>.broadcast();

  @override
  Stream<void> get launched => _launched.stream;

  @override
  Future<LaunchAction?> take() async {
    try {
      final name = await channel.invokeMethod<String>('take');
      return LaunchAction.values.asNameMap()[name];
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Releases the channel handler and the stream.
  Future<void> dispose() async {
    channel.setMethodCallHandler(null);
    await _launched.close();
  }
}

/// The launch actions; tests may override it.
final launchActionsProvider = Provider<LaunchActions>((ref) {
  final actions = ChannelLaunchActions();
  ref.onDispose(actions.dispose);
  return actions;
});
