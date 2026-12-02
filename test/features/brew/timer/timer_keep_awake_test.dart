import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/features/brew/ui/timer/brew_timer.dart';
import 'package:coffee_diary/features/brew/ui/timer/timer_feedback.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_brew_clock.dart';
import '../../../helpers/fake_keep_awake.dart';
import '../../../helpers/fake_timer_cues.dart';

void main() {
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
  });

  Future<void> tap(TimerFeedback f, TimerEvent? e) async {
    if (e != null) {
      await f.on(e, running: timer.status == TimerStatus.running);
    }
  }

  test('the screen stays on only while the timer runs', () async {
    final f = TimerFeedback(() => const AppSettings(), awake, FakeTimerCues());
    expect(awake.isOn, isFalse);
    await tap(f, timer.next());
    expect(awake.isOn, isTrue);
    for (var i = 0; i < 3; i++) {
      clock.advance(const Duration(seconds: 5));
      await tap(f, timer.next());
      expect(awake.isOn, isTrue, reason: 'mark $i keeps it on');
    }
    clock.advance(const Duration(seconds: 5));
    await tap(f, timer.pause());
    expect(awake.isOn, isFalse);
    clock.advance(const Duration(seconds: 5));
    await tap(f, timer.undo());
    expect(awake.isOn, isTrue, reason: 'undo of Pause runs again');
    clock.advance(const Duration(seconds: 5));
    await tap(f, timer.pause());
    clock.advance(const Duration(seconds: 5));
    await tap(f, timer.resume());
    expect(awake.isOn, isTrue);
    clock.advance(const Duration(seconds: 5));
    expect(timer.reset(), isNull, reason: 'Reset only while paused');
    await tap(f, timer.pause());
    clock.advance(const Duration(seconds: 5));
    await tap(f, timer.reset());
    expect(awake.calls, [true, false, true, false, true, false, false]);
  });

  test(
    'release turns it off; setting off never turns it on but pause releases',
    () async {
      final f = TimerFeedback(
        () => const AppSettings(),
        awake,
        FakeTimerCues(),
      );
      await tap(f, timer.next());
      await f.release();
      expect(awake.calls, [true, false]);

      final quiet = FakeKeepAwake();
      final off = TimerFeedback(
        () => const AppSettings(timerKeepAwake: false),
        quiet,
        FakeTimerCues(),
      );
      clock.advance(const Duration(seconds: 1));
      await off.on(TimerEvent.started, running: true);
      expect(quiet.calls, isEmpty);
      await off.on(TimerEvent.paused, running: false);
      expect(quiet.calls, [false]);
    },
  );
}
