// Word lists for the bag facts of a label (roast date, net weight, price), as
// data (ADR-0024). Headings are folded on load (lowercase, no accents), so
// write the natural spelling. Languages: EN, IT, ES, PT, FR, DE.

/// Words that announce the roast date (the date is on the line or next to it).
const List<String> roastDateHeadings = [
  'roasted on', 'roast date', 'roasted', 'roast', 'date of roast', //
  'roasting date', 'tostato il', 'tostato', 'data di tostatura', 'tostatura',
  'data tostatura', 'torrefatto il', 'torrefatto', 'data di torrefazione',
  'tostado el', 'tostado', 'fecha de tueste', 'fecha de tostado', 'tueste',
  'torrado em', 'torrado', 'data de torra', 'data da torra', 'torrefie le',
  'torrefie', 'date de torrefaction', 'torrefaction', 'gerostet am',
  'gerostet', 'rostdatum', 'rostung',
];

/// Words that announce an expiry date: dates next to them are never the
/// roast date.
const List<String> expiryHeadings = [
  'best before', 'best by', 'use by', 'expiry', 'expiry date', 'exp', 'bbe', //
  'da consumarsi', 'da consumarsi entro', 'da consumarsi preferibilmente',
  'consumarsi', 'entro', 'scadenza', 'consumir preferentemente',
  'consumir antes', 'caducidad', 'consumir de preferencia', 'validade',
  'a consommer', 'consommer', 'dluo', 'ddm', 'mindestens haltbar',
  'haltbar bis', 'mhd',
];

/// Month names and abbreviations (folded) → month number.
const Map<String, int> monthNames = {
  // EN
  'jan': 1, 'january': 1, 'feb': 2, 'february': 2, 'mar': 3, 'march': 3, //
  'apr': 4, 'april': 4, 'may': 5, 'jun': 6, 'june': 6, 'jul': 7, 'july': 7,
  'aug': 8, 'august': 8, 'sep': 9, 'sept': 9, 'september': 9, 'oct': 10,
  'october': 10, 'nov': 11, 'november': 11, 'dec': 12, 'december': 12,
  // IT
  'gen': 1, 'gennaio': 1, 'febbraio': 2, 'marzo': 3, 'aprile': 4, //
  'mag': 5, 'maggio': 5, 'giu': 6, 'giugno': 6, 'lug': 7, 'luglio': 7,
  'ago': 8, 'agosto': 8, 'set': 9, 'settembre': 9, 'ott': 10,
  'ottobre': 10, 'novembre': 11, 'dic': 12, 'dicembre': 12,
  // ES, PT
  'ene': 1, 'enero': 1, 'janeiro': 1, 'febrero': 2, 'fevereiro': 2, //
  'fev': 2, 'marco': 3, 'abr': 4, 'abril': 4, 'mayo': 5, 'mai': 5,
  'maio': 5, 'junio': 6, 'junho': 6, 'julio': 7, 'julho': 7,
  'septiembre': 9, 'setembro': 9, 'octubre': 10, 'out': 10, 'outubro': 10,
  'noviembre': 11, 'novembro': 11, 'diciembre': 12, 'dez': 12,
  'dezembro': 12,
  // FR, DE
  'janv': 1, 'janvier': 1, 'januar': 1, 'fevr': 2, 'fevrier': 2, //
  'februar': 2, 'mars': 3, 'marz': 3, 'avr': 4, 'avril': 4, 'juin': 6,
  'juni': 6, 'juil': 7, 'juillet': 7, 'juli': 7, 'aout': 8, 'okt': 10,
  'octobre': 10, 'oktober': 10, 'dezember': 12, 'decembre': 12,
};

/// Weight units (lowercase, as printed) → grams per unit. Ounces are read
/// only when the label has no metric weight.
const Map<String, double> weightUnits = {
  'g': 1, 'gr': 1, 'grs': 1, 'gram': 1, 'grams': 1, 'grammi': 1, //
  'gramos': 1, 'gramas': 1, 'grammes': 1, 'gramm': 1, 'kg': 1000,
  'kilo': 1000, 'oz': 28.3495,
};

/// Plausible bag weights in grams (smaller numbers are doses on a recipe).
const ({int min, int max}) bagGramsRange = (min: 50, max: 5000);

/// Currency marks a price must carry ("€ 14,50", "14.50 EUR").
const List<String> currencyMarks = ['€', 'eur', 'euro', r'$', '£', 'chf'];

/// Words that announce the coffee's altitude (ADR-0042); a number after one
/// on the same line counts even without a unit (metres).
const List<String> altitudeHeadings = [
  'altitude', 'altitudine', 'altitud', 'altura', 'hohe', 'hoehe', //
  'anbauhohe', 'elevation', 'grown at', 'coltivato a',
];

/// Altitude units as printed → metres per unit. Dots and spaces between the
/// letters are optional ("m s.l.m.", "m.a.s.l.", "MASL"); feet are converted.
const Map<String, double> altitudeUnits = {
  'm': 1, 'mt': 1, 'mts': 1, 'mtr': 1, 'metri': 1, 'metres': 1, 'meters': 1, //
  'metros': 1, 'meter': 1, 'metre': 1, 'm.a.s.l.': 1, 'msl': 1,
  'm s.l.m.': 1, 'm.s.n.m.': 1, 'mamsl': 1,
  'm ü. m.': 1, 'mum': 1, 'ft': 0.3048, 'feet': 0.3048, 'ft asl': 0.3048,
  'ft masl': 0.3048, 'masl ft': 0.3048, 'fasl': 0.3048,
};

/// Words between the two ends of an altitude range ("1800 - 2100",
/// "1800 to 2100", "da 1800 a 2100").
const List<String> altitudeRangeWords = [
  '-', '–', '—', '/', 'to', 'a', 'al', 'bis', 'à', 'até', 'e', //
];

/// Altitudes are rounded to this many metres after converting feet.
const int altitudeFeetRoundingM = 10;
