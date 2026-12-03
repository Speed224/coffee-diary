import 'package:coffee_diary/features/scan/data/water_match.dart';
import 'package:flutter_test/flutter_test.dart';

const _waters = [
  KnownWater(id: 'levissima', name: 'Levissima'),
  KnownWater(id: 'panna', name: 'Panna'),
  KnownWater(id: 'naturale', name: 'Naturale', brand: 'Sant’Anna'),
];

void main() {
  test('a label is matched to the known water by name and brand', () {
    // (label lines, the water ids expected)
    const cases = [
      (['LEVlSSIMA', 'Residuo fisso a 180°C 80 mg/l'], ['levissima']),
      (['Acqua Panna', 'Toscana'], ['panna']),
      (['SANT ANNA', 'Acqua minerale naturale'], ['naturale']),
      (['Acqua minerale naturale', 'Fonte Plose'], <String>[]),
    ];
    for (final (lines, want) in cases) {
      expect(
        [for (final m in matchWaters(lines, _waters)) m.water.id],
        want,
        reason: lines.join(' / '),
      );
    }
  });
}
