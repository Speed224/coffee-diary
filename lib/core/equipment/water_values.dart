import 'package:drift/drift.dart';

import '../db/app_database.dart';
import 'water_params.dart';

// The only place that maps a [WaterParam] to its `waters` column (ADR-0039).

/// The analysis values of a stored water.
extension WaterRowValues on Water {
  /// Every param that has a value.
  WaterValues get values => {
    for (final p in WaterParam.values) p: ?_valueOf(p),
  };

  double? _valueOf(WaterParam p) => switch (p) {
    WaterParam.tds => tdsMgL,
    WaterParam.calcium => calciumMgL,
    WaterParam.magnesium => magnesiumMgL,
    WaterParam.bicarbonate => bicarbonateMgL,
    WaterParam.ph => ph,
    WaterParam.conductivity => conductivityUsCm,
    WaterParam.sodium => sodiumMgL,
    WaterParam.potassium => potassiumMgL,
    WaterParam.chloride => chlorideMgL,
    WaterParam.sulfate => sulfateMgL,
    WaterParam.nitrate => nitrateMgL,
  };
}

/// A companion that sets every param column from [v] (absent = null).
WatersCompanion waterValuesCompanion(WaterValues v) {
  var c = const WatersCompanion();
  for (final p in WaterParam.values) {
    final x = Value(v[p]);
    c = switch (p) {
      WaterParam.tds => c.copyWith(tdsMgL: x),
      WaterParam.calcium => c.copyWith(calciumMgL: x),
      WaterParam.magnesium => c.copyWith(magnesiumMgL: x),
      WaterParam.bicarbonate => c.copyWith(bicarbonateMgL: x),
      WaterParam.ph => c.copyWith(ph: x),
      WaterParam.conductivity => c.copyWith(conductivityUsCm: x),
      WaterParam.sodium => c.copyWith(sodiumMgL: x),
      WaterParam.potassium => c.copyWith(potassiumMgL: x),
      WaterParam.chloride => c.copyWith(chlorideMgL: x),
      WaterParam.sulfate => c.copyWith(sulfateMgL: x),
      WaterParam.nitrate => c.copyWith(nitrateMgL: x),
    };
  }
  return c;
}
