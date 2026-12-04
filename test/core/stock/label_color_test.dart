import 'package:coffee_diary/core/stock/label_color.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('codes are unique, stable and parse both ways', () {
    expect(LabelColor.values.map((c) => c.code).join(), 'plosktfe');
    for (final c in LabelColor.values) {
      expect(LabelColor.fromCode(c.code), c);
      expect(LabelColor.tryParse(c.name), c);
    }
    expect(LabelColor.fromCode('z'), isNull);
    expect(LabelColor.tryParse('pinkNewColour'), isNull);
    expect(LabelColor.tryParse(null), isNull);
  });

  // The same vectors are checked by the web page's script (FNV-1a 32-bit).
  test('Automatic colour: fixed vectors, folded, roaster counts', () {
    expect(
      defaultLabelColor('Ethiopia Guji Hambela', 'Gardelli Specialty Coffees'),
      LabelColor.ochre,
    );
    expect(defaultLabelColor('Yirgacheffe', null), LabelColor.sky);
    expect(
      defaultLabelColor('Kivu Washed', 'Tostatura Uno'),
      LabelColor.espresso,
    );
    expect(defaultLabelColor('Café Ñandú', 'Brûlerie'), LabelColor.paper);
    expect(defaultLabelColor('', null), LabelColor.terracotta);
    expect(
      defaultLabelColor('CAFE NANDU', 'brulerie'),
      defaultLabelColor('Café Ñandú', 'Brûlerie'),
    );
  });

  test('checkLabelColor: null and 1-32 characters pass', () {
    checkLabelColor(null);
    checkLabelColor('x' * 32);
    expect(() => checkLabelColor('x' * 33), throwsArgumentError);
    expect(() => checkLabelColor(''), throwsArgumentError);
  });
}
