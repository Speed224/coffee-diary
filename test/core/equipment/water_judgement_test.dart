import 'package:coffee_diary/core/equipment/preset_waters.dart';
import 'package:coffee_diary/core/equipment/water_judgement.dart';
import 'package:coffee_diary/core/equipment/water_params.dart';
import 'package:flutter_test/flutter_test.dart';

const _h = WaterMetric.hardness, _a = WaterMetric.alkalinity;
const _t = WaterMetric.tds;
const _exc = WaterVerdict.excellent, _good = WaterVerdict.good;
const _light = WaterVerdict.light, _blend = WaterVerdict.onlyForBlending;
const _no = WaterVerdict.notRecommended;

void main() {
  // Spec r5 §2.6.3: rounded H / A / T and the owner's verdict per preset.
  final table = <PresetWater, (int?, int?, int, WaterVerdict, int)>{
    PresetWater.levissima: (65, 48, 88, _exc, 68),
    PresetWater.panna: (108, 88, 143, _good, 113),
    PresetWater.fiuggi: (95, null, 150, _good, 105),
    PresetWater.puraDiRoccia: (33, 26, 53, _light, 34),
    PresetWater.sanBernardo: (32, 30, 36, _light, 29),
    PresetWater.santAnna: (null, 10, 22, _blend, 13),
    PresetWater.lauretana: (4, 4, 14, _blend, 8),
    PresetWater.rocchetta: (156, 152, 176, _no, 162),
    PresetWater.sanBenedetto: (242, 246, 273, _no, 210),
    PresetWater.consilia: (251, 189, 289, _no, 227),
    PresetWater.boario: (464, 246, 565, _no, 373),
    PresetWater.fonteEssenziale: (1706, 212, 2430, _no, 1100),
  };

  test('the owner table: measures, verdicts and meter estimates', () {
    expect(table.keys, PresetWater.values);
    for (final MapEntry(key: p, value: (h, a, t, verdict, meter))
        in table.entries) {
      final j = judgeWater(p.analysis);
      expect(j.values, {_h: ?h, _a: ?a, _t: t}, reason: p.name);
      expect(j.verdict, verdict, reason: p.name);
      expect(waterTdsMeterEstimate(p.analysis)!.round(), meter, reason: p.name);
    }
  });

  test('preset data: valid values, unique ids and name keys', () {
    for (final p in PresetWater.values) {
      checkWaterValues(p.analysis);
      expect(p.analysis.keys, isNot(contains(WaterParam.ph)));
      expect(isPresetWaterId(presetWaterId(p)), isTrue);
    }
    final ids = PresetWater.values.map(presetWaterId).toSet();
    expect(ids, hasLength(12));
    expect(ids, contains('water:levissima'));
    final keys = PresetWater.values.map((p) => waterNameKey(p.label)).toSet();
    expect(keys, hasLength(12));
    expect(isPresetWaterId('water-1'), isFalse);
  });

  test('fewer than two measures is not enough data', () {
    final tdsOnly = judgeWater({WaterParam.tds: 150});
    expect(tdsOnly.values, {_t: 150});
    expect(tdsOnly.verdict, isNull);
    expect(judgeWater({}).verdict, isNull);
    // Calcium without magnesium gives no hardness.
    expect(
      judgeWater({WaterParam.calcium: 40, WaterParam.tds: 150}).verdict,
      isNull,
    );
  });

  test('band edges: each bound is its own level, bound + 1 the next', () {
    for (final m in WaterMetric.values) {
      expect(m.levelOf(0), _blend, reason: m.name);
      for (final (i, (upTo, level)) in m.bands.indexed) {
        expect(m.levelOf(upTo), level, reason: '${m.name} $upTo');
        final next = i + 1 < m.bands.length ? m.bands[i + 1].$2 : _no;
        expect(m.levelOf(upTo + 1), next, reason: '${m.name} ${upTo + 1}');
      }
    }
    expect(_h.asCaCO3 && _a.asCaCO3 && !_t.asCaCO3, isTrue);
  });

  test('meter estimate and name keys', () {
    expect(waterTdsMeterEstimate({WaterParam.conductivity: 135}), 67.5);
    expect(waterTdsMeterEstimate({WaterParam.tds: 135}), isNull);
    expect(waterNameKey(' Sant’Anna '), waterNameKey("sant'anna"));
    expect(waterNameKey('Pura  di\tRoccia'), 'pura di roccia');
    expect(waterNameKey('Levìssima'), waterNameKey('LEVISSIMA'));
  });
}
