import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart' show endEditing;
import '../../helpers/pump_app.dart';

Finder _field(String label) => find.widgetWithText(TextFormField, label);

Future<void> _type(WidgetTester tester, String label, String text) async {
  await tester.ensureVisible(_field(label));
  await tester.enterText(_field(label), text);
  await endEditing(tester);
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Save'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a range below its start is refused; 1800–2100 is saved and '
      'shown on the detail', (tester) async {
    useTallView(tester);
    final db = await pumpCoffeeDiary(tester);
    await tapNavDestination(tester, 'Stock');
    await tester.tap(find.byTooltip('Add coffee'));
    await tester.pumpAndSettle();

    await _type(tester, 'Name', 'Huila');
    await _type(tester, 'Altitude', '2100');
    await _type(tester, 'Up to', '1800');
    await _save(tester);
    expect(find.text('Can’t be below the first altitude'), findsOneWidget);
    expect(await db.select(db.coffees).get(), isEmpty);

    await _type(tester, 'Altitude', '1800');
    await _type(tester, 'Up to', '2100');
    await _save(tester);

    expect(find.text('New coffee'), findsNothing);
    expect(
      find.text('Altitude: 1800–2100 m', findRichText: true),
      findsOneWidget,
    );
    final origin = await db.select(db.coffeeOrigins).getSingle();
    expect((origin.altitudeMinM, origin.altitudeMaxM), (1800, 2100));
  });
}
