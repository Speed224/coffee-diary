import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the app was asked to open from outside (ADR-0045, ADR-0050): the
/// home-screen "New brew" shortcut (Android app shortcut, iOS quick action) and
/// a coffee import link (Android App Link).
///
/// The [name] is the wire value both native sides send.
enum LaunchAction {
  /// Opens the brew form.
  newBrew,

  /// Opens the import preview of a coffee link; always comes with a link.
  openLink,
}

/// A waiting launch: the [action] and, for [LaunchAction.openLink], the [link].
typedef LaunchRequest = ({LaunchAction action, String? link});

/// The launch actions waiting on the native side.
abstract interface class LaunchActions {
  /// The waiting request, then cleared; null when none.
  Future<LaunchRequest?> take();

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
  Future<LaunchRequest?> take() async {
    try {
      return parseLaunchRequest(await channel.invokeMethod<Object>('take'));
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

/// Reads what the native side sent: a plain action name (iOS, older shape) or
/// `{action, link}` (Android). An unknown name, a wrong shape or `openLink`
/// without a link gives null.
LaunchRequest? parseLaunchRequest(Object? raw) {
  final String? name;
  String? link;
  if (raw is String) {
    name = raw;
  } else if (raw is Map) {
    name = raw['action'] as String?;
    final l = raw['link'];
    link = l is String && l.isNotEmpty ? l : null;
  } else {
    return null;
  }
  final action = LaunchAction.values.asNameMap()[name];
  if (action == null) return null;
  if (action == LaunchAction.openLink) {
    return link == null ? null : (action: action, link: link);
  }
  return (action: action, link: null);
}

/// The launch actions; tests may override it.
final launchActionsProvider = Provider<LaunchActions>((ref) {
  final actions = ChannelLaunchActions();
  ref.onDispose(actions.dispose);
  return actions;
});
