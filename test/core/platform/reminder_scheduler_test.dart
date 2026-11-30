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

  group('errors are swallowed on every method', () {
    Future<void> useHandler(Future<Object?> Function(MethodCall) h) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ChannelReminderScheduler.defaultChannel, h);
    }

    Future<void> expectSafe() async {
      await scheduler.schedule(
        id: 'b1',
        at: DateTime.utc(2026, 4, 1, 9),
        title: 't',
        body: 'b',
        channelName: 'c',
      );
      await scheduler.cancel('b1');
      await scheduler.openSettings();
      expect(await scheduler.areEnabled(), isFalse);
      expect(await scheduler.request(), isFalse);
      expect(await scheduler.takeTap(), isNull);
    }

    test('PlatformException', () async {
      await useHandler((_) async => throw PlatformException(code: 'denied'));
      await expectSafe();
    });

    test('MissingPluginException', () async {
      await useHandler((_) async => throw MissingPluginException());
      await expectSafe();
    });

    test('no handler at all', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            ChannelReminderScheduler.defaultChannel,
            null,
          );
      await expectSafe();
    });

    test('a native "no" answer is false, not an error', () async {
      await useHandler((call) async => false);
      expect(await scheduler.areEnabled(), isFalse);
      expect(await scheduler.request(), isFalse);
    });

    test('takeTap with nothing waiting is null', () async {
      await useHandler((_) async => null);
      expect(await scheduler.takeTap(), isNull);
    });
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

  test('unknown native calls do not emit tapped', () async {
    var emitted = 0;
    final sub = scheduler.tapped.listen((_) => emitted++);
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          'coffee_diary/reminders',
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('other'),
          ),
          (_) {},
        );
    await Future<void>.delayed(Duration.zero);
    expect(emitted, 0);
    await sub.cancel();
  });
}
