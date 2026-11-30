import 'scan_models.dart';

// Word lists of the label parser, as data (ADR-0024). Languages: EN, IT, ES,
// PT, FR, DE. Everything is folded on load (lowercase, no accents), so write
// the natural spelling. Improving reading is a change here plus a fixture.

/// Words that announce a field at the start of a line (any language).
const Map<ScanField, List<String>> fieldKeywords = {
  ScanField.roaster: [
    'roasted by', 'roasted and packed by', 'roasted at', 'torrefatto da', //
    'tostato da', 'tostado por', 'torrado por', 'torrefacao por',
    'torrefie par', 'gerostet von',
  ],
  ScanField.origin: [
    'origin', 'country', 'country of origin', 'origine', 'paese', //
    'provenienza', 'origen', 'pais', 'origem', 'pays', 'herkunft',
    'herkunftsland', 'ursprung', 'land',
  ],
  ScanField.process: [
    'process', 'processing', 'processed', 'method', 'processo', //
    'lavorazione', 'metodo', 'proceso', 'processamento', 'traitement',
    'methode', 'aufbereitung', 'verarbeitung',
  ],
  ScanField.roastLevel: [
    'roast', 'roast level', 'roast profile', 'roasting', 'tostatura', //
    'grado di tostatura', 'livello di tostatura', 'tueste', 'nivel de tueste',
    'torra', 'ponto de torra', 'torrefaction', 'niveau de torrefaction',
    'rostung', 'rostgrad', 'roastgrad',
  ],
  ScanField.variety: [
    'variety', 'varieties', 'varietal', 'cultivar', 'varieta', 'vitigno', //
    'variedad', 'variedade', 'variete', 'sorte', 'sorten', 'kaffeesorte',
  ],
  ScanField.flavor: [
    'notes', 'tasting notes', 'cup notes', 'flavor', 'flavors', 'flavour', //
    'flavours', 'taste', 'note', 'note di degustazione', 'sentori',
    'profilo aromatico', 'aromi', 'gusto', 'notas', 'notas de cata', 'sabor',
    'sabores', 'notas de sabor', 'notes de degustation', 'saveurs', 'aromes',
    'geschmack', 'geschmacksnoten', 'aromen',
  ],
  ScanField.region: [
    'region', 'regione', 'regiao', 'departamento', 'zona', 'zone', //
    'gebiet', 'area', 'district', 'distretto', 'department',
  ],
  ScanField.farm: [
    'farm', 'estate', 'finca', 'fazenda', 'hacienda', 'ferme', 'plantation', //
    'azienda agricola', 'tenuta', 'producer', 'produttore', 'productor',
    'produtor', 'producteur', 'erzeuger', 'produzent', 'cooperative',
    'cooperativa', 'washing station',
  ],
};

/// Lines made only of these are never names; they are not catalog matches.
const List<String> boilerplateWords = [
  'coffee',
  'especial',
  'especialidad',
  'especialidade',
  'caffe',
  'cafe',
  'kaffee',
  'specialty',
  'speciality', //
  'specialty coffee', 'single origin', 'monorigine', 'mono origine',
  'whole bean', 'whole beans', 'beans', 'in grani', 'chicchi interi',
  'grani', 'ground', 'macinato', 'granos enteros', 'grano entero',
  'grains entiers', 'ganze bohne', 'ganze bohnen', 'bohnen', 'cafe en grano',
  'cafe em graos', 'cafe en grains',
  'net weight', 'net wt', 'peso netto', 'peso neto', 'peso liquido',
  'poids net', 'nettogewicht', 'best before', 'da consumarsi entro',
  'consumir preferentemente antes', 'consumir de preferencia', 'a consommer',
  'mindestens haltbar bis', 'lot', 'lotto', 'lote', 'charge', 'altitude',
  'altitudine', 'altitud', 'altitude', 'hohe', 'harvest', 'raccolto',
  'cosecha', 'colheita', 'recolte', 'ernte', 'freshly roasted',
  'fresh roasted', 'roasted on', 'roast date', 'data di tostatura',
  'fecha de tueste', 'data de torra', 'date de torrefaction', 'rostdatum',
  'product of', 'prodotto di', 'producto de', 'produto de', 'produit de',
  'produkt aus',
  'handcrafted',
  'artisan',
  'artigianale',
  'arabica',
  '100 arabica',
  'organic',
  'biologico',
  'ecologico',
  'bio',
  'fair trade', 'fairtrade', 'store in a cool dry place', 'ingredients',
  'ingredienti', 'keep away from', 'resealable', 'made with love',
];

/// An origin on a line with one of these is penalized ("Roasted in USA").
const List<String> originNegativePhrases = [
  'roasted in', 'roasted and packed in', 'roasted & packed in', //
  'packed in', 'made in', 'produced in', 'blended in', 'tostato in',
  'torrefatto in', 'prodotto in', 'confezionato', 'imported by',
  'importato da', 'distribuito da', 'tostado en', 'envasado en',
  'torrado em', 'embalado em', 'torrefie en', 'gerostet in', 'abgefullt in',
  'hergestellt in', 'fabrique en', 'emballe en', 'importado por',
  'importe par', 'importiert von',
];

/// Words that mark a line as a roaster name ("… Coffee Roasters").
const List<String> roasterWords = [
  'roaster', 'roasters', 'roastery', 'roasting', 'roasting co', //
  'roasting company', 'torrefazione', 'torrefattori', 'torrefattore',
  'tostadora', 'tostadores', 'tostaduria', 'torrefacao', 'torrefacteur',
  'torrefaction', 'rosterei', 'kaffeerosterei', 'brennerei', 'rostery',
];

/// Words dropped from the start of a new value ("Notes of jammy").
const List<String> newValueFillers = [
  'of', 'with', 'and', 'di', 'con', 'de', 'del', 'della', 'delle', 'da', //
  'com', 'mit', 'avec', 'notes of', 'note di', 'notas de', 'hints of',
  'sentori di', 'un', 'una', 'the', 'a', 'an',
];

/// Where an unknown value on a field's line goes (default: the same field).
const Map<ScanField, ScanField> newValueTarget = {
  ScanField.origin: ScanField.region,
};

/// Kinds whose bare words are too common to trust without context.
const Set<ScanField> needsContext = {ScanField.roastLevel};
