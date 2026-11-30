import 'package:coffee_diary/core/platform/keep_awake.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/features/brew/ui/timer/brew_timer.dart';
import 'package:coffee_diary/features/brew/ui/timer/timer_feedback.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const screen = MethodChannel('coffee_diary/screen');
  final screenCalls = <Object?>[];
  final platformCalls = <String>[];

  setUp(() {
    screenCalls.clear();
    platformCalls.clear();
    messenger.setMockMethodCallHandler(screen, (call) async {
      expect(call.method, 'keepAwake');
      screenCalls.add(call.arguments);
      return null;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        platformCalls.add('${call.arguments}');
      } else if (call.method == 'SystemSound.play') {
        platformCalls.add('${call.arguments}');
      }
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(screen, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('KeepAwake', () {
    test('sends the bool on the channel', () async {
      await const KeepAwake().set(true);
      await const KeepAwake().set(false);
      expect(screenCalls, [true, false]);
    });

    test('a missing handler is swallowed', () async {
      messenger.setMockMethodCallHandler(screen, null);
      await const KeepAwake().set(true);
    });

    test('a platform error is swallowed', () async {
      messenger.setMockMethodCallHandler(screen, (call) async {
        throw PlatformException(code: 'boom');
      });
      await const KeepAwake().set(true);
    });
  });

  group('TimerFeedback', () {
    TimerFeedback feedback(AppSettings s) =>
        TimerFeedback(() => s, const KeepAwake());

    test('haptics by event type, click, keep-awake on and off', () async {
      final f = feedback(const AppSettings());
      await f.on(TimerEvent.started);
      expect(platformCalls, [
        'HapticFeedbackType.heavyImpact',
        'SystemSoundType.click',
      ]);
      expect(screenCalls, [true]);
      platformCalls.clear();
      await f.on(TimerEvent.poured);
      expect(platformCalls.first, 'HapticFeedbackType.mediumImpact');
      await f.on(TimerEvent.bloomEnded);
      await f.on(TimerEvent.resumed);
      expect(screenCalls, [true, true]);
      await f.on(TimerEvent.stopped);
      expect(screenCalls, [true, true, false]);
      await f.release();
      expect(screenCalls.last, false);
    });

    test('every setting off gives no feedback', () async {
      final f = feedback(
        const AppSettings(
          timerHaptics: false,
          timerSound: false,
          timerKeepAwake: false,
        ),
      );
      await f.on(TimerEvent.started);
      await f.on(TimerEvent.stopped);
      expect(platformCalls, isEmpty);
      expect(screenCalls, isEmpty);
    });

    test('settings are read at each event', () async {
      var s = const AppSettings(timerSound: false, timerHaptics: false);
      final f = TimerFeedback(() => s, const KeepAwake());
      await f.on(TimerEvent.poured);
      expect(platformCalls, isEmpty);
      s = const AppSettings(timerHaptics: false);
      await f.on(TimerEvent.poured);
      expect(platformCalls, ['SystemSoundType.click']);
    });
  });
}
