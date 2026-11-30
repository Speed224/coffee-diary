import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/features/brew/ui/widgets/brew_timer_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';

const _keyboard = 300.0;
const _screen = Size(360, 640);

/// Start, bloom and pour labels per language.
const _labels = {
  'en': ('Start', 'End bloom', 'Pour 1', 'Stop'),
  'it': ('Avvia', 'Fine pre-infusione', 'Versata 1', 'Ferma'),
};

void main() {
  for (final entry in _labels.entries) {
    for (final h in Handedness.values) {
      testWidgets('real brew form, keyboard open, timer running: '
          '${entry.key} $h', (tester) async {
        final (start, bloom, pour, stop) = entry.value;
        final rig = await BrewRig.pump(
          tester,
          phone: true,
          settings: AppSettings(locale: Locale(entry.key), handedness: h),
        );
        await rig.openNewBrew();
        tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
        addTearDown(tester.view.resetViewInsets);
        await tester.pump();

        Future<void> check(String state) async {
          await tester.pump();
          expect(tester.takeException(), isNull, reason: state);
          final bar = find.byType(BrewTimerBar);
          final buttons = find.descendant(
            of: bar,
            matching: find.bySubtype<ButtonStyleButton>(),
          );
          expect(buttons, findsAtLeastNWidgets(2), reason: state);
          for (final b in buttons.evaluate()) {
            final f = find.byWidget(b.widget);
            expect(f.hitTestable(), findsOneWidget, reason: state);
            final r = tester.getRect(f);
            expect(r.bottom, lessThanOrEqualTo(_screen.height - _keyboard));
            expect(r.left, greaterThanOrEqualTo(0));
            expect(r.right, lessThanOrEqualTo(_screen.width));
          }
          expect(
            tester.getRect(bar).bottom,
            lessThanOrEqualTo(_screen.height - _keyboard),
            reason: state,
          );
        }

        await check('idle');
        await rig.tapTimer(start);
        await check('running, bloom');
        expect(rig.button(bloom), findsOneWidget);
        expect(find.byTooltip(stop), findsOneWidget); // icon-only secondary
        await rig.tapTimer(bloom, after: const Duration(seconds: 30));
        await check('running, pour');
        expect(rig.button(pour), findsOneWidget);
        // The secondary Stop is a real, tappable control above the keyboard.
        rig.clock.advance(const Duration(seconds: 20));
        await tester.pump(const Duration(seconds: 20));
        await tester.tap(find.byTooltip(stop));
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull);
        expect(rig.awake.isOn, isFalse);
        await check('stopped');
      });
    }
  }

  // Rita F1: h:mm:ss time must not squeeze the secondary or the pill.
  for (final entry in _labels.entries) {
    for (final h in Handedness.values) {
      for (final scale in const [1.0, 1.3]) {
        testWidgets('timer past 1 h, keyboard open: '
            '${entry.key} $h x$scale', (tester) async {
          final (start, bloom, pour, stop) = entry.value;
          final rig = await BrewRig.pump(
            tester,
            phone: true,
            settings: AppSettings(locale: Locale(entry.key), handedness: h),
          );
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await rig.openNewBrew();
          tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
          addTearDown(tester.view.resetViewInsets);
          await tester.pump();

          await rig.tapTimer(start);
          await rig.tapTimer(bloom, after: const Duration(seconds: 30));
          const long = Duration(hours: 1, minutes: 2, seconds: 3);
          rig.clock.advance(long);
          await tester.pump(long);
          expect(find.textContaining(RegExp(r'^1:0\d:\d\d')), findsWidgets);

          expect(tester.takeException(), isNull);
          for (final f in [find.byTooltip(stop), rig.button(pour)]) {
            expect(f, findsOneWidget);
            expect(f.hitTestable(), findsOneWidget);
            final r = tester.getRect(f);
            expect(r.width, greaterThanOrEqualTo(48 - 1e-6));
            expect(r.height, greaterThanOrEqualTo(48 - 1e-6));
            expect(r.left, greaterThanOrEqualTo(0));
            expect(r.right, lessThanOrEqualTo(_screen.width));
            expect(r.bottom, lessThanOrEqualTo(_screen.height - _keyboard));
          }
        });
      }
    }
  }
}
