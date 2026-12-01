import 'package:coffee_diary/core/ui/date_field.dart';
import 'package:coffee_diary/core/ui/number_field.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

Widget _numberForm(
  TextEditingController c, {
  int decimals = 0,
  num? min,
  num? max,
  bool required = false,
}) => Scaffold(
  body: Form(
    child: NumberField(
      label: 'Amount',
      controller: c,
      decimals: decimals,
      min: min,
      max: max,
      required: required,
    ),
  ),
);

void main() {
  group('NumberField', () {
    testWidgets('min and max show the localized range message', (tester) async {
      final c = TextEditingController();
      addTearDown(c.dispose);
      await pumpApp(tester, _numberForm(c, decimals: 2, min: 0, max: 1000000));
      await tester.enterText(find.byType(TextField), '1000000,01');
      await tester.pump();
      expect(find.text('Enter a value from 0 to 1,000,000'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '1000000');
      await tester.pump();
      expect(find.textContaining('Enter a value'), findsNothing);
    });
  });

  group('DateField', () {
    Future<void> pumpField(
      WidgetTester tester,
      List<DateTime?> changes, {
      DateTime? value,
      Locale? locale,
    }) => pumpApp(
      tester,
      Scaffold(
        body: DateField(label: 'Day', value: value, onChanged: changes.add),
      ),
      locale: locale,
    );

    testWidgets('picking a day reports a UTC calendar date', (tester) async {
      final changes = <DateTime?>[];
      await pumpField(tester, changes, value: DateTime.utc(2026, 3, 5));
      await tester.tap(find.byType(PickerField));
      await tester.pumpAndSettle();
      await tester.tap(find.text('12'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(changes, [DateTime.utc(2026, 3, 12)]);
      expect(changes.single!.isUtc, isTrue);
    });
  });

  group('showConfirmDialog', () {});
}
