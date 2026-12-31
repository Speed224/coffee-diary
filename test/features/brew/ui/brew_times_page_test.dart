import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/features/brew/ui/brew_times_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/equipment_ui.dart';
import '../../../helpers/pump_app.dart';

Future<void> _pump(
  WidgetTester tester, {
  BrewTiming? initial,
  void Function(BrewTiming? result)? onResult,
}) async {
  usePhoneView(tester);
  await pumpApp(
    tester,
    Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          final result = await Navigator.of(context).push(
            MaterialPageRoute<BrewTiming>(
              builder: (_) => BrewTimesPage(
                initial: initial ?? const BrewTiming(),
                phases: const TimerPhases(bloom: true, pours: true),
              ),
            ),
          );
          onResult?.call(result);
        },
        child: const Text('open'),
      ),
    ),
  );
  await tapText(tester, 'open');
}

void main() {
  testWidgets('grams of the bloom water and each pour edit and travel with '
      'their pour (ADR-0047)', (tester) async {
    BrewTiming? result;
    await _pump(
      tester,
      initial: const BrewTiming(
        totalMs: 140000,
        bloomPourEndMs: 10000,
        bloomEndMs: 35000,
        bloomPourGrams: 40,
        pours: [PourInterval(40000, 65000, 100), PourInterval(75000, 100000)],
      ),
      onResult: (r) => result = r,
    );
    final grams = find.widgetWithText(TextFormField, 'Grams');
    expect(grams, findsNWidgets(3));
    await tester.enterText(grams.at(2), '120.5');
    await tester.tap(saveButton());
    await tester.pumpAndSettle();
    expect(result?.bloomPourGrams, 40);
    expect([for (final p in result!.pours) p.grams], [100, 120.5]);
  });

  testWidgets('two fields per pour with durations, the drawdown, and the '
      'interval rules on Save', (tester) async {
    await _pump(
      tester,
      initial: const BrewTiming(
        totalMs: 140000,
        bloomPourEndMs: 10000,
        bloomEndMs: 35000,
        pours: [PourInterval(40000, 65000), PourInterval(75000, 100000)],
      ),
    );
    expect(find.text('+0:25'), findsNWidgets(2)); // under each pour's end
    expect(find.text('Drawdown 0:40'), findsOneWidget);
    // One block: Times, bloom water, Blooming, Pours, the pours, Total.
    double top(String t) => tester.getTopLeft(find.text(t)).dy;
    expect(top('Times'), lessThan(top('Blooming water')));
    expect(top('Blooming water'), lessThan(top('Blooming')));
    expect(top('Blooming'), lessThan(top('Pours')));
    expect(top('Pours'), lessThan(top('1 start')));
    expect(tester.getTopLeft(find.text('End').first).dy, top('1 start'));
    expect(top('2 start'), lessThan(top('Total')));

    await typeInto(tester, 'Blooming water', '0:50');
    await typeInto(tester, '2 start', '1:00');
    await tester.tap(saveButton());
    await tester.pumpAndSettle();
    expect(find.text('Must be before the bloom ends'), findsOneWidget);
    expect(find.text('Overlaps another pour'), findsNWidgets(2));
    expect(find.byType(BrewTimesPage), findsOneWidget);
  });

  testWidgets('30 pours, keyboard open: no overflow, Save above it', (
    tester,
  ) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await _pump(
      tester,
      initial: BrewTiming(
        totalMs: 4000000,
        bloomEndMs: 30000,
        pours: [
          for (var i = 1; i <= 30; i++)
            PourInterval(30000 + i * 60000, 60000 + i * 60000),
        ],
      ),
    );
    expect(tester.takeException(), isNull);
    expect(saveButton().hitTestable(), findsOneWidget);
    expect(
      tester.getRect(saveButton()).bottom,
      lessThanOrEqualTo(
        tester.view.physicalSize.height / tester.view.devicePixelRatio - 300,
      ),
    );
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(saveButton().hitTestable(), findsOneWidget);
  });
}
