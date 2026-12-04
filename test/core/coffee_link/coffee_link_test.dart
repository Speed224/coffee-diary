import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/coffee_link/coffee_link.dart';
import 'package:coffee_diary/core/stock/altitude.dart';
import 'package:coffee_diary/core/stock/label_color.dart';
import 'package:flutter_test/flutter_test.dart';

const realistic =
    'https://speed224.dev/coffee-diary/c/#1~Ethiopia+Guji+Hambela~'
    'Gardelli+Specialty+Coffees~ET~Guji~Hambela+Wamena~1900-2200~washed~light~'
    'ethiopianLandrace~jasmine,bergamot,peach,honey~o';

Map<String, Object?>? value(CoffeeLinkValue? v) =>
    v == null ? null : {if (v.key != null) 'key': v.key else 'label': v.label};

/// The shape of `test/fixtures/coffee_link/vectors.json` results.
Map<String, Object?> resultJson(CoffeeLinkResult r) => switch (r) {
  CoffeeLinkInvalid() => {'status': 'invalid'},
  CoffeeLinkTooNew() => {'status': 'tooNew'},
  CoffeeLinkOk(:final coffee, :final partial) => {
    'status': 'ok',
    'partial': partial,
    'coffee': {
      'name': coffee.name,
      'roaster': coffee.roaster,
      'origin': value(coffee.origin),
      'region': coffee.region,
      'farm': coffee.farm,
      'altitude': coffee.altitude == null
          ? null
          : [coffee.altitude!.minM, coffee.altitude!.maxM],
      'process': value(coffee.process),
      'roastLevel': value(coffee.roastLevel),
      'varieties': coffee.varieties.map(value).toList(),
      'flavors': coffee.flavors.map(value).toList(),
      'labelColor': coffee.labelColor?.name,
    },
  },
};

CoffeeLink decodeOk(String url) {
  final result = decodeCoffeeLink(url);
  expect(result, isA<CoffeeLinkOk>(), reason: url);
  return (result as CoffeeLinkOk).coffee;
}

List<CoffeeLinkValue> keys(List<String> k) => [
  for (final key in k) CoffeeLinkValue.builtIn(key),
];

void main() {
  final vectors = jsonDecode(
    File('test/fixtures/coffee_link/vectors.json').readAsStringSync(),
  ) as Map<String, Object?>;

  group('shared vectors (the web decoder runs the same file)', () {
    for (final c in (vectors['decode']! as List).cast<Map<String, Object?>>()) {
      test(c['name']! as String, () {
        final actual = resultJson(decodeCoffeeLink(c['url']! as String));
        expect(jsonEncode(actual), jsonEncode(c['result']));
      });
    }
  });

  test('a link longer than 4096 characters is invalid', () {
    expect(
      decodeCoffeeLink('$coffeeLinkBase#1~${'a' * 4100}'),
      isA<CoffeeLinkInvalid>(),
    );
  });

  test('the realistic coffee encodes to the documented link', () {
    final r = encodeCoffeeLink(
      CoffeeLink(
        name: 'Ethiopia Guji Hambela',
        roaster: 'Gardelli Specialty Coffees',
        origin: const CoffeeLinkValue.builtIn('ET'),
        region: 'Guji',
        farm: 'Hambela Wamena',
        altitude: const Altitude(1900, 2200),
        process: const CoffeeLinkValue.builtIn('washed'),
        roastLevel: const CoffeeLinkValue.builtIn('light'),
        varieties: keys(['ethiopianLandrace']),
        flavors: keys(['jasmine', 'bergamot', 'peach', 'honey']),
        labelColor: LabelColor.ochre,
      ),
    );
    expect(r.url, realistic);
    expect(r.url.length, 182);
    expect(r.shortened, isFalse);
  });

  test('a full coffee survives encode and decode', () {
    const coffee = CoffeeLink(
      name: 'Café ~, +*% \u{1F30B}',
      roaster: 'Torrefazione – Roma',
      origin: CoffeeLinkValue.custom('Costa Rica'),
      region: "L'Aquila",
      altitude: Altitude(2000, 2000),
      process: CoffeeLinkValue.custom('Anaerobic ~ Honey'),
      roastLevel: CoffeeLinkValue.builtIn('mediumDark'),
      varieties: [
        CoffeeLinkValue.custom('Geisha 1931'),
        CoffeeLinkValue.builtIn('bourbon'),
      ],
      flavors: [CoffeeLinkValue.custom('Rose, hip')],
      labelColor: LabelColor.espresso,
    );
    final r = encodeCoffeeLink(coffee);
    expect(r.shortened, isFalse);
    expect(encodeCoffeeLink(coffee).url, r.url);
    final back = decodeCoffeeLink(r.url) as CoffeeLinkOk;
    expect(back.partial, isFalse);
    expect(resultJson(back), resultJson(const CoffeeLinkOk(coffee)));
  });

  test('no colour chosen: no colour travels; trailing fields are trimmed', () {
    expect(
      encodeCoffeeLink(const CoffeeLink(name: 'Guji')).url,
      '$coffeeLinkBase#1~Guji',
    );
  });

  group('fitting the code (spec 1.4)', () {
    test('field caps cut at a character boundary, never inside an escape', () {
      final r = encodeCoffeeLink(
        CoffeeLink(name: 'é' * 100, roaster: '\u{1F30B}' * 20),
      );
      expect(r.shortened, isTrue);
      final back = decodeOk(r.url);
      expect(back.name, 'é' * 15); // 6 bytes each, 90 bytes
      expect(back.roaster, '\u{1F30B}' * 5); // 12 bytes each, 60 bytes
    });

    test('at most 4 varieties and 6 flavours', () {
      final r = encodeCoffeeLink(
        CoffeeLink(
          name: 'N',
          varieties: keys(['a', 'b', 'c', 'd', 'e']),
          flavors: keys(['a', 'b', 'c', 'd', 'e', 'f', 'g']),
        ),
      );
      final back = decodeOk(r.url);
      expect((back.varieties.length, back.flavors.length), (4, 6));
      expect(r.shortened, isTrue);
    });

    test('too long: flavours, then varieties, then farm, then region go', () {
      // 40-byte values: each step is visible in the result.
      final long = 'x' * 40;
      CoffeeLink make({int flavors = 6, int varieties = 4}) => CoffeeLink(
        name: 'N' * 80,
        roaster: 'R' * 55,
        region: long,
        farm: long,
        varieties: [
          for (var i = 0; i < varieties; i++)
            CoffeeLinkValue.custom('v$i$long'),
        ],
        flavors: [
          for (var i = 0; i < flavors; i++) CoffeeLinkValue.custom('f$i$long'),
        ],
      );
      final r = encodeCoffeeLink(make());
      expect(r.url.length, lessThanOrEqualTo(maxCoffeeLinkBytes));
      expect(r.shortened, isTrue);
      final back = decodeOk(r.url);
      // Flavours went first (all of them before any variety), in order.
      expect(back.flavors.length, lessThan(6));
      expect(
        back.varieties.length,
        back.flavors.isEmpty ? lessThanOrEqualTo(4) : 4,
      );
      if (back.flavors.isNotEmpty) {
        expect(back.flavors.first.label, 'f0$long');
      }
    });

    test('worst case: every field at its cap in 4-byte characters fits', () {
      final four = '\u{1F30B}' * 30;
      final r = encodeCoffeeLink(
        CoffeeLink(
          name: four,
          roaster: four,
          origin: CoffeeLinkValue.custom(four),
          region: four,
          farm: four,
          altitude: const Altitude(1600, 1800),
          process: CoffeeLinkValue.custom(four),
          roastLevel: CoffeeLinkValue.custom(four),
          varieties: [for (var i = 0; i < 4; i++) CoffeeLinkValue.custom(four)],
          flavors: [for (var i = 0; i < 6; i++) CoffeeLinkValue.custom(four)],
          labelColor: LabelColor.sky,
        ),
      );
      expect(r.url.length, lessThanOrEqualTo(maxCoffeeLinkBytes));
      expect(r.shortened, isTrue);
      expect(decodeCoffeeLink(r.url), isA<CoffeeLinkOk>());
    });
  });

  test('the website decoder uses the same vectors file', () {
    // Sibling checkout of the website; absent in CI, so nothing to compare.
    final web = File('../Portfolio/src/lib/coffee-link.vectors.json');
    if (!web.existsSync()) return;
    expect(
      web.readAsStringSync(),
      File('test/fixtures/coffee_link/vectors.json').readAsStringSync(),
    );
  });
}
