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
    });
    expect(calls[1].arguments, {'id': 'b1'});
  });

  test('a native tapped call emits on the stream', () async {
    final tapped = expectLater(scheduler.tapped, emits(anything));
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          'coffee_diary/reminders',
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('tapped'),
          ),
          (_) {},
        );
    await tapped;
  });

  test('missing handler or failure gives safe defaults', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          ChannelReminderScheduler.defaultChannel,
          null,
        );
    expect(await scheduler.areEnabled(), isFalse);
    expect(await scheduler.request(), isFalse);
    expect(await scheduler.takeTap(), isNull);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          ChannelReminderScheduler.defaultChannel,
          (_) async => throw PlatformException(code: 'x'),
        );
    expect(await scheduler.request(), isFalse);
  });
}
