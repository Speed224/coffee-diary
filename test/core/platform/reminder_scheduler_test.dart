import 'package:coffee_diary/core/platform/reminder_scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <MethodCall>[];
  late ChannelReminderScheduler scheduler;

  setUp(() {
    calls.clear();
    scheduler = ChannelReminderScheduler();
    addTearDown(scheduler.dispose);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ChannelReminderScheduler.defaultChannel, (
          call,
        ) async {
          calls.add(call);
          return switch (call.method) {
            'areEnabled' || 'request' => true,
            'takeTap' => 'brew-1',
            _ => null,
          };
        });
  });

  test('sends the documented method names and arguments', () async {
    await scheduler.schedule(
      id: 'b1',
      at: DateTime.utc(2026, 4, 1, 9),
      title: 't',
      body: 'b',
      channelName: 'c',
    );
    await scheduler.cancel('b1');
    expect(await scheduler.areEnabled(), isTrue);
    expect(await scheduler.request(), isTrue);
    await scheduler.openSettings();
    expect(await scheduler.takeTap(), 'brew-1');
    expect(calls.map((c) => c.method), [
      'schedule',
      'cancel',
      'areEnabled',
      'request',
      'openSettings',
      'takeTap',
    ]);
    expect(calls.first.arguments, {
      'id': 'b1',
      'atMs': DateTime.utc(2026, 4, 1, 9).millisecondsSinceEpoch,
      'title': 't',
      'body': 'b',
      'channelName': 'c',
      'channelId': 'rating_reminders',
    });
    expect(calls[1].arguments, {'id': 'b1'});
  });

  test('schedule sends the time as UTC milliseconds for any zone', () async {
    final local = DateTime(2026, 4, 1, 9);
    await scheduler.schedule(
      id: 'b1',
      at: local,
      title: 't',
      body: 'b',
      channelName: 'c',
    );
    expect(
      (calls.single.arguments as Map)['atMs'],
      local.toUtc().millisecondsSinceEpoch,
    );
  });
}
