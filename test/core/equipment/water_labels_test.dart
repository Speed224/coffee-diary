import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/water_judgement.dart';
import 'package:coffee_diary/core/equipment/water_labels.dart';
import 'package:coffee_diary/core/equipment/water_params.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/ui/status_chip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Water _water({double? tds, double? ca, double? mg, double? hco3}) => Water(
  id: 'w',
  name: 'W',
  kind: WaterKind.bottled,
  tdsMgL: tds,
  calciumMgL: ca,
  magnesiumMgL: mg,
  bicarbonateMgL: hco3,
  sortOrder: 0,
  archived: false,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final it = lookupAppLocalizations(const Locale('it'));

  test(
    'units follow WaterParam.unit; the meter estimate is in the readout',
    () {
      expect(
        formatWaterValue(en, 'en', WaterParam.conductivity, 231),
        '231 µS/cm',
      );
      expect(formatWaterValue(en, 'en', WaterParam.ph, 7.62), '7.62');
      expect(formatWaterValue(it, 'it', WaterParam.tds, 39.8), '39,8 mg/L');
      expect(waterUnitLabel(en, WaterUnit.none), isNull);
      expect(waterUnitLabel(en, WaterUnit.microSiemensPerCm), 'µS/cm');
      expect(waterDerived(it, 'it', {WaterParam.conductivity: 135}), [
        'Tester TDS ≈ 68 ppm',
      ]);
      expect(
        waterMetricValue(en, 'en', WaterMetric.hardness, 65),
        '65 mg/L CaCO₃',
      );
      expect(waterMetricValue(en, 'en', WaterMetric.tds, 88), '88 mg/L');
    },
  );

  test('verdict labels, tones and the picker subtitle', () {
    expect(waterVerdictLabel(en, null), 'Not enough data');
    expect(waterVerdictLabel(it, WaterVerdict.onlyForBlending), 'Solo nei mix');
    expect(waterVerdictShortLabel(en, WaterVerdict.notRecommended), 'Avoid');
    expect(waterVerdictTone(WaterVerdict.good), StatusTone.positive);
    expect(waterVerdictTone(WaterVerdict.onlyForBlending), StatusTone.warning);
    expect(waterVerdictTone(WaterVerdict.notRecommended), StatusTone.danger);
    expect(waterVerdictTone(null), StatusTone.neutral);
    expect(
      waterPickerSubtitle(en, 'en', _water(tds: 88, ca: 23.1, mg: 1.8)),
      'Excellent · TDS 88 mg/L',
    );
    expect(waterPickerSubtitle(en, 'en', _water(tds: 88)), 'TDS 88 mg/L');
    expect(waterPickerSubtitle(en, 'en', _water()), isNull);
  });
}
