import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/features/brew/ui/timer/brew_timer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_brew_clock.dart';

void main() {
  late FakeBrewClock clock;
  const bloomAndPours = TimerPhases(bloom: true, pours: true);

  BrewTimer timer([TimerPhases p = const TimerPhases()]) =>
      BrewTimer(clock: clock, phases: p);

  setUp(() => clock = FakeBrewClock());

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

  group('state machine, every phase set', () {
    const sec = Duration(seconds: 1);

    test('Stop control ends a run before the bloom ended', () {
      final t = timer(bloomAndPours)..primary();
      clock.advance(const Duration(seconds: 20));
      expect(t.stop(), TimerEvent.stopped);
      final timing = t.toTiming();
      expect((timing.totalMs, timing.bloomEndMs), (20000, null));
      expect(timing.pourMs, isEmpty);
      expect(checkBrewTiming(timing).totalMs, 20000);
    });

    test('stop, primary and resume do nothing in the wrong state', () {
      final t = timer();
      expect(t.stop(), isNull);
      expect(t.resume(), isNull);
      t.primary();
      clock.advance(sec);
      t.stop();
      clock.advance(sec);
      expect(t.primary(), isNull);
      expect(t.stop(), isNull);
      expect(t.status, TimerStatus.stopped);
      expect(t.toTiming().totalMs, 1000);
    });
  });

  group('resume', () {
    test('counts the stopped gap as if Stop never happened', () {
      final t = timer(const TimerPhases(pours: true))..primary();
      clock.advance(const Duration(seconds: 10));
      t.primary();
      clock.advance(const Duration(seconds: 10));
      t.stop();
      clock.advance(const Duration(seconds: 30));
      t.resume();
      clock.advance(const Duration(seconds: 5));
      expect(t.elapsed(), const Duration(seconds: 55));
      t.primary();
      expect(t.pours, [
        const Duration(seconds: 10),
        const Duration(seconds: 55),
      ]);
      clock.advance(const Duration(seconds: 5));
      t.stop();
      expect(t.toTiming().totalMs, 60000);
    });
  });

  group('elapsed and clocks', () {});

  group('phases, load and toTiming', () {});
}
