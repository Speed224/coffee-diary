import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:coffee_diary/features/brew/ui/timer/brew_timer.dart';
import 'package:coffee_diary/features/brew/ui/widgets/brew_timeline.dart';
import 'package:coffee_diary/features/brew/ui/widgets/brew_timer_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_brew_clock.dart';
import '../../../helpers/pump_app.dart';

const _gap = Duration(milliseconds: 600);

/// A real timer on a fake clock, hosted in a bar that records its callbacks.
class _Harness {
  _Harness({
    TimerPhases phases = const TimerPhases(),
    BrewTiming initial = const BrewTiming(),
    this.saveEnabled = true,
  }) : clock = FakeBrewClock() {
    timer = BrewTimer(clock: clock, phases: phases, initial: initial);
  }

  final FakeBrewClock clock;
  late final BrewTimer timer;
  final events = <TimerEvent>[];
  int saves = 0;
  int edits = 0;
  bool saveEnabled;

  Future<void> pump(
    WidgetTester tester, {
    String? locale,
    Handedness handedness = Handedness.right,
  }) async {
    addTearDown(timer.dispose);
    await pumpApp(
      tester,
      Scaffold(
        body: const SizedBox.expand(),
        bottomNavigationBar: BrewTimerBar(
          timer: timer,
          save: saveEnabled ? () => saves++ : null,
          onEvent: events.add,
          onEditTimes: () => edits++,
        ),
      ),
      locale: locale == null ? null : Locale(locale),
      handedness: handedness,
    );
  }

  /// Moves the fake clock past the tap guard, then lets the ticker run.
  Future<void> wait(WidgetTester tester, [Duration by = _gap]) async {
    clock.advance(by);
    await tester.pump(by);
  }

  /// Taps the button labelled [label] after leaving the guard window.
  Future<void> tap(WidgetTester tester, String label) async {
    await wait(tester);
    await tester.tap(find.text(label));
    await tester.pump();
  }
}

Finder _button(String label) => find.ancestor(
  of: find.text(label),
  matching: find.bySubtype<FilledButton>(),
);

Finder _timeArea() => find.bySemanticsLabel('Edit times');

void main() {
  group('pill label sequence', () {
    testWidgets('no phases: Start, Stop, then Save', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      expect(find.text('Start'), findsOneWidget);
      await h.tap(tester, 'Start');
      expect(find.text('Stop'), findsOneWidget);
      expect(find.text('Start'), findsNothing);
      await h.tap(tester, 'Stop');
      expect(find.text('Stop'), findsNothing);
      expect(find.text('Save'), findsOneWidget);
      expect(h.events, [TimerEvent.started, TimerEvent.stopped]);
    });

    testWidgets('bloom: Start, End bloom, Stop, Save', (tester) async {
      final h = _Harness(phases: const TimerPhases(bloom: true));
      await h.pump(tester);
      await h.tap(tester, 'Start');
      expect(find.text('End bloom'), findsOneWidget);
      await h.tap(tester, 'End bloom');
      expect(find.text('Stop'), findsOneWidget);
      await h.tap(tester, 'Stop');
      expect(find.text('Save'), findsOneWidget);
      expect(h.timer.bloomEnd, isNotNull);
    });

    testWidgets('pours: Pour 1, Pour 2, ... and Stop is secondary', (
      tester,
    ) async {
      final h = _Harness(phases: const TimerPhases(pours: true));
      await h.pump(tester);
      await h.tap(tester, 'Start');
      expect(find.text('Pour 1'), findsOneWidget);
      expect(find.text('Stop'), findsOneWidget, reason: 'secondary Stop');
      await h.tap(tester, 'Pour 1');
      expect(find.text('Pour 2'), findsOneWidget);
      expect(find.text('Stop'), findsOneWidget);
      await h.tap(tester, 'Pour 2');
      expect(find.text('Pour 3'), findsOneWidget);
      await h.tap(tester, 'Stop');
      expect(find.text('Save'), findsOneWidget);
      expect(h.timer.pours, hasLength(2));
    });

    testWidgets('bloom and pours: End bloom, then Pour 1', (tester) async {
      final h = _Harness(phases: const TimerPhases(bloom: true, pours: true));
      await h.pump(tester);
      await h.tap(tester, 'Start');
      expect(find.text('End bloom'), findsOneWidget);
      expect(find.text('Stop'), findsOneWidget);
      await h.tap(tester, 'End bloom');
      expect(find.text('Pour 1'), findsOneWidget);
      await h.tap(tester, 'Pour 1');
      expect(find.text('Pour 2'), findsOneWidget);
    });

    testWidgets('after the last allowed pour the pill is Stop again', (
      tester,
    ) async {
      final h = _Harness(phases: const TimerPhases(pours: true));
      await h.pump(tester);
      await h.tap(tester, 'Start');
      for (var i = 1; i <= maxPourMarks; i++) {
        await h.tap(tester, 'Pour $i');
      }
      expect(_button('Pour ${maxPourMarks + 1}'), findsNothing);
      expect(find.text('Stop'), findsOneWidget);
      expect(h.timer.pours, hasLength(maxPourMarks));
    });

    testWidgets('Italian labels', (tester) async {
      final h = _Harness(phases: const TimerPhases(bloom: true, pours: true));
      await h.pump(tester, locale: 'it');
      await h.tap(tester, 'Avvia');
      expect(find.text('Fine pre-infusione'), findsOneWidget);
      expect(find.text('Ferma'), findsOneWidget);
      await h.tap(tester, 'Fine pre-infusione');
      expect(find.text('Versata 1'), findsOneWidget);
      await h.tap(tester, 'Ferma');
      expect(find.text('Salva'), findsOneWidget);
      expect(find.text('Riprendi'), findsOneWidget);
    });
  });

  group('secondary button', () {
    testWidgets('idle: Save beside Start', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      expect(find.text('Start'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
    });

    testWidgets('running without a next mark: no secondary at all', (
      tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);
      await h.tap(tester, 'Start');
      expect(find.bySubtype<FilledButton>(), findsOneWidget);
      expect(find.text('Save'), findsNothing);
      expect(find.text('Resume'), findsNothing);
    });

    testWidgets('stopped after a live run: Save pill plus Resume', (
      tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);
      await h.tap(tester, 'Start');
      await h.tap(tester, 'Stop');
      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Resume'), findsOneWidget);
      await h.tap(tester, 'Resume');
      expect(h.timer.status, TimerStatus.running);
      expect(h.events.last, TimerEvent.resumed);
      expect(find.text('Resume'), findsNothing);
      expect(find.text('Stop'), findsOneWidget);
    });

    testWidgets('loaded (stored) times: Save only, no Resume', (tester) async {
      final h = _Harness(initial: const BrewTiming(totalMs: 28000));
      await h.pump(tester);
      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Resume'), findsNothing);
      expect(find.bySubtype<FilledButton>(), findsOneWidget);
      expect(find.text('0:28'), findsOneWidget);
    });
  });

  group('tap guard and Save gating', () {
    testWidgets('a rapid double tap is one action', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await tester.tap(find.text('Start'));
      await tester.pump();
      // Same fake instant: the Stop pill now sits where Start was.
      await tester.tap(find.text('Stop'));
      await tester.pump();
      expect(h.events, [TimerEvent.started]);
      expect(h.timer.status, TimerStatus.running);
    });

    testWidgets('a tap just after the guard window is accepted', (
      tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);
      await tester.tap(find.text('Start'));
      await tester.pump();
      await h.wait(tester, const Duration(milliseconds: 499));
      await tester.tap(find.text('Stop'));
      await tester.pump();
      expect(h.events, [TimerEvent.started]);
      await h.wait(tester, const Duration(milliseconds: 1));
      await tester.tap(find.text('Stop'));
      await tester.pump();
      expect(h.events, [TimerEvent.started, TimerEvent.stopped]);
    });

    testWidgets('Save runs the callback when not guarded', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(h.saves, 1);
      expect(h.events, isEmpty);
    });

    testWidgets('Save right after a timer tap is swallowed by the guard', (
      tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);
      await tester.tap(find.text('Start'));
      await tester.pump();
      await h.wait(tester);
      await tester.tap(find.text('Stop'));
      await tester.pump();
      expect(h.timer.status, TimerStatus.stopped);
      await tester.tap(find.text('Save')); // same instant as Stop
      await tester.pump();
      expect(h.saves, 0);
      await h.wait(tester);
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(h.saves, 1);
    });

    testWidgets('save == null disables every Save button', (tester) async {
      final h = _Harness(saveEnabled: false);
      await h.pump(tester);
      expect(tester.widget<FilledButton>(_button('Save')).onPressed, isNull);
      await tester.tap(find.text('Save'), warnIfMissed: false);
      expect(h.saves, 0);
      // Start stays enabled.
      expect(
        tester.widget<FilledButton>(_button('Start')).onPressed,
        isNotNull,
      );
      await h.tap(tester, 'Start');
      await h.tap(tester, 'Stop');
      // Stopped: the pill is Save and is disabled too.
      expect(tester.widget<FilledButton>(_button('Save')).onPressed, isNull);
    });

    testWidgets('buttons do not give system feedback', (tester) async {
      final h = _Harness(phases: const TimerPhases(pours: true));
      await h.pump(tester);
      final styleOf = {
        for (final label in ['Start', 'Save'])
          label: tester.widget<FilledButton>(_button(label)).style,
      };
      for (final s in styleOf.values) {
        expect(s?.enableFeedback, isFalse);
      }
      await h.tap(tester, 'Start');
      for (final label in ['Pour 1', 'Stop']) {
        expect(
          tester.widget<FilledButton>(_button(label)).style?.enableFeedback,
          isFalse,
        );
      }
    });
  });

  group('time area', () {
    testWidgets('is tappable and labelled when not running', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      expect(_timeArea(), findsOneWidget);
      expect(find.text('Tap to enter times'), findsOneWidget);
      await tester.tap(find.text('0:00'));
      await tester.pump();
      expect(h.edits, 1);
    });

    testWidgets('is not tappable while running', (tester) async {
      final h = _Harness(phases: const TimerPhases(bloom: true));
      await h.pump(tester);
      await h.tap(tester, 'Start');
      expect(_timeArea(), findsNothing);
      expect(find.text('Blooming'), findsOneWidget);
      await tester.tap(find.text('0:00'), warnIfMissed: false);
      await tester.pump();
      expect(h.edits, 0);
    });

    testWidgets('is tappable again after stop, with the marks as caption', (
      tester,
    ) async {
      final h = _Harness(phases: const TimerPhases(bloom: true, pours: true));
      await h.pump(tester);
      await h.tap(tester, 'Start');
      await h.wait(tester, const Duration(seconds: 30));
      await h.tap(tester, 'End bloom');
      await h.wait(tester, const Duration(seconds: 15));
      await h.tap(tester, 'Pour 1');
      await h.wait(tester, const Duration(seconds: 15));
      await h.tap(tester, 'Stop');
      expect(_timeArea(), findsOneWidget);
      expect(find.textContaining('Blooming'), findsOneWidget);
      expect(find.textContaining('Pour 1'), findsWidgets);
      expect(find.text('Brewing'), findsNothing);
      await tester.tap(find.byType(InkWell).first);
      await tester.pump();
      expect(h.edits, 1);
    });

    testWidgets('caption says Brewing while running with no mark', (
      tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);
      await h.tap(tester, 'Start');
      expect(find.text('Brewing'), findsOneWidget);
    });
  });

  group('ticker', () {
    testWidgets('redraws only when the shown second changes', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      await h.tap(tester, 'Start');
      final before = tester.widget<Text>(find.text('0:00'));
      await h.wait(tester, const Duration(milliseconds: 100));
      await h.wait(tester, const Duration(milliseconds: 100));
      expect(
        identical(tester.widget<Text>(find.text('0:00')), before),
        isTrue,
        reason: 'no rebuild inside the same second',
      );
      await h.wait(tester, const Duration(seconds: 1));
      expect(find.text('0:00'), findsNothing);
      expect(find.text('0:01'), findsOneWidget);
      await h.wait(tester, const Duration(seconds: 70));
      expect(find.text('1:11'), findsOneWidget);
    });

    testWidgets('stopping freezes the display and stops the ticker', (
      tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);
      await h.tap(tester, 'Start');
      await h.wait(tester, const Duration(seconds: 5));
      await h.tap(tester, 'Stop');
      final shown = tester.widget<Text>(find.text('0:05'));
      await h.wait(tester, const Duration(seconds: 10));
      expect(identical(tester.widget<Text>(find.text('0:05')), shown), isTrue);
      expect(tester.hasRunningAnimations, isFalse);
      // No frames are scheduled once the ticker is off.
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('a timer swapped in rewires the bar', (tester) async {
      final first = _Harness();
      final other = BrewTimer(
        clock: FakeBrewClock(),
        phases: const TimerPhases(),
        initial: const BrewTiming(totalMs: 90000),
      );
      addTearDown(other.dispose);
      addTearDown(first.timer.dispose);
      final current = ValueNotifier(first.timer);
      await pumpApp(
        tester,
        Scaffold(
          bottomNavigationBar: ValueListenableBuilder(
            valueListenable: current,
            builder: (_, timer, _) => BrewTimerBar(
              timer: timer,
              save: () {},
              onEvent: (_) {},
              onEditTimes: () {},
            ),
          ),
        ),
      );
      expect(find.text('0:00'), findsOneWidget);
      current.value = other;
      await tester.pump();
      expect(find.text('1:30'), findsOneWidget);
      // The old timer no longer drives the bar.
      first.timer.load(const BrewTiming(totalMs: 5000));
      await tester.pump();
      expect(find.text('1:30'), findsOneWidget);
    });
  });

  group('phone layout', () {
    for (final locale in ['en', 'it']) {
      for (final handedness in Handedness.values) {
        testWidgets('$locale $handedness at 360x640', (tester) async {
          usePhoneView(tester);
          final h = _Harness(
            phases: const TimerPhases(bloom: true, pours: true),
          );
          await h.pump(tester, locale: locale, handedness: handedness);
          final labels = locale == 'en'
              ? (
                  start: 'Start',
                  bloom: 'End bloom',
                  stop: 'Stop',
                  save: 'Save',
                  resume: 'Resume',
                )
              : (
                  start: 'Avvia',
                  bloom: 'Fine pre-infusione',
                  stop: 'Ferma',
                  save: 'Salva',
                  resume: 'Riprendi',
                );

          void check(String primary, String secondary) {
            expect(tester.takeException(), isNull);
            final bar = tester.getRect(find.byType(BrewTimerBar));
            expect(bar.height, lessThanOrEqualTo(200));
            expect(bar.width, 360);
            final big = tester.getRect(_button(primary));
            final small = tester.getRect(_button(secondary));
            expect(big.height, greaterThanOrEqualTo(Sizes.timerHeight));
            expect(small.height, greaterThanOrEqualTo(Sizes.minTouch));
            expect(big.left, greaterThanOrEqualTo(0));
            expect(big.right, lessThanOrEqualTo(360));
            expect(small.left, greaterThanOrEqualTo(0));
            expect(small.right, lessThanOrEqualTo(360));
            expect(big.overlaps(small), isFalse);
            switch (handedness) {
              case Handedness.left:
                expect(big.left, closeTo(Spacing.m, 0.01));
                expect(small.left, greaterThan(big.right - 0.01));
              case Handedness.center:
                expect(small.right, lessThan(big.left + 0.01));
                expect(
                  (small.left + big.right) / 2,
                  closeTo(180, 0.01),
                  reason: 'pair is centered',
                );
              case Handedness.right:
                expect(big.right, closeTo(360 - Spacing.m, 0.01));
                expect(small.right, lessThan(big.left + 0.01));
            }
            expect(
              tester.getRect(find.text(primary)).size.height,
              greaterThan(0),
            );
          }

          check(labels.start, labels.save);
          await h.tap(tester, labels.start);
          check(labels.bloom, labels.stop);
          await h.tap(tester, labels.bloom);
          await h.wait(tester, const Duration(minutes: 61));
          await h.tap(tester, labels.stop);
          check(labels.save, labels.resume);
        });
      }
    }

    testWidgets('a long caption of many marks does not overflow', (
      tester,
    ) async {
      usePhoneView(tester);
      final h = _Harness(
        phases: const TimerPhases(bloom: true, pours: true),
        initial: BrewTiming(
          totalMs: 3 * 3600 * 1000,
          bloomEndMs: 30000,
          pourMs: [for (var i = 1; i <= 12; i++) i * 20000],
        ),
      );
      await h.pump(tester, locale: 'it');
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(BrewTimerBar)).height, lessThan(201));
      expect(find.text('3:00:00'), findsOneWidget);
    });
  });

  group('timeline', () {
    testWidgets('replaces the marks caption: phase label, then the strip', (
      tester,
    ) async {
      final h = _Harness(phases: const TimerPhases(bloom: true, pours: true));
      await h.pump(tester);
      expect(find.text('Tap to enter times'), findsOneWidget);
      expect(find.byType(BrewTimeline), findsNothing);
      await h.tap(tester, 'Start');
      expect(find.text('Blooming'), findsOneWidget);
      await h.tap(tester, 'End bloom');
      await h.tap(tester, 'Pour 1');
      expect(find.byType(BrewTimeline), findsOneWidget);
      expect(find.textContaining('Pour 1'), findsWidgets);
      await h.tap(tester, 'Stop');
      expect(find.byType(BrewTimeline), findsOneWidget);
      expect(find.textContaining('Total '), findsOneWidget);
    });
  });
}
