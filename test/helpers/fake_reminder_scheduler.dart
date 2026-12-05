import 'dart:async';

import 'package:coffee_diary/core/platform/reminder_scheduler.dart';

/// One recorded [FakeReminderScheduler.schedule] call.
typedef ScheduledReminder = ({
  String id,
  DateTime at,
  String title,
  String body,
  String channelName,
  String channelId,
});

/// A [ReminderScheduler] that records calls instead of using the channel.
class FakeReminderScheduler implements ReminderScheduler {
  /// Creates a recorder; notifications are enabled by default.
  FakeReminderScheduler({this.enabled = true, this.requestResult});

  /// What [areEnabled] returns.
  bool enabled;

  /// What [request] returns and stores in [enabled]; null keeps [enabled].
  bool? requestResult;

  /// Every [schedule] call, in order.
  final List<ScheduledReminder> scheduled = [];

  /// Every cancelled id, in order.
  final List<String> cancelled = [];

  /// How many times [request] was called.
  int requests = 0;

  /// How many times [openSettings] was called.
  int settingsOpened = 0;

  String? _pendingTap;
  final StreamController<void> _tapped = StreamController<void>.broadcast();

  /// Pretends the user tapped the notification of brew [id].
  void simulateTap(String id) {
    _pendingTap = id;
    _tapped.add(null);
  }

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
  }) async => scheduled.add((
    id: id,
    at: at,
    title: title,
    body: body,
    channelName: channelName,
    channelId: channelId,
  ));

  @override
  Future<void> cancel(String id) async => cancelled.add(id);

  @override
  Future<bool> areEnabled() async => enabled;

  @override
  Future<bool> request() async {
    requests++;
    enabled = requestResult ?? enabled;
    return enabled;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<String?> takeTap() async {
    final id = _pendingTap;
    _pendingTap = null;
    return id;
  }
}
