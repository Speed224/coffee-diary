import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/brew_values_fields.dart';
import 'package:coffee_diary/core/equipment/grind_setting_fields.dart';
import 'package:coffee_diary/core/ui/step_slider_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

Future<BrewValuesController> _pump(
  WidgetTester tester, {
  required BrewValues initial,
  required Future<void> Function(Fixtures fx) seed,
}) async {
  usePhoneView(tester);
  final db = createTestDb();
  await seed(Fixtures(db));
  final c = BrewValuesController(locale: 'en', initial: initial);
  addTearDown(c.dispose);
  await pumpApp(
    tester,
    Scaffold(
      body: ListenableBuilder(
        listenable: c,
        builder: (_, _) => GrindSettingFields(
          controller: c,
          label: 'Grind setting',
          textController: c.textOf(BrewField.grindSetting),
        ),
      ),
    ),
    db: db,
  );
  return c;
}

void main() {
  testWidgets('a grinder with a click scale shows the slider, not the text', (
    tester,
  ) async {
    late String id;
    final c = await _pump(
      tester,
      initial: const BrewValues(),
      seed: (fx) async =>
          id = await fx.grinder(clickMin: 0, clickMax: 40, clickStep: 0.5),
    );
    c.grinderId = id;
    await tester.pumpAndSettle();
    expect(find.byType(StepSliderField), findsOneWidget);
    expect(find.text('Grind setting'), findsNothing);
    // From "not set" the first press picks the middle (20), the next adds a step.
    await tester.tap(find.byTooltip('Increase'));
    await tester.pump();
    await tester.tap(find.byTooltip('Increase'));
    await tester.pump();
    expect(c.toValues().grindClicks, 20.5);
    expect(find.text('20.5 clicks'), findsOneWidget);
  });

  testWidgets('a grinder with a dial notation shows it on the slider', (
    tester,
  ) async {
    late String id;
    final c = await _pump(
      tester,
      initial: const BrewValues(grindClicks: 30),
      seed: (fx) async => id = await fx.grinder(
        clickMin: 0,
        clickMax: 150,
        clickStep: 1,
        clicksPerNumber: 5,
        clicksPerTurn: 50,
      ),
    );
    c.grinderId = id;
    c.grindClicks = 30;
    await tester.pumpAndSettle();
    expect(find.text('30 clicks (0.6.0)'), findsOneWidget);
  });

  testWidgets('stored values are never hidden; another grinder clears them', (
    tester,
  ) async {
    late String id;
    final c = await _pump(
      tester,
      initial: const BrewValues(grindSetting: 'fine', grindClicks: 24),
      seed: (fx) async => id = await fx.grinder(),
    );
    // No grinder: stored clicks show in a number field, stored text stays.
    expect(find.text('Clicks'), findsOneWidget);
    expect(find.byType(StepSliderField), findsNothing);
    expect(find.text('Grind setting'), findsOneWidget);

    c.grinderId = id;
    await tester.pumpAndSettle();
    expect(c.toValues().grindClicks, isNull);
    expect(c.toValues().grindSetting, 'fine');
  });

  test('grindControls: text only without scales', () {
    expect(grindControls(null, const BrewValues()), (
      text: true,
      clicks: false,
      rpm: false,
    ));
  });
}
