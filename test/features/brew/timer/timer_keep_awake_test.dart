import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/features/brew/ui/timer/brew_timer.dart';
import 'package:coffee_diary/features/brew/ui/timer/timer_feedback.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_brew_clock.dart';
import '../../../helpers/fake_keep_awake.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeBrewClock clock;
  late FakeKeepAwake awake;
  late BrewTimer timer;

  setUp(() {
    clock = FakeBrewClock();
    awake = FakeKeepAwake();
    timer = BrewTimer(
      clock: clock,
      phases: const TimerPhases(bloom: true, pours: true),
    );
    // Silence haptics and sound.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );

  Future<void> tap(TimerFeedback f, TimerEvent? e) async {
    if (e != null) await f.on(e);
  }

  test('the screen stays on only while the timer runs', () async {
    final f = TimerFeedback(() => const AppSettings(), awake);
    expect(awake.isOn, isFalse);
    await tap(f, timer.primary());
    expect(awake.isOn, isTrue);
    for (var i = 0; i < 3; i++) {
      clock.advance(const Duration(seconds: 5));
      await tap(f, timer.primary());
      expect(awake.isOn, isTrue, reason: 'mark $i keeps it on');
    }
    clock.advance(const Duration(seconds: 5));
    await tap(f, timer.stop());
    expect(awake.isOn, isFalse);
    clock.advance(const Duration(seconds: 5));
    await tap(f, timer.resume());
    expect(awake.isOn, isTrue);
    clock.advance(const Duration(seconds: 5));
    await tap(f, timer.stop());
    expect(awake.calls, [true, false, true, false]);
  });

  test('ignored taps give no feedback and no calls', () async {
    final f = TimerFeedback(() => const AppSettings(), awake);
    await tap(f, timer.primary());
    await tap(f, timer.primary());
    expect(awake.calls, [true]);
  });

  test(
    'release turns it off; setting off never turns it on but stop releases',
    () async {
      final f = TimerFeedback(() => const AppSettings(), awake);
      await tap(f, timer.primary());
      await f.release();
      expect(awake.calls, [true, false]);

      final quiet = FakeKeepAwake();
      final off = TimerFeedback(
        () => const AppSettings(timerKeepAwake: false),
        quiet,
      );
      clock.advance(const Duration(seconds: 1));
      await off.on(TimerEvent.started);
      expect(quiet.calls, isEmpty);
      await off.on(TimerEvent.stopped);
      expect(quiet.calls, [false]);
    },
  );
}
