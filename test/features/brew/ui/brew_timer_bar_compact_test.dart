import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/features/brew/ui/timer/brew_timer.dart';
import 'package:coffee_diary/features/brew/ui/widgets/brew_timer_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fake_brew_clock.dart';
import '../../../helpers/pump_app.dart';

const _phone = Size(360, 640);
const _keyboard = 300.0;

/// Pumps the bar at phone size with the keyboard open and drives [timer].
Future<void> _pump(
  WidgetTester tester,
  BrewTimer timer, {
  required String locale,
  required Handedness handedness,
}) async {
  tester.view
    ..physicalSize = _phone
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(timer.dispose);
  await pumpApp(
    tester,
    Scaffold(
      body: const SizedBox.expand(),
      // Like FormPage: the bar rides above the keyboard.
      bottomNavigationBar: Builder(
        builder: (context) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: BrewTimerBar(
            timer: timer,
            save: () {},
            onEvent: (_) {},
            onEditTimes: () {},
          ),
        ),
      ),
    ),
    locale: Locale(locale),
    handedness: handedness,
  );
  tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
  addTearDown(tester.view.resetViewInsets);
  await tester.pump();
}

void main() {
  for (final locale in ['en', 'it']) {
    for (final handedness in Handedness.values) {
      testWidgets('compact bar fits and is tappable: $locale, $handedness', (
        tester,
      ) async {
        final clock = FakeBrewClock();
        final timer = BrewTimer(
          clock: clock,
          phases: const TimerPhases(bloom: true, pours: true),
        );
        await _pump(tester, timer, locale: locale, handedness: handedness);

        Future<void> check(String state) async {
          await tester.pump();
          expect(tester.takeException(), isNull, reason: state);
          final pill = find.byType(FilledButton);
          expect(pill.hitTestable(), findsOneWidget, reason: state);
          final second = find.byType(IconButton);
          if (second.evaluate().isNotEmpty) {
            expect(second.hitTestable(), findsOneWidget, reason: state);
          }
          final bar = tester.getRect(find.byType(BrewTimerBar));
          expect(bar.bottom, lessThanOrEqualTo(_phone.height - _keyboard));
          for (final f in [pill, second]) {
            for (final e in f.evaluate()) {
              final r = tester.getRect(find.byWidget(e.widget));
              expect(r.left, greaterThanOrEqualTo(0), reason: state);
              expect(r.right, lessThanOrEqualTo(_phone.width), reason: state);
            }
          }
        }

        Future<void> tapPill() async {
          clock.advance(const Duration(milliseconds: 600));
          await tester.pump(const Duration(milliseconds: 600));
          await tester.tap(find.byType(FilledButton));
          await tester.pump();
        }

        await check('idle');
        await tapPill(); // start -> bloom
        await check('bloom');
        await tapPill(); // end bloom -> pour
        await check('pour');
        clock.advance(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.tap(find.byType(IconButton)); // stop
        await tester.pump();
        await check('stopped');
      });
    }
  }
}
