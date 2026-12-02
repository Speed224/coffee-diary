import 'package:coffee_diary/core/equipment/water_params.dart';
import 'package:coffee_diary/core/platform/ocr_page.dart';
import 'package:coffee_diary/features/scan/data/label_water.dart';
import 'package:coffee_diary/features/scan/data/label_water_words.dart';
import 'package:coffee_diary/features/scan/data/text_fold.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/scan_kit.dart';

// Label samples of spec r4-waters §3.5 (brand names are invented).

typedef _R = Map<WaterParam, WaterReading>;

const _ca = WaterParam.calcium, _mg = WaterParam.magnesium;
const _na = WaterParam.sodium, _k = WaterParam.potassium;
const _hco3 = WaterParam.bicarbonate, _cl = WaterParam.chloride;
const _so4 = WaterParam.sulfate, _no3 = WaterParam.nitrate;
const _tds = WaterParam.tds, _ph = WaterParam.ph;
const _ec = WaterParam.conductivity;

WaterReading _v(double v) => WaterReading(v);
WaterReading _lt(double v) => WaterReading(v, below: true);

_R _read(List<String> lines) => readWaterLabel([pageOf(lines)]).readings;

const _sampleA = [
  'ACQUA MINERALE NATURALE',
  'FONTE AURORA',
  'Oligominerale',
  'ANALISI CHIMICA E CHIMICO-FISICA',
  'Università degli Studi di Torino - 14/03/2025',
  "Temperatura dell'acqua alla sorgente 9,1 °C",
  'pH alla sorgente 7,62',
  'Conducibilità elettrica specifica a 20°C 231 µS/cm',
  'Residuo fisso a 180°C 158 mg/l',
  'Durezza 11,8 °f',
  'Anidride carbonica libera alla sorgente 3,4 mg/l',
  "Sostanze disciolte in un litro d'acqua: mg/l",
  'Calcio Ca++ 39,8',
  'Magnesio Mg++ 4,6',
  'Sodio Na+ 3,2',
  'Potassio K+ 0,8',
  'Bicarbonato HCO3- 128',
  'Solfati SO4-- 18,5',
  'Cloruri Cl- 4,1',
  'Nitrati NO3- 5,6',
  'Silice SiO2 7,2',
  'Nitriti NO2- assenti',
  'Fluoruri F- <0,1',
];

/// Sample B: a two-column table, names and values in separate boxes.
OcrPage _sampleB() {
  OcrLine box(String text, double left, double top, double width) =>
      OcrLine(text: text, left: left, top: top, width: width, height: 0.03);
  final rows = <(double, List<String>)>[
    (0.26, ['pH', '6,9']),
    (0.30, ['Residuo fisso a 180 °C', 'mg/L 48']),
    (0.40, ['Calcio (Ca2+)', '12,4', 'Sodio (Na+)', '1,9']),
    (0.44, ['Magnesio (Mg2+)', '2,1', 'Potassio (K+)', '0,6']),
    (0.48, ['Bicarbonati (HCO₃⁻)', '45,7', 'Cloruri (Cl⁻)', '2,8']),
    (0.52, ['Solfati (SO₄²⁻)', '3,5', 'Nitrati (NO₃⁻)', '< 1']),
  ];
  const lefts = [0.05, 0.36, 0.52, 0.84];
  const widths = [0.28, 0.1, 0.28, 0.1];
  return OcrPage([
    for (final (top, texts) in rows)
      for (var i = 0; i < texts.length; i++)
        box(texts[i], lefts[i], top, widths[i]),
  ]);
}

void main() {
  test('A: Italian, one value per line', () {
    final r = _read(_sampleA);
    expect(r, {
      _tds: _v(158),
      _ph: _v(7.62),
      _ec: _v(231),
      _ca: _v(39.8),
      _mg: _v(4.6),
      _na: _v(3.2),
      _k: _v(0.8),
      _hco3: _v(128),
      _so4: _v(18.5),
      _cl: _v(4.1),
      _no3: _v(5.6),
    });
    final values = {for (final e in r.entries) e.key: e.value.value};
    expect(frenchDegrees(waterHardness(values)!), closeTo(11.8, 0.05));
    expect(waterAlkalinity(values), closeTo(105, 0.5));
  });

  test('B: Italian two-column table', () {
    final r = readWaterLabel([_sampleB()]).readings;
    expect(r, {
      _ph: _v(6.9),
      _tds: _v(48),
      _ca: _v(12.4),
      _na: _v(1.9),
      _mg: _v(2.1),
      _k: _v(0.6),
      _hco3: _v(45.7),
      _cl: _v(2.8),
      _so4: _v(3.5),
      _no3: _lt(1),
    });
    final values = {for (final e in r.entries) e.key: e.value.value};
    expect(frenchDegrees(waterHardness(values)!), closeTo(4.0, 0.05));
  });

  test('C: English', () {
    expect(
      _read([
        'TYPICAL ANALYSIS (mg/L)',
        'Calcium (Ca) 55',
        'Magnesium (Mg) 19',
        'Potassium (K) 1.0',
        'Sodium (Na) 24',
        'Bicarbonate (HCO3) 248',
        'Chloride (Cl) 40',
        'Sulphate (SO4) 32',
        'Nitrate (NO3) < 0.1',
        'Fluoride (F) 0.2',
        'Dry residue at 180°C 320',
        'pH at source 7.4',
      ]),
      {
        _ca: _v(55),
        _mg: _v(19),
        _k: _v(1),
        _na: _v(24),
        _hco3: _v(248),
        _cl: _v(40),
        _so4: _v(32),
        _no3: _lt(0.1),
        _tds: _v(320),
        _ph: _v(7.4),
      },
    );
  });

  test('D: German, several values per line', () {
    expect(
      _read([
        'Analysenauszug',
        'Kationen mg/l: Natrium (Na+) 11,2 Kalium (K+) 2,4 Calcium (Ca2+) '
            '75,2 Magnesium (Mg2+) 21,9',
        'Anionen mg/l: Chlorid (Cl-) 16,0 Sulfat (SO42-) 38,4 '
            'Hydrogencarbonat (HCO3-) 290',
      ]),
      {
        _na: _v(11.2),
        _k: _v(2.4),
        _ca: _v(75.2),
        _mg: _v(21.9),
        _cl: _v(16),
        _so4: _v(38.4),
        _hco3: _v(290),
      },
    );
  });

  test('E: French', () {
    expect(
      _read([
        'Composition analytique moyenne en mg/L',
        'Résidu sec à 180°C : 345',
        'pH : 7,2',
        'Calcium (Ca2+) 94 Magnésium (Mg2+) 20',
        'Sodium (Na+) 7 Potassium (K+) 1',
        'Bicarbonates (HCO3-) 403',
        'Sulfates (SO4 2-) 11 Chlorures (Cl-) 9',
        'Nitrates (NO3-) 2,5',
      ]),
      {
        _tds: _v(345),
        _ph: _v(7.2),
        _ca: _v(94),
        _mg: _v(20),
        _na: _v(7),
        _k: _v(1),
        _hco3: _v(403),
        _so4: _v(11),
        _cl: _v(9),
        _no3: _v(2.5),
      },
    );
  });

  group('F: edge cases', () {
    for (final (line, expected) in <(String, _R)>[
      ('Residuo fisso a 180 °C: 1.250 mg/L', {_tds: _v(1250)}),
      ('Residuo fisso a 180 C 158 mg/l', {_tds: _v(158)}),
      ('Residuo fisso a 180oC 158 mg/l', {_tds: _v(158)}),
      ('Residuo fisso 1.250,5 mg/l', {_tds: _v(1250.5)}),
      ('Residuo fisso ${'9' * 400} mg/l', {}),
      ('Magnesio: n.r.', {}),
      ('Nitriti NO2- 0,02', {}),
      ('Nitrati: inferiore a 0,5', {_no3: _lt(0.5)}),
      ('pH 6,05 a 20 °C', {_ph: _v(6.05)}),
      ('pH 76,2', {}),
      ('Sodio 0,004 mg/l', {_na: _v(0)}),
      ('Durezza totale 21 °F', {}),
      ('Conducibilità elettrica specifica a 20 °C 231 µS/cm', {_ec: _v(231)}),
      ('Conducibilità 410 µS/cm', {_ec: _v(410)}),
      ('Conductivity at 25 °C: 410 μS/cm', {_ec: _v(410)}),
      ('Elektrische Leitfähigkeit bei 20 °C 650 µS/cm', {_ec: _v(650)}),
      ('Conductivité à 25°C : 1.250 µS/cm', {_ec: _v(1250)}),
      ('Conducibilità elettrica specifica χ20 231 uS/cm', {_ec: _v(231)}),
      ('Conducibilità elettrica (µS/cm a 20 °C) 231', {_ec: _v(231)}),
      ('Conducibilità 0,45 mS/cm', {}),
      // `º` (U+00BA) printed for the degree sign.
      ('Conducibilità elettrica specifica a 20ºC 231 µS/cm', {_ec: _v(231)}),
      ('Residuo fisso a 180 ºC 158 mg/l', {_tds: _v(158)}),
      ('Conductividad eléctrica a 25 ºC 410 µS/cm', {_ec: _v(410)}),
      ('Residuo fisso a 180 °C 231 µS/cm', {}),
      ('Ca2+ 40,1', {_ca: _v(40.1)}),
    ]) {
      test(line, () => expect(_read([line]), expected));
    }

    test('a value box on the same row, to the right', () {
      const name = OcrLine(
        text: 'Calcio',
        left: 0.05,
        top: 0.4,
        width: 0.2,
        height: 0.03,
      );
      const value = OcrLine(
        text: 'mg/l 12',
        left: 0.5,
        top: 0.4,
        width: 0.15,
        height: 0.03,
      );
      expect(
        readWaterLabel([
          const OcrPage([name, value]),
        ]).readings,
        {_ca: _v(12)},
      );
    });

    test('a front page first, then the back with the analysis', () {
      final scan = readWaterLabel([
        pageOf(['FONTE AURORA 0,5 L']),
        pageOf(_sampleA),
      ]);
      expect(scan.readings, _read(_sampleA));
      expect(scan.lines.first, 'FONTE AURORA 0,5 L');
    });
  });

  group('words (data)', () {
    test('no name of one param folds to a name of another', () {
      final owner = <String, WaterParam>{};
      for (final MapEntry(key: p, value: names) in waterNames.entries) {
        for (final n in names) {
          final folded = foldText(n);
          expect(owner[folded] ?? p, p, reason: n);
          owner[folded] = p;
        }
      }
    });

    test('ignored values match nothing', () {
      for (final word in ['nitriti', 'silice', 'fluoruri', 'durezza']) {
        expect(_read(['$word 12']), isEmpty, reason: word);
      }
    });
  });
}
