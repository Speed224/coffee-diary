import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/features/brew/ui/brew_times_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/equipment_ui.dart';
import '../../../helpers/pump_app.dart';

Future<void> _pump(WidgetTester tester, {BrewTiming? initial}) async {
  usePhoneView(tester);
  await pumpApp(
    tester,
    Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<BrewTiming>(
            builder: (_) => BrewTimesPage(
              initial: initial ?? const BrewTiming(),
              phases: const TimerPhases(bloom: true, pours: true),
            ),
          ),
        ),
        child: const Text('open'),
      ),
    ),
  );
  await tapText(tester, 'open');
}

void main() {
  testWidgets('shows splits per mark and after the last; total is last', (
    tester,
  ) async {
    await _pump(
      tester,
      initial: const BrewTiming(
        totalMs: 140000,
        bloomEndMs: 35000,
        pourMs: [100000, 65000],
      ),
    );
    // Out-of-order pours get their split in time order.
    expect(find.text('+0:35'), findsNWidgets(2)); // bloom and the last pour
    expect(find.text('+0:30'), findsOneWidget);
    expect(find.text('+0:40 after the last pour'), findsOneWidget);
    // One block: Times header, Blooming, a single Pours label, numbers, Total.
    double top(String t) => tester.getTopLeft(find.text(t)).dy;
    expect(find.text('Pours'), findsOneWidget);
    expect(find.textContaining('Pour '), findsNothing);
    expect(top('Times'), lessThan(top('Blooming')));
    expect(top('Blooming'), lessThan(top('Pours')));
    expect(top('Pours'), lessThan(top('1')));
    expect(top('2'), lessThan(top('Total')));
  });

  testWidgets(
    '30 pours, keyboard open: no overflow, Save hidden until it closes',
    (tester) async {
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await _pump(
        tester,
        initial: BrewTiming(
          totalMs: 4000000,
          bloomEndMs: 30000,
          pourMs: [for (var i = 1; i <= 30; i++) 30000 + i * 60000],
        ),
      );
      expect(tester.takeException(), isNull);
      // Typing hides Save (FormPage rule); it is back once the keyboard closes.
      expect(find.widgetWithText(FilledButton, 'Save'), findsNothing);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.widgetWithText(FilledButton, 'Save').hitTestable(),
        findsOneWidget,
      );
    },
  );
}
