import 'package:coffee_diary/core/platform/timer_cues.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('coffee_diary/timer_cues');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('prepare and release send the method names', () async {
    await const TimerCues().prepare();
    await const TimerCues().release();
    expect(calls.map((c) => c.method), ['prepare', 'release']);
  });

  test('play sends cue, vibrate and sound', () async {
    await const TimerCues().play(TimerCue.edge, vibrate: true, sound: false);
    await const TimerCues().play(TimerCue.mark, vibrate: false, sound: true);
    expect(calls.map((c) => c.method), ['play', 'play']);
    expect(calls[0].arguments, {
      'cue': 'edge',
      'vibrate': true,
      'sound': false,
    });
    expect(calls[1].arguments, {
      'cue': 'mark',
      'vibrate': false,
      'sound': true,
    });
  });

  test('a platform error is swallowed', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'boom');
    });
    await const TimerCues().play(TimerCue.mark, vibrate: true, sound: true);
  });
}
