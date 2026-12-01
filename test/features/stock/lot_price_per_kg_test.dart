import 'package:coffee_diary/features/stock/ui/widgets/lot_fields.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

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

  test('per kg typed before the weight becomes a price once it is there', () {
    c.pricePerKg.text = '40';
    expect(c.price.text, '');
    c.weight.text = '250';
    expect(c.price.text, '10,00');
    expect(c.toDraft()!.price, 10);
  });

  test('selection and focus changes do not rewrite the price', () {
    c.price.text = '7,5';
    c.pricePerKg.selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 0,
    );
    expect(c.price.text, '7,5');
    expect(c.pricePerKg.text, '');
    c.pricePerKg.value = c.pricePerKg.value.copyWith(
      selection: const TextSelection.collapsed(offset: 0),
    );
    expect(c.price.text, '7,5');
  });

  test('selecting per kg keeps a price that does not round-trip', () {
    c.weight.text = '3000';
    c.price.text = '10,01';
    final perKg = c.pricePerKg.text;
    c.pricePerKg.selection = TextSelection(
      baseOffset: 0,
      extentOffset: perKg.length,
    );
    expect(c.price.text, '10,01');
    expect(c.pricePerKg.text, perKg);
    expect(c.toDraft()!.price, 10.01);
  });
}
