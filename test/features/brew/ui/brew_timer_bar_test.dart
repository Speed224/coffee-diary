import 'dart:math' as math;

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
  }) : saveEnabled = true,
       clock = FakeBrewClock() {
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
    ThemeMode themeMode = ThemeMode.light,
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
      settings: AppSettings(themeMode: themeMode),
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

/// The timer button labelled [label]; icon-only ones (Save) by tooltip.
Finder _button(String label) {
  final labelled = find.ancestor(
    of: find.text(label),
    matching: find.bySubtype<FilledButton>(),
  );
  return labelled.evaluate().isNotEmpty
      ? labelled
      : find.ancestor(
          of: find.byTooltip(label),
          matching: find.byType(IconButton),
        );
}

/// Fill and text colors of the pill labelled [label].
(Color, Color) _pillColors(WidgetTester tester, String label) {
  final button = _button(label);
  final fill = tester
      .widget<Material>(
        find.descendant(of: button, matching: find.byType(Material)).first,
      )
      .color!;
  final text = DefaultTextStyle.of(tester.element(find.text(label))).style;
  return (fill, text.color!);
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

Finder _timeArea() => find.bySemanticsLabel('Edit times');

void main() {
  group('pill label sequence', () {
    testWidgets('no phases: Start, Stop, then Save', (tester) async {
      final h = _Harness();
      await h.pump(tester);
      expect(find.text('Start'), findsOneWidget);
      // The pill's icon is the large one, labelled or icon-only.
      Size pillIcon(Finder pill) => tester.getSize(
        find.descendant(of: pill, matching: find.byType(Icon)),
      );
      expect(pillIcon(_button('Start')), const Size.square(Sizes.pillIcon));
      await h.tap(tester, 'Start');
      expect(find.text('Stop'), findsOneWidget);
      expect(find.text('Start'), findsNothing);
      await h.tap(tester, 'Stop');
      expect(find.text('Stop'), findsNothing);
      expect(find.byTooltip('Save'), findsOneWidget);
      expect(pillIcon(_button('Save')), const Size.square(Sizes.pillIcon));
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
      expect(find.byTooltip('Save'), findsOneWidget);
      expect(h.timer.bloomEnd, isNotNull);
    });

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('End bloom is bloom green, then red again ($mode)', (
        tester,
      ) async {
        final h = _Harness(phases: const TimerPhases(bloom: true, pours: true));
        await h.pump(tester, themeMode: mode);
        final scheme = Theme.of(tester.element(find.text('Start'))).colorScheme;
        await h.tap(tester, 'Start');
        final (fill, text) = _pillColors(tester, 'End bloom');
        expect(fill, scheme.tertiary);
        expect(_contrast(fill, text), greaterThanOrEqualTo(4.5));
        await h.tap(tester, 'End bloom');
        expect(_pillColors(tester, 'Pour 1').$1, scheme.primary);
      });
    }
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
  });

  group('phone layout', () {
    for (final locale in ['it']) {
      for (final handedness in [Handedness.left]) {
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
                  bloom: 'Fine blooming',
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
              case Handedness.centerLeft:
                expect(small.left, greaterThan(big.right - 0.01));
                expect((big.left + small.right) / 2, lessThan(180));
              case Handedness.centerRight:
                expect(small.right, lessThan(big.left + 0.01));
                expect((small.left + big.right) / 2, greaterThan(180));
              case Handedness.right:
                expect(big.right, closeTo(360 - Spacing.m, 0.01));
                expect(small.right, lessThan(big.left + 0.01));
            }
            // The pill shows its label, or only its icon (Save).
            expect(
              tester
                  .getRect(
                    find.descendant(
                      of: _button(primary),
                      matching: find.byType(Icon),
                    ),
                  )
                  .size
                  .height,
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
