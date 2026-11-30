import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    bool enabled = true,
    String? value = 'Espresso',
    List<String>? log,
  }) => pumpApp(
    tester,
    Scaffold(
      body: PickerField(
        label: 'Method',
        value: value,
        enabled: enabled,
        onTap: () => log?.add('tap'),
        onClear: () => log?.add('clear'),
      ),
    ),
  );

  testWidgets('enabled: tap opens, clear button clears', (tester) async {
    final log = <String>[];
    await pump(tester, log: log);
    await tester.tap(find.text('Espresso'));
    await tester.tap(find.byIcon(Icons.close));
    expect(log, ['tap', 'clear']);
  });

  testWidgets('disabled: no tap, no clear button, no arrow reaction', (
    tester,
  ) async {
    final log = <String>[];
    await pump(tester, enabled: false, log: log);
    expect(find.byIcon(Icons.close), findsNothing);
    expect(find.byIcon(Icons.arrow_drop_down), findsOneWidget);
    await tester.tap(find.text('Espresso'));
    await tester.tap(find.byType(PickerField));
    await tester.pump();
    expect(log, isEmpty);
    expect(tester.widget<InkWell>(find.byType(InkWell)).onTap, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disabled still shows label and value', (tester) async {
    await pump(tester, enabled: false);
    expect(find.text('Method'), findsOneWidget);
    expect(find.text('Espresso'), findsOneWidget);
  });
}
