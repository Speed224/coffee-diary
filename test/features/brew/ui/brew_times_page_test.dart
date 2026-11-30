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
    expect(find.text('+0:40 after the last mark'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Total time')).dy,
      greaterThan(tester.getTopLeft(find.text('Pour 2 at')).dy),
    );
  });

  testWidgets('a mark without a total reports it once, on Total', (
    tester,
  ) async {
    await _pump(tester);
    await tapText(tester, 'Add pour');
    await typeInto(tester, 'Pour 1 at', '0:30');
    await tapSave(tester);
    expect(find.text('Enter the total time first'), findsOneWidget);
  });
}
