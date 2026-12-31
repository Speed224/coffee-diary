import 'package:coffee_diary/core/brew/pour_interval.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/features/brew/ui/widgets/brew_timer_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';
import '../../helpers/equipment_ui.dart';
import '../../helpers/pump_app.dart';

const _keyboard = 300.0;
const _screen = Size(360, 640);

/// Start, end pour, end bloom and pause per language.
const _labels = {
  'en': ('Start timer', 'End pour', 'End blooming', 'Pause'),
  'it': ('Avvia timer', 'Fine versata', 'Fine blooming', 'Pausa'),
};

void main() {
  for (final entry in _labels.entries.take(1)) {
    for (final h in [Handedness.left]) {
      testWidgets('real brew form, keyboard open: timer or Save stays: '
          '${entry.key} $h', (tester) async {
        final (start, endPour, bloom, pause) = entry.value;
        final rig = await BrewRig.pump(
          tester,
          phone: true,
          settings: AppSettings(locale: Locale(entry.key), handedness: h),
        );
        await rig.openNewBrew();
        tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
        addTearDown(tester.view.resetViewInsets);
        await tester.pump();

        Future<void> check(String state, {required bool save}) async {
          await tester.pump();
          expect(tester.takeException(), isNull, reason: state);
          final bar = find.byType(BrewTimerBar);
          final buttons = find.descendant(
            of: bar,
            matching: find.bySubtype<ButtonStyleButton>(),
          );
          expect(buttons, findsAtLeastNWidgets(1), reason: state);
          // Save and Close keyboard, except while the timer runs (R25).
          for (final name in ['Save', 'Close keyboard']) {
            expect(
              find.byTooltip(name),
              save ? findsOneWidget : findsNothing,
              reason: '$state: $name',
            );
          }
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

        await check('idle', save: true);
        expect(rig.button(start), findsOneWidget);
        await rig.tapTimer(start);
        await check('running, bloom water', save: false);
        expect(rig.button(endPour), findsOneWidget);
        expect(find.byTooltip(pause), findsOneWidget);
        await rig.tapTimer(endPour, after: const Duration(seconds: 10));
        await check('running, bloom', save: false);
        expect(rig.button(bloom), findsOneWidget);
        // Pause is a real, tappable control above the keyboard.
        await rig.tapTimer(pause, after: const Duration(seconds: 20));
        expect(tester.takeException(), isNull);
        expect(rig.awake.isOn, isFalse);
        await check('paused', save: true);
        // Closing the keyboard brings the other timer controls back.
        expect(find.byTooltip('Resume'), findsNothing);
        tester.view.resetViewInsets();
        await tester.pump();
        expect(rig.button('Save'), findsOneWidget);
        expect(find.byTooltip('Resume'), findsOneWidget);
      });
    }
  }

  // Rita F1: h:mm:ss time must not squeeze the secondary or the pill.

  // Owner, rc.13: editing a timed brew and tapping "Caffè in tazza" left a
  // blank page with only "3:16". A loaded (paused, not live) timer has no
  // compact button, so the time cell alone was the bar and its Center took
  // every dp above the keyboard; the body got 0 height.
  const owner = Size(412, 915);
  const ownerKeyboard = 330.0;
  for (final (h, pours) in [
    (Handedness.right, true),
    (Handedness.left, true),
    (Handedness.right, false),
  ]) {
    testWidgets('edit a timed brew, keyboard on the yield: form stays '
        '(it, $h, pours: $pours)', (tester) async {
      await BrewRig.pump(
        tester,
        settings: AppSettings(locale: const Locale('it'), handedness: h),
        seed: (fx) async {
          final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
          await fx.brew(
            lot,
            16,
            water: 260,
            beverage: 220,
            brewedAt: DateTime.now(),
            totalTimeMs: 196000,
            bloomPourEndMs: pours ? 10000 : null,
            bloomPourGrams: pours ? 40 : null,
            bloomEndMs: pours ? 40000 : null,
            pours: pours
                ? const [
                    PourInterval(45000, 70000, 110),
                    PourInterval(90000, 115000, 110),
                  ]
                : const [],
          );
        },
      );
      useTallView(tester, size: owner);
      await tester.pumpAndSettle();
      await tapText(tester, 'Kenya');
      await appBarAction(tester, 'Modifica');
      expect(find.text('Modifica estrazione'), findsOneWidget);

      final yieldField = fieldOf('Caffè in tazza');
      await tester.ensureVisible(yieldField);
      await tester.pumpAndSettle();
      await tester.showKeyboard(yieldField);
      tester.view.viewInsets = const FakeViewPadding(bottom: ownerKeyboard);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // The compact bar keeps its 72 dp budget, right above the keyboard.
      final bar = tester.getRect(find.byType(BrewTimerBar));
      expect(bar.height, lessThanOrEqualTo(80));
      expect(bar.bottom, lessThanOrEqualTo(owner.height - ownerKeyboard));
      expect(find.text('3:16'), findsOneWidget);
      // App bar and the focused field are on screen, above the bar.
      final appBar = tester.getRect(find.byType(AppBar));
      expect(appBar.height, greaterThan(0));
      expect(find.text('Modifica estrazione').hitTestable(), findsOneWidget);
      await tester.ensureVisible(yieldField);
      await tester.pumpAndSettle();
      final field = tester.getRect(yieldField);
      expect(field.top, greaterThanOrEqualTo(appBar.bottom));
      expect(field.bottom, lessThanOrEqualTo(bar.top));
      expect(yieldField.hitTestable(), findsOneWidget);
    });
  }
}
