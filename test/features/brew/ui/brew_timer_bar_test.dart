import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/crossed_icon.dart';
import 'package:coffee_diary/core/ui/icon_action_button.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:coffee_diary/features/brew/ui/timer/brew_timer.dart';
import 'package:coffee_diary/features/brew/ui/widgets/brew_timeline.dart';
import 'package:coffee_diary/features/brew/ui/widgets/brew_timer_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_brew_clock.dart';
import '../../../helpers/pump_app.dart';

const _bloomPours = TimerPhases(bloom: true, pours: true);

/// A real timer on a fake clock, hosted in a bar that records its callbacks.
class _Harness {
  _Harness({
    TimerPhases phases = const TimerPhases(),
    BrewTiming initial = const BrewTiming(),
  }) : clock = FakeBrewClock() {
    timer = BrewTimer(clock: clock, phases: phases, initial: initial);
  }

  final FakeBrewClock clock;
  late final BrewTimer timer;
  final events = <TimerEvent>[];
  int saves = 0;
  int edits = 0;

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
          save: () => saves++,
          onEvent: events.add,
          onEditTimes: () => edits++,
        ),
      ),
      settings: const AppSettings(),
      locale: locale == null ? null : Locale(locale),
      handedness: handedness,
    );
  }

  /// Moves the fake clock by [s] seconds (past the tap guard), then taps the
  /// button named [label] (every timer button is icon-only, R8).
  Future<void> tap(WidgetTester tester, String label, [int s = 5]) async {
    clock.advance(Duration(seconds: s));
    await tester.pump(Duration(seconds: s));
    await tester.tap(find.byTooltip(label));
    await tester.pump();
  }
}

/// The button named [label] (its tooltip).
Finder _button(String label) =>
    find.ancestor(of: find.byTooltip(label), matching: find.byType(IconButton));

/// The glyph of the button named [label], and whether it is slashed.
(IconData, bool) _glyph(WidgetTester tester, String label) {
  final button = _button(label);
  final crossed = find.descendant(
    of: button,
    matching: find.byType(CrossedIcon),
  );
  if (crossed.evaluate().isNotEmpty) {
    return (tester.widget<CrossedIcon>(crossed).icon, true);
  }
  final icon = find.descendant(of: button, matching: find.byType(Icon));
  return (tester.widget<Icon>(icon).icon!, false);
}

/// The fill the button named [label] asks for; null = the theme's primary.
Color? _fill(WidgetTester tester, String label) => tester
    .widget<IconButton>(_button(label))
    .style
    ?.backgroundColor
    ?.resolve({});

/// Tooltips of the bar's buttons, left to right.
List<String> _row(WidgetTester tester) {
  final tips = find.descendant(
    of: find.byType(BrewTimerBar),
    matching: find.byType(IconActionButton),
  );
  final buttons = tips.evaluate().toList()
    ..sort(
      (a, b) => tester
          .getCenter(find.byWidget(a.widget))
          .dx
          .compareTo(tester.getCenter(find.byWidget(b.widget)).dx),
    );
  return [for (final e in buttons) (e.widget as IconActionButton).label!];
}

void main() {
  testWidgets('bloom method: icons, tooltips and the sequence; Pause, Undo '
      'and Reset with a confirm', (tester) async {
    final h = _Harness(phases: _bloomPours);
    await h.pump(tester);
    final scheme = Theme.of(tester.element(find.byType(BrewTimerBar)))
        .colorScheme;
    // Right hand: the big button on the right, Save beside it.
    expect(_row(tester), ['Save', 'Start timer']);
    expect(_glyph(tester, 'Start timer'), (Icons.local_florist, false));
    expect(_fill(tester, 'Start timer'), scheme.tertiary);

    // Each step: the big button's next action, its glyph and its colour.
    for (final (label, icon, crossed, green) in [
      ('Start timer', Icons.local_florist, false, true),
      ('End pour', Icons.format_color_reset, false, true),
      ('End blooming', Icons.local_florist, true, true),
      ('Start pour', Icons.water_drop, false, false),
      ('End pour', Icons.format_color_reset, false, false),
      ('Start pour', Icons.water_drop, false, false),
    ]) {
      expect(_glyph(tester, label), (icon, crossed), reason: label);
      expect(
        _fill(tester, label),
        green ? scheme.tertiary : null,
        reason: label,
      );
      // The small skip-ahead shows for End bloom and End pour of a pour,
      // never for the bloom water.
      if (label == 'End blooming' || (label == 'End pour' && !green)) {
        expect(_row(tester), contains('Start pour'), reason: label);
      } else if (label != 'Start pour') {
        expect(find.byTooltip('Start pour'), findsNothing, reason: label);
      }
      await h.tap(tester, label);
    }
    // Running: big button, skip-ahead, Pause, Undo; no Reset.
    expect(_row(tester), ['Undo last tap', 'Pause', 'Start pour', 'End pour']);
    expect(find.byType(BrewTimeline), findsOneWidget);

    // The skip-ahead closes pour 2 at the same instant and starts pour 3.
    await h.tap(tester, 'Start pour');
    expect(h.timer.marks.pours.skip(1), const [
      PourInterval(25000, 30000),
      PourInterval(30000),
    ]);

    // Pause closes the open pour; the bar offers Save, Resume, Undo, Reset.
    await h.tap(tester, 'Pause');
    expect(_row(tester), ['Reset timer', 'Undo last tap', 'Resume', 'Save']);
    expect(_glyph(tester, 'Save'), (saveIcon, false));
    expect(h.timer.toTiming().pours.last.endMs, 35000);
    expect(find.text('0:35'), findsOneWidget);

    // Undo of Pause runs again as if it never happened: no Reset there.
    await h.tap(tester, 'Undo last tap');
    expect(h.timer.status, TimerStatus.running);
    expect(find.byTooltip('Reset timer'), findsNothing);
    await h.tap(tester, 'Pause');

    // Reset asks first; Cancel keeps everything.
    await h.tap(tester, 'Reset timer');
    expect(find.text('Reset the timer?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(h.timer.status, TimerStatus.paused);
    await h.tap(tester, 'Reset timer', 1);
    await tester.tap(find.widgetWithText(FilledButton, 'Reset timer'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(h.timer.status, TimerStatus.idle);
    expect(_row(tester), ['Save', 'Start timer']);
    expect(h.events, [
      TimerEvent.started,
      TimerEvent.pourEnded,
      TimerEvent.bloomEnded,
      TimerEvent.pourStarted,
      TimerEvent.pourEnded,
      TimerEvent.pourStarted,
      TimerEvent.pourStarted, // skip-ahead
      TimerEvent.paused,
      TimerEvent.undone,
      TimerEvent.paused,
      TimerEvent.reset,
    ]);
  });

  testWidgets('no pours: play, Pause on the big button, then Save', (
    tester,
  ) async {
    final h = _Harness();
    await h.pump(tester);
    expect(_glyph(tester, 'Start timer'), (Icons.play_arrow, false));
    await h.tap(tester, 'Start timer');
    // Pause is the big button, so there is no second Pause; no skip-ahead.
    expect(_row(tester), ['Undo last tap', 'Pause']);
    await h.tap(tester, 'Pause');
    await h.tap(tester, 'Save', 1);
    expect(h.saves, 1);
    // Not running: the time opens the edit-times page.
    await tester.tap(find.text('0:05'));
    expect(h.edits, 1);
  });

  testWidgets('phone size: Italian, left hand, at 360x640 the bar stays '
      'within 210 dp and every button fits', (tester) async {
    usePhoneView(tester);
    final h = _Harness(phases: _bloomPours);
    await h.pump(tester, locale: 'it', handedness: Handedness.left);

    void check(List<String> labels) {
      expect(tester.takeException(), isNull);
      final bar = tester.getRect(find.byType(BrewTimerBar));
      expect(bar.height, lessThanOrEqualTo(210));
      // Left hand: the big button at the left edge, the rest inwards.
      expect(_row(tester), labels);
      final rects = [for (final l in labels) tester.getRect(find.byTooltip(l))];
      expect(rects.first.left, closeTo(Spacing.edgeSafe, 0.01));
      expect(rects.first.height, greaterThanOrEqualTo(Sizes.timerHeight));
      for (var i = 0; i < rects.length; i++) {
        expect(rects[i].right, lessThanOrEqualTo(360));
        expect(rects[i].height, greaterThanOrEqualTo(Sizes.minTouch));
        if (i > 0) expect(rects[i].left, greaterThan(rects[i - 1].right));
      }
    }

    check(['Avvia timer', 'Salva']);
    await h.tap(tester, 'Avvia timer');
    await h.tap(tester, 'Fine versata');
    await h.tap(tester, 'Fine blooming');
    await h.tap(tester, 'Inizia versata', 3600);
    // Running with the skip-ahead: four buttons.
    check(['Fine versata', 'Inizia versata', 'Pausa', 'Annulla ultimo tocco']);
    await h.tap(tester, 'Pausa');
    check(['Salva', 'Riprendi', 'Annulla ultimo tocco', 'Azzera timer']);
  });

  // Owner, rc.13: a loaded brew has no compact button, and the time alone
  // filled the space above the keyboard (the form went blank).
  for (final (name, initial) in [
    ('new', const BrewTiming()),
    ('loaded, total only', const BrewTiming(totalMs: 196000)),
    (
      'loaded, bloom and pours',
      const BrewTiming(
        totalMs: 196000,
        bloomPourEndMs: 10000,
        bloomPourGrams: 40,
        bloomEndMs: 40000,
        pours: [PourInterval(45000, 70000, 110)],
      ),
    ),
  ]) {
    testWidgets('keyboard open, $name: the compact bar keeps its budget', (
      tester,
    ) async {
      usePhoneView(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      final h = _Harness(phases: _bloomPours, initial: initial);
      await h.pump(tester, locale: 'it');
      final bar = tester.getRect(find.byType(BrewTimerBar));
      expect(tester.takeException(), isNull);
      expect(bar.height, lessThanOrEqualTo(80));
    });
  }
}
