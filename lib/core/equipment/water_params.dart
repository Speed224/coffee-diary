import 'dart:math';

// Water values and the numbers derived from them (ADR-0039). Pure Dart: no
// Flutter, drift or l10n, so the label parser and the import checks use it.

/// The type of a water. Persisted by name: a new value bumps `schemaVersion`.
enum WaterKind {
  /// Bottled (mineral or spring) water.
  bottled,

  /// Tap water.
  tap,

  /// Filtered (jug, under-sink) water.
  filtered,

  /// Water the user mineralizes from a recipe.
  recipe,
}

/// The unit of a water value. Not persisted.
enum WaterUnit {
  /// Milligrams per litre.
  mgPerL,

  /// No unit (pH).
  none,

  /// Microsiemens per centimetre (conductivity).
  microSiemensPerCm,
}

/// One analysis value of a water. Declaration order is the form order.
enum WaterParam {
  /// Dry residue at 180 °C (TDS), mg/L.
  tds,

  /// Calcium (Ca²⁺), mg/L.
  calcium,

  /// Magnesium (Mg²⁺), mg/L.
  magnesium,

  /// Bicarbonate (HCO₃⁻), mg/L.
  bicarbonate,

  /// pH (no unit).
  ph(unit: WaterUnit.none),

  /// Electrical conductivity, µS/cm, as printed (usually at 20 °C).
  conductivity(unit: WaterUnit.microSiemensPerCm),

  /// Sodium (Na⁺), mg/L.
  sodium(advanced: true),

  /// Potassium (K⁺), mg/L.
  potassium(advanced: true),

  /// Chloride (Cl⁻), mg/L.
  chloride(advanced: true),

  /// Sulfate (SO₄²⁻), mg/L.
  sulfate(advanced: true),

  /// Nitrate (NO₃⁻), mg/L.
  nitrate(advanced: true);

  const WaterParam({this.advanced = false, this.unit = WaterUnit.mgPerL});

  /// True for the values under "Other minerals" (collapsed in the form).
  final bool advanced;

  /// The unit of the value.
  final WaterUnit unit;

  /// True for pH (its range is 0–14).
  bool get isPh => this == ph;

  /// Lowest allowed value.
  double get min => 0;

  /// Highest allowed value (pH 14, mg/L and µS/cm 20,000).
  double get max => isPh ? 14 : 20000;

  /// Decimals allowed.
  int get decimals => 2;
}

/// The analysis values of a water; an absent param has no value.
typedef WaterValues = Map<WaterParam, double>;

/// Validates [v] against the [WaterParam] limits.
///
/// Throws [ArgumentError] when a value is non-finite or has more decimals
/// than allowed, and [RangeError] when it is out of range. Never rounds.
void checkWaterValues(WaterValues v) {
  for (final MapEntry(key: p, value: value) in v.entries) {
    if (!value.isFinite) throw ArgumentError.value(value, p.name, 'not finite');
    if (value < p.min || value > p.max) {
      throw RangeError.value(value, p.name, 'out of ${p.min}-${p.max}');
    }
    final scaled = value * pow(10, p.decimals);
    if ((scaled - scaled.round()).abs() > 1e-6) {
      throw ArgumentError.value(
        value,
        p.name,
        'more than ${p.decimals} decimals',
      );
    }
  }
}

// CaCO₃ 100.09 / Ca 40.08 = 2.497; CaCO₃ 100.09 / Mg 24.305 = 4.118.
const double _caToCaCO3 = 2.497;
const double _mgToCaCO3 = 4.118;

// ½ CaCO₃ 50.04 / HCO₃ 61.02 = 0.8202.
const double _hco3ToCaCO3 = 0.8202;

/// Total hardness as mg/L CaCO₃, or null unless calcium and magnesium are
/// both known.
double? waterHardness(WaterValues v) {
  final ca = v[WaterParam.calcium], mg = v[WaterParam.magnesium];
  if (ca == null || mg == null) return null;
  return _caToCaCO3 * ca + _mgToCaCO3 * mg;
}

/// Alkalinity as mg/L CaCO₃, or null without bicarbonate.
double? waterAlkalinity(WaterValues v) {
  final hco3 = v[WaterParam.bicarbonate];
  return hco3 == null ? null : _hco3ToCaCO3 * hco3;
}

/// French degrees (°f) of a hardness in mg/L CaCO₃.
double frenchDegrees(double caco3MgL) => caco3MgL / 10;

/// Pen TDS meters convert conductivity with about this factor (NaCl scale).
const double tdsMeterFactor = 0.5;

/// What a pen TDS meter would read (ppm ≈ mg/L), or null without
/// conductivity. Derived, never stored; not the dry residue.
double? waterTdsMeterEstimate(WaterValues v) {
  final c = v[WaterParam.conductivity];
  return c == null ? null : c * tdsMeterFactor;
}
