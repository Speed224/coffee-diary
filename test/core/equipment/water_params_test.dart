import 'package:coffee_diary/core/equipment/water_params.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hardness, French degrees and alkalinity (label samples A and C)', () {
    const a = {
      WaterParam.calcium: 39.8,
      WaterParam.magnesium: 4.6,
      WaterParam.bicarbonate: 128.0,
    };
    expect(waterHardness(a), closeTo(118.32, 0.01));
    expect(frenchDegrees(waterHardness(a)!), closeTo(11.8, 0.05));
    expect(waterAlkalinity(a), closeTo(105.0, 0.1));
    const c = {
      WaterParam.calcium: 55.0,
      WaterParam.magnesium: 19.0,
      WaterParam.bicarbonate: 248.0,
    };
    expect(frenchDegrees(waterHardness(c)!), closeTo(21.6, 0.05));
    expect(waterAlkalinity(c), closeTo(203.4, 0.1));
  });

  test('hardness needs both calcium and magnesium', () {
    expect(waterHardness({WaterParam.calcium: 40}), isNull);
    expect(waterHardness({WaterParam.magnesium: 4}), isNull);
    expect(waterAlkalinity({WaterParam.calcium: 40}), isNull);
  });

  test('checkWaterValues edges', () {
    checkWaterValues({
      WaterParam.tds: 0,
      WaterParam.sodium: 20000,
      WaterParam.ph: 14,
      WaterParam.calcium: 39.85,
    });
    expect(
      () => checkWaterValues({WaterParam.tds: 20000.01}),
      throwsRangeError,
    );
    expect(() => checkWaterValues({WaterParam.ph: 14.01}), throwsRangeError);
    expect(() => checkWaterValues({WaterParam.tds: -1}), throwsRangeError);
    expect(
      () => checkWaterValues({WaterParam.calcium: 39.851}),
      throwsArgumentError,
    );
    expect(
      () => checkWaterValues({WaterParam.nitrate: double.nan}),
      throwsArgumentError,
    );
  });
}
