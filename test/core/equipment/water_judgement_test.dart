import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/db/legacy_preset_waters.dart';
import 'package:coffee_diary/core/equipment/water_judgement.dart';
import 'package:coffee_diary/core/equipment/water_params.dart';
import 'package:coffee_diary/core/sync/sync_ids.dart';
import 'package:flutter_test/flutter_test.dart';

const _h = WaterMetric.hardness, _a = WaterMetric.alkalinity;
const _t = WaterMetric.tds;
const _exc = WaterVerdict.excellent, _good = WaterVerdict.good;
const _light = WaterVerdict.light, _blend = WaterVerdict.onlyForBlending;
const _no = WaterVerdict.notRecommended;

void main() {
  // Spec r5 §2.6.3: rounded H / A / T and the owner's verdict per preset.
  final table = <LegacyPresetWater, (int?, int?, int, WaterVerdict, int)>{
    LegacyPresetWater.levissima: (65, 48, 88, _exc, 68),
    LegacyPresetWater.panna: (108, 88, 143, _good, 113),
    LegacyPresetWater.fiuggi: (95, null, 150, _good, 105),
    LegacyPresetWater.puraDiRoccia: (33, 26, 53, _light, 34),
    LegacyPresetWater.sanBernardo: (32, 30, 36, _light, 29),
    LegacyPresetWater.santAnna: (null, 10, 22, _blend, 13),
    LegacyPresetWater.lauretana: (4, 4, 14, _blend, 8),
    LegacyPresetWater.rocchetta: (156, 152, 176, _no, 162),
    LegacyPresetWater.sanBenedetto: (242, 246, 273, _no, 210),
    LegacyPresetWater.consilia: (251, 189, 289, _no, 227),
    LegacyPresetWater.boario: (464, 246, 565, _no, 373),
    LegacyPresetWater.fonteEssenziale: (1706, 212, 2430, _no, 1100),
  };

  test('the owner table: measures, verdicts and meter estimates', () {
    expect(table.keys, LegacyPresetWater.values);
    for (final MapEntry(key: p, value: (h, a, t, verdict, meter))
        in table.entries) {
      final j = judgeWater(p.analysis);
      expect(j.values, {_h: ?h, _a: ?a, _t: t}, reason: p.name);
      expect(j.verdict, verdict, reason: p.name);
      expect(waterTdsMeterEstimate(p.analysis)!.round(), meter, reason: p.name);
    }
  });

  test('data/waters.json carries the ADR-0040 values, in order', () {
    final records =
        (jsonDecode(File('data/waters.json').readAsStringSync())
                as Map)['records']
            as List;
    expect(records, hasLength(LegacyPresetWater.values.length));
    for (final (i, p) in LegacyPresetWater.values.indexed) {
      final r = (records[i] as Map).cast<String, Object?>();
      checkWaterValues(p.analysis);
      expect(r['name'], p.label);
      for (final (param, key, _) in legacyWaterColumns) {
        expect((r[key] as num?)?.toDouble(), p.analysis[param], reason: key);
      }
    }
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
    expect(syncNameKey(' Sant’Anna '), syncNameKey("sant'anna"));
    expect(syncNameKey('Pura  di\tRoccia'), 'pura di roccia');
    expect(syncNameKey('Levìssima'), syncNameKey('LEVISSIMA'));
  });
}
