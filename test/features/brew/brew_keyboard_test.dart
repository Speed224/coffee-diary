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
  'it': ('Avvia', 'Fine blooming', 'Versata 1', 'Ferma'),
};

void main() {
  for (final entry in _labels.entries.take(1)) {
    for (final h in [Handedness.left]) {
      testWidgets('real brew form, keyboard open: timer stays, Save hides: '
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
          expect(buttons, findsAtLeastNWidgets(1), reason: state);
          // Typing hides Save; the timer controls stay.
          expect(
            find.descendant(of: bar, matching: find.text('Save')),
            findsNothing,
            reason: state,
          );
          expect(find.byTooltip('Save'), findsNothing, reason: state);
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
        expect(find.byTooltip('Resume'), findsOneWidget); // now the outer one
        // Closing the keyboard brings Save back.
        tester.view.resetViewInsets();
        await tester.pump();
        expect(rig.button('Save'), findsOneWidget);
      });
    }
  }

  // Rita F1: h:mm:ss time must not squeeze the secondary or the pill.
}
