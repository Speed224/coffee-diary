import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The Android channel of the rating reminders.
const String ratingChannelId = 'rating_reminders';

/// The Android channel of the maintenance reminders (ADR-0057).
const String maintenanceChannelId = 'maintenance';

/// Schedules the "How was the coffee?" local notification (ADR-0017).
abstract interface class ReminderScheduler {
  /// Shows a notification at [at]; the same [id] replaces the previous one.
  ///
  /// [channelId] and [channelName] identify and name the Android notification
  /// channel (ignored on iOS).
  Future<void> schedule({
    required String id,
    required DateTime at,
    required String title,
    required String body,
    required String channelName,
    String channelId = ratingChannelId,
  });

  /// Cancels the pending and the delivered notification of [id].
  Future<void> cancel(String id);

  /// Whether the OS lets the app show notifications.
  Future<bool> areEnabled();

  /// Shows the system permission prompt when the OS allows it.
  ///
  /// Returns whether notifications are enabled afterwards.
  Future<bool> request();

  /// Opens the app's notification settings.
  Future<void> openSettings();

  /// The id of the last tapped notification, then cleared; null when none.
  Future<String?> takeTap();

  /// Emits when the native side has a tapped notification waiting.
  Stream<void> get tapped;
}

/// The [ReminderScheduler] on the `coffee_diary/reminders` platform channel.
///
/// Best effort: a missing handler (tests, unsupported platform) or a native
/// failure is swallowed, because the in-app prompt works without it.
class ChannelReminderScheduler implements ReminderScheduler {
  /// Creates the scheduler; [channel] is injectable for tests.
  ChannelReminderScheduler({this.channel = defaultChannel}) {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'tapped') _tapped.add(null);
      return null;
    });
  }

  /// The channel the native side listens on.
  static const MethodChannel defaultChannel = MethodChannel(
    'coffee_diary/reminders',
  );

  /// The channel used.
  final MethodChannel channel;

  final StreamController<void> _tapped = StreamController<void>.broadcast();

  @override
  Stream<void> get tapped => _tapped.stream;

  @override
  Future<void> schedule({
    required String id,
    required DateTime at,
    required String title,
    required String body,
    required String channelName,
    String channelId = ratingChannelId,
  }) => _invoke<void>('schedule', {
    'id': id,
    'atMs': at.toUtc().millisecondsSinceEpoch,
    'title': title,
    'body': body,
    'channelName': channelName,
    'channelId': channelId,
  });

  @override
  Future<void> cancel(String id) => _invoke<void>('cancel', {'id': id});

  @override
  Future<bool> areEnabled() async => await _invoke<bool>('areEnabled') ?? false;

  @override
  Future<bool> request() async => await _invoke<bool>('request') ?? false;

  @override
  Future<void> openSettings() => _invoke<void>('openSettings');

  @override
  Future<String?> takeTap() => _invoke<String>('takeTap');

  /// Releases the channel handler and the stream.
  Future<void> dispose() async {
    channel.setMethodCallHandler(null);
    await _tapped.close();
  }

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await channel.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

/// The reminder scheduler; tests override it with a recording fake.
final reminderSchedulerProvider = Provider<ReminderScheduler>((ref) {
  final scheduler = ChannelReminderScheduler();
  ref.onDispose(scheduler.dispose);
  return scheduler;
});
