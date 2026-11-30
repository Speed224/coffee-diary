import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/features/brew/ui/timer/brew_timer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_brew_clock.dart';

void main() {
  late FakeBrewClock clock;
  const bloomAndPours = TimerPhases(bloom: true, pours: true);
  const s2 = Duration(seconds: 2);

  BrewTimer timer([TimerPhases p = const TimerPhases()]) =>
      BrewTimer(clock: clock, phases: p);

  setUp(() => clock = FakeBrewClock());

  test('no phases: start then stop', () {
    final t = timer();
    expect(t.status, TimerStatus.idle);
    expect(t.nextAction, TimerAction.start);
    expect(t.primary(), TimerEvent.started);
    expect(t.nextAction, TimerAction.stop);
    expect(t.showsStop, isFalse);
    clock.advance(const Duration(seconds: 30));
    expect(t.elapsed(), const Duration(seconds: 30));
    expect(t.primary(), TimerEvent.stopped);
    expect(t.status, TimerStatus.stopped);
    expect(t.nextAction, isNull);
    expect(t.toTiming().totalMs, 30000);
  });

  test('bloom only', () {
    final t = timer(const TimerPhases(bloom: true))..primary();
    expect(t.nextAction, TimerAction.endBloom);
    expect(t.showsStop, isTrue);
    clock.advance(const Duration(seconds: 40));
    expect(t.primary(), TimerEvent.bloomEnded);
    expect(t.nextAction, TimerAction.stop);
    clock.advance(const Duration(seconds: 50));
    t.primary();
    final timing = t.toTiming();
    expect((timing.bloomEndMs, timing.totalMs), (40000, 90000));
  });

  test('pours only: pills mark pours, the Stop control stops', () {
    final t = timer(const TimerPhases(pours: true))..primary();
    for (var i = 1; i <= 3; i++) {
      clock.advance(const Duration(seconds: 20));
      expect(t.nextAction, TimerAction.pour);
      expect(t.primary(), TimerEvent.poured);
      expect(t.showsStop, isTrue);
    }
    clock.advance(const Duration(seconds: 20));
    expect(t.stop(), TimerEvent.stopped);
    expect(t.toTiming().pourMs, [20000, 40000, 60000]);
    expect(t.toTiming().totalMs, 80000);
  });

  test('bloom and pours', () {
    final t = timer(bloomAndPours)..primary();
    clock.advance(const Duration(seconds: 30));
    t.primary();
    for (var i = 0; i < 2; i++) {
      clock.advance(const Duration(seconds: 30));
      t.primary();
    }
    expect(t.nextAction, TimerAction.pour);
    clock.advance(const Duration(seconds: 30));
    t.stop();
    final timing = t.toTiming();
    expect(timing.bloomEndMs, 30000);
    expect(timing.pourMs, [60000, 90000]);
    expect(timing.totalMs, 120000);
    expect(checkBrewTiming(timing).totalMs, 120000);
  });

  test('after the last pour mark the pill is Stop', () {
    final t = timer(const TimerPhases(pours: true))..primary();
    for (var i = 0; i < maxPourMarks; i++) {
      clock.advance(s2);
      expect(t.primary(), TimerEvent.poured);
    }
    expect(t.nextAction, TimerAction.stop);
    expect(t.showsStop, isFalse);
    clock.advance(s2);
    expect(t.primary(), TimerEvent.stopped);
  });

  group('tap guard', () {
    test('499 ms ignored, 500 ms accepted', () {
      final t = timer(bloomAndPours)..primary();
      clock.advance(const Duration(milliseconds: 499));
      expect(t.acceptsTap(), isFalse);
      expect(t.primary(), isNull);
      expect(t.nextAction, TimerAction.endBloom);
      clock.advance(const Duration(milliseconds: 1));
      expect(t.acceptsTap(), isTrue);
      expect(t.primary(), TimerEvent.bloomEnded);
    });

    test('stop then resume at +100 ms is ignored', () {
      final t = timer()..primary();
      clock.advance(const Duration(seconds: 5));
      t.stop();
      clock.advance(const Duration(milliseconds: 100));
      expect(t.resume(), isNull);
      expect(t.status, TimerStatus.stopped);
      expect(t.acceptsTap(), isFalse);
      clock.advance(const Duration(milliseconds: 400));
      expect(t.resume(), TimerEvent.resumed);
    });

    test('guard also covers start then stop', () {
      final t = timer()..primary();
      clock.advance(const Duration(milliseconds: 100));
      expect(t.stop(), isNull);
      expect(t.primary(), isNull);
      expect(t.status, TimerStatus.running);
    });
  });

  test('resume keeps the start and the marks', () {
    final t = timer(bloomAndPours)..primary();
    final started = t.startedAt;
    clock.advance(const Duration(seconds: 30));
    t.primary();
    clock.advance(const Duration(seconds: 30));
    t.primary();
    clock.advance(const Duration(seconds: 30));
    t.stop();
    expect(t.canResume, isTrue);
    clock.advance(const Duration(minutes: 1));
    expect(t.resume(), TimerEvent.resumed);
    expect(t.startedAt, started);
    expect(t.bloomEnd, const Duration(seconds: 30));
    expect(t.pours, [const Duration(seconds: 60)]);
    expect(t.elapsed(), const Duration(seconds: 150));
    expect(() => t.toTiming(), throwsStateError);
  });

  group('elapsed', () {
    test('wall clock ahead (device slept) wins', () {
      final t = timer()..primary();
      clock.advance(
        const Duration(seconds: 10),
        wallExtra: const Duration(seconds: 20),
      );
      expect(t.elapsed(), const Duration(seconds: 30));
    });

    test('wall clock set back: monotonic wins', () {
      final t = timer()..primary();
      clock.advance(
        const Duration(seconds: 60),
        wallBack: const Duration(seconds: 90),
      );
      expect(t.elapsed(), const Duration(seconds: 60));
    });

    test('clamps at 48 h and is zero when idle', () {
      final t = timer();
      expect(t.elapsed(), Duration.zero);
      t.primary();
      clock.advance(const Duration(hours: 60));
      expect(t.elapsed(), maxBrewTime);
    });
  });

  test('phases setter throws while running', () {
    final t = timer()..primary();
    expect(() => t.phases = bloomAndPours, throwsStateError);
    clock.advance(s2);
    t.stop();
    t.phases = bloomAndPours;
    expect(t.phases, bloomAndPours);
  });

  test('load and toTiming round-trip; loaded times cannot resume', () {
    const timing = BrewTiming(
      totalMs: 120000,
      bloomEndMs: 30000,
      pourMs: [60000, 90000],
    );
    final t = BrewTimer(clock: clock, phases: bloomAndPours, initial: timing);
    expect(t.status, TimerStatus.stopped);
    expect(t.canResume, isFalse);
    expect(t.startedAt, isNull);
    expect(t.resume(), isNull);
    expect(t.elapsed(), const Duration(seconds: 120));
    final back = t.toTiming();
    expect((back.totalMs, back.bloomEndMs), (120000, 30000));
    expect(back.pourMs, [60000, 90000]);
  });

  test('load(empty) clears to idle and Start works again', () {
    final t = timer(bloomAndPours)..primary();
    clock.advance(const Duration(seconds: 5));
    t.stop();
    t.load(const BrewTiming());
    expect(t.status, TimerStatus.idle);
    expect(t.toTiming().isEmpty, isTrue);
    expect(t.nextAction, TimerAction.start);
    clock.advance(const Duration(seconds: 1));
    expect(t.primary(), TimerEvent.started);
    expect(t.bloomEnd, isNull);
  });

  test('notifies listeners on accepted actions only', () {
    final t = timer();
    var n = 0;
    t.addListener(() => n++);
    t.primary();
    expect(n, 1);
    t.primary(); // guarded
    expect(n, 1);
  });
}
