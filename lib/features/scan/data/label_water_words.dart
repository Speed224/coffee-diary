import '../../../core/equipment/water_params.dart';

// Words of water labels (ADR-0024, ADR-0039): natural spelling, folded on
// load. The rules that use them live in `label_water.dart`.

/// Value names per param, IT, EN, DE, FR, ES, PT (accents fold away).
const Map<WaterParam, List<String>> waterNames = {
  WaterParam.tds: [
    'residuo fisso',
    'residuo secco',
    'total dissolved solids',
    'tds',
    'dry residue',
    'dried residue',
    'evaporation residue',
    'résidu sec',
    'trockenrückstand',
    'abdampfrückstand',
    'residuo seco',
    'resíduo seco',
    'residuo solido',
  ],
  WaterParam.calcium: ['calcio', 'calcium', 'kalzium', 'cálcio'],
  WaterParam.magnesium: ['magnesio', 'magnesium', 'magnésium', 'magnésio'],
  WaterParam.bicarbonate: [
    'bicarbonato',
    'bicarbonati',
    'bicarbonate',
    'bicarbonates',
    'hydrogencarbonate',
    'hydrogénocarbonate',
    'hydrogénocarbonates',
    'hydrogencarbonat',
    'idrogenocarbonato',
    'bicarbonatos',
  ],
  WaterParam.ph: ['ph'],
  WaterParam.conductivity: [
    'conducibilità',
    'conduttività',
    'conductivity',
    'conductance',
    'leitfähigkeit',
    'conductivité',
    'conductividad',
    'condutividade',
  ],
  WaterParam.sodium: ['sodio', 'sodium', 'natrium', 'sódio'],
  WaterParam.potassium: [
    'potassio',
    'potassium',
    'kalium',
    'potasio',
    'potássio',
  ],
  WaterParam.chloride: [
    'cloruro',
    'cloruri',
    'chloride',
    'chlorides',
    'chlorure',
    'chlorures',
    'chlorid',
    'cloruros',
    'cloretos',
  ],
  WaterParam.sulfate: [
    'solfato',
    'solfati',
    'sulfate',
    'sulfates',
    'sulphate',
    'sulphates',
    'sulfat',
    'sulfatos',
  ],
  WaterParam.nitrate: [
    'nitrato',
    'nitrati',
    'nitrate',
    'nitrates',
    'nitrat',
    'nitratos',
  ],
};

/// Chemical formulas per param, ASCII (sub/superscripts are normalized
/// first), matched case-insensitively. A formula alone counts only when it
/// has a digit or a charge sign (a bare `Mg` is the unit).
const Map<WaterParam, List<String>> waterFormulas = {
  WaterParam.calcium: ['Ca', 'Ca++', 'Ca2+', 'Ca+2', 'Ca 2+'],
  WaterParam.magnesium: ['Mg', 'Mg++', 'Mg2+', 'Mg+2', 'Mg 2+'],
  WaterParam.sodium: ['Na', 'Na+'],
  WaterParam.potassium: ['K', 'K+'],
  WaterParam.bicarbonate: ['HCO3', 'HCO3-', 'HCO3 -'],
  WaterParam.chloride: ['Cl', 'Cl-'],
  WaterParam.sulfate: ['SO4', 'SO4--', 'SO42-', 'SO4 2-', 'SO4-2'],
  WaterParam.nitrate: ['NO3', 'NO3-'],
};

/// Words right before a value that make it a bound ("< 0,1").
const List<String> belowWords = [
  '<',
  '≤',
  '<=',
  'inferiore a',
  'minore di',
  'less than',
  'below',
  'unter',
  'kleiner als',
  'inférieur à',
  'inferieur a',
  'moins de',
  'menor que',
  'menos de',
  'inferior a',
];

/// Words that say a value is not there ("n.r.", "assenti").
const List<String> absentWords = [
  'n.r.',
  'n.d.',
  'assente',
  'assenti',
  'non rilevabile',
  'non rilevabili',
  'absent',
  'absente',
  'absents',
  'not detected',
  'nicht nachweisbar',
  'non détectable',
  'ausente',
  'ausentes',
];

/// Units allowed after a value, by the param's unit (lower case). A word of
/// another unit's list makes the number no value of this param. `µ` (U+00B5)
/// and `μ` (U+03BC) both appear in OCR output.
const Map<WaterUnit, List<String>> unitWords = {
  WaterUnit.mgPerL: ['mg/l', 'mg', 'ppm'],
  WaterUnit.microSiemensPerCm: ['µs/cm', 'μs/cm', 'us/cm', 'µs', 'μs', 'us cm'],
};

/// Units after a number that make it a value of no param (temperatures,
/// mS/cm, percentages, degrees of hardness), lower case. `º` (U+00BA, the
/// ordinal sign) is printed for the degree sign on some labels.
const List<String> otherUnits = ['°c', '°f', '°', 'º', 'ms/cm', '%'];
