import 'package:coffee_diary/features/stock/ui/widgets/lot_fields.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  late LotFieldsController c;
  setUp(() => c = LotFieldsController(locale: 'it'));
  tearDown(() => c.dispose());

  test('price anchor: per kg follows price and weight', () {
    c.weight.text = '250';
    c.price.text = '7,5';
    expect(c.pricePerKg.text, '30,00');
    c.weight.text = '500';
    expect(c.pricePerKg.text, '15,00');
    c.price.text = '';
    expect(c.pricePerKg.text, '');
  });

  test('per kg anchor: price follows, weight change keeps per kg', () {
    c.weight.text = '250';
    c.pricePerKg.text = '40';
    expect(c.price.text, '10,00');
    c.weight.text = '500';
    expect(c.pricePerKg.text, '40');
    expect(c.price.text, '20,00');
  });

  testWidgets('without a weight, the computed price field asks for it', (
    tester,
  ) async {
    useTallView(tester);
    await pumpApp(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: LotFields(controller: c, weightRequired: false),
        ),
      ),
    );
    const hint = 'Enter the weight to calculate it';
    InputDecoration? decoration(TextEditingController field) => tester
        .widget<TextField>(
          find.byWidgetPredicate(
            (w) => w is TextField && w.controller == field,
          ),
        )
        .decoration;

    expect(decoration(c.pricePerKg)?.helperText, hint);
    expect(decoration(c.price)?.helperText, isNull);
    // Typing the per kg price makes the bag price the computed one.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Price per kg'),
      '40',
    );
    await tester.pump();
    expect(decoration(c.price)?.helperText, hint);
    expect(decoration(c.pricePerKg)?.helperText, isNull);
    // The weight arrives later: the price is computed, the hint goes.
    await tester.enterText(find.widgetWithText(TextFormField, 'Weight'), '250');
    await tester.pumpAndSettle();
    expect(c.price.text, '10,00');
    expect(find.text(hint), findsNothing);
  });
}
