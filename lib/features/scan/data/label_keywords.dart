import 'scan_models.dart';

// Word lists of the label parser, as data (ADR-0024). Languages: EN, IT, ES,
// PT, FR, DE. Everything is folded on load (lowercase, no accents), so write
// the natural spelling. Improving reading is a change here plus a fixture.

/// Words that announce a field at the start of a line (any language).
const Map<ScanField, List<String>> fieldKeywords = {
  ScanField.roaster: [
    'roasted by', 'roasted and packed by', 'roasted at', 'torrefatto da', //
    'tostato da', 'tostado por', 'torrado por', 'torrefacao por',
    'torrefie par', 'gerostet von', 'roasted and bagged by', //
    'roasted & packed by',
    'torrefatto e confezionato da',
    'tostado y envasado por',
    'torrado e embalado por', 'torrefie et emballe par',
    'gerostet und verpackt von',
  ],
  ScanField.origin: [
    'origin', 'country', 'country of origin', 'origine', 'paese', //
    'provenienza', 'origen', 'pais', 'origem', 'pays', 'herkunft',
    'herkunftsland', 'ursprung', 'land', 'country of production', //
    'paese di origine', 'pais de origen', 'pais de origem', "pays d'origine",
    'ursprungsland', 'anbauland', 'grown in', 'cultivado en', 'cultive en',
    'coltivato in', 'angebaut in',
  ],
  ScanField.species: [
    'species', 'specie', 'especie', 'espece', 'kaffeeart', //
    'coffee species', 'specie di caffe', 'especie de cafe',
  ],
  ScanField.process: [
    'process', 'processing', 'processed', 'method', 'processo', //
    'lavorazione', 'metodo', 'proceso', 'processamento', 'traitement',
    'methode', 'aufbereitung', 'verarbeitung', 'processing method', //
    'process method', 'metodo di lavorazione', 'metodo di processo',
    'metodo de proceso', 'proceso de beneficio', 'metodo de processamento',
    'methode de traitement', 'aufbereitungsart', 'verarbeitungsmethode',
    'aufbereitungsmethode',
  ],
  ScanField.roastLevel: [
    'roast', 'roast level', 'roast profile', 'roasting', 'tostatura', //
    'grado di tostatura', 'livello di tostatura', 'tueste', 'nivel de tueste',
    'torra', 'ponto de torra', 'torrefaction', 'niveau de torrefaction',
    'rostung', 'rostgrad', 'roastgrad', 'roast type', 'roast degree', //
    'tipo di tostatura', 'grado de tueste', 'grau de torra',
    'degre de torrefaction', 'rostgrad', 'roasting level',
  ],
  ScanField.variety: [
    'variety', 'varieties', 'varietal', 'cultivar', 'varieta', 'vitigno', //
    'variedad', 'variedade', 'variete', 'sorte', 'sorten', 'kaffeesorte', //
    'varietals', 'variedades', 'variedades de cafe', 'cultivares', 'varietes',
    'varieta di caffe', 'kaffeesorten', 'coffee variety', 'bean variety',
  ],
  ScanField.flavor: [
    'notes', 'tasting notes', 'cup notes', 'flavor', 'flavors', 'flavour', //
    'flavours', 'taste', 'note', 'note di degustazione', 'sentori',
    'profilo aromatico', 'aromi', 'gusto', 'notas', 'notas de cata', 'sabor',
    'sabores', 'notas de sabor', 'notes de degustation', 'saveurs', 'aromes',
    'geschmack', 'geschmacksnoten', 'aromen', 'flavor notes', //
    'flavour notes', 'notes in the cup', 'in the cup', 'cup profile',
    'tasting profile', 'sensory notes', 'note aromatiche', 'note di assaggio',
    'note sensoriali', 'in tazza', 'nel bicchiere', 'perfil de sabor',
    'perfil de taza', 'en taza', 'notas de taza', 'notas sensoriales',
    'notas aromaticas', 'perfil sensorial', 'na xicara', 'notas sensoriais',
    'notas de prova', 'notes aromatiques', 'en tasse', 'profil aromatique',
    'dans la tasse', 'tassennoten', 'in der tasse', 'geschmacksprofil',
    'aromaprofil', 'sensorik', 'cup characteristics', 'degustazione',
    'tastes like',
  ],
  ScanField.region: [
    'region', 'regione', 'regiao', 'departamento', 'zona', 'zone', //
    'gebiet', 'area', 'district', 'distretto', 'department', //
    'growing region', 'anbaugebiet', 'anbauregion', 'provincia', 'province',
    'provinz', 'estado', 'state', 'municipio', 'municipality', 'sub region',
    'subregion', 'zona de cultivo', 'zona di coltivazione',
  ],
  ScanField.farm: [
    'farm', 'estate', 'finca', 'fazenda', 'hacienda', 'ferme', 'plantation', //
    'azienda agricola', 'tenuta', 'producer', 'produttore', 'productor',
    'produtor', 'producteur', 'erzeuger', 'produzent', 'cooperative',
    'cooperativa', 'washing station', 'grower', 'growers', 'grown by', //
    'produced by', 'producido por', 'produzido por', 'prodotto da',
    'produit par', 'produziert von', 'coltivato da', 'cultivated by',
    'cultivado por', 'cultive par', 'angebaut von', 'agricultor', 'agricoltore',
    'caficultor', 'cafeicultor', 'landwirt', 'domaine', 'exploitation',
    'kooperative', 'kaffeefarm', 'plantage', 'rancho', 'sitio', 'chacara',
    'wet mill', 'mill', 'beneficio', 'smallholders', 'smallholder',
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
  'altitudine', 'altitud', 'altitude', 'hohe', 'elevation', 'masl', 'msl',
  'msnm', 'mslm', 'mamsl', 'm s l m', 'm a s l', 'mt', 'mts', 'metri',
  'meters', 'metres', 'above sea level', 'sul livello del mare',
  'sobre el nivel del mar', 'harvest', 'raccolto',
  'cosecha', 'colheita', 'recolte', 'ernte', 'freshly roasted',
  'fresh roasted', 'roasted on', 'roast date', 'data di tostatura',
  'tostato il', 'torrefatto il', 'tostado el', 'torrado em', 'torrefie le',
  'gerostet am',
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
  // Quality and marketing words.
  'premium', 'gourmet', 'selection', 'selezione', 'seleccion', 'selecao',
  'selected', 'selezionato', 'seleccionado', 'selecionado', 'selectionne',
  'ausgewahlt', 'quality', 'qualita', 'calidad', 'qualidade', 'qualite',
  'qualitat', 'finest', 'craft', 'small batch', 'blend', 'miscela', 'mezcla',
  'mistura', 'melange', 'mischung', 'fresh', 'fresco', 'fresca', 'frais',
  'frisch', 'cafe especial', 'cafe de especialidad', 'cafe de specialite',
  'caffe speciale', 'speciale', 'spezialitatenkaffee', 'specialty grade',
  'sca', 'cupping score', 'score', 'punti', 'puntos', 'pontos', 'points',
  'punkte',
  // Roast and grind words that are not a name.
  'roasted', 'roasted coffee', 'caffe tostato', 'tostato', 'tostado',
  'cafe tostado', 'torrado', 'cafe torrado', 'torrefatto', 'torrefie',
  'cafe torrefie', 'gerostet', 'gerosteter kaffee', 'rohkaffee',
  'ground coffee', 'caffe macinato', 'cafe molido', 'cafe moido',
  'cafe moulu', 'gemahlen', 'gemahlener kaffee', 'for espresso',
  'per espresso', 'para espresso', 'pour espresso', 'fur espresso',
  'for filter', 'per filtro', 'para filtro', 'pour filtre', 'fur filter',
  // Weights and packaging.
  'g', 'gr', 'kg', 'grammi', 'gramos', 'gramas', 'grammes', 'gramm', 'bag',
  'sacchetto', 'bolsa', 'sacola', 'sachet', 'tute', 'valve', 'valvola',
  'aroma valve', 'one way valve', 'recyclable', 'riciclabile', 'reciclable',
  'reciclavel', 'recyclable', 'recyclingfahig', 'compostable', 'tear here',
  'strappare qui', 'abrir aqui', 'ouvrir ici', 'hier offnen',
  // Dates, storage, legal.
  'use by', 'scadenza', 'caducidad', 'validade', 'vencimento', 'dlc',
  'expiry', 'expiry date', 'bbe', 'mhd', 'storage', 'conservazione',
  'conservar', 'conservation', 'lagerung', 'allergens', 'allergeni',
  'alergenos', 'allergenes', 'allergene', 'contains', 'contiene', 'contem',
  'contient', 'enthalt', 'vegan', 'gluten free', 'senza glutine',
  'decaf', 'decaffeinated', 'decaffeinato', 'descafeinado', 'decafeine',
  'entkoffeiniert', 'koffeinfrei', 'www', 'http', 'https', 'follow us',
  'seguici', 'siguenos', 'suivez nous', 'folge uns', 'enjoy', 'buon caffe',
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

/// Characters that separate the values of a list ("Apple, Lime / Plum").
const List<String> listSeparators = [',', ';', '/', '&', '+', '·', '•', '|'];

/// Separators that count only before a space ("rose. melon", "Dota - Tarrazú"),
/// so "1.5", "St.Helena" or "Yirga-Chefe" stay whole.
const List<String> spacedListSeparators = ['.', '-', '–', '—'];

/// Words that separate the values of a list.
const List<String> listWords = ['and', 'e', 'y', 'und', 'et'];

/// Where an unknown value on a field's line goes (default: the same field).
const Map<ScanField, ScanField> newValueTarget = {
  ScanField.origin: ScanField.region,
};

/// Kinds whose bare words are too common to trust without context.
const Set<ScanField> needsContext = {
  ScanField.roastLevel,
  ScanField.process,
  ScanField.flavor,
};

/// When one bare word is both kinds, the key wins over the listed kinds
/// ("Colombia" is the country, not the variety).
const Map<ScanField, Set<ScanField>> outranks = {
  ScanField.origin: {ScanField.variety},
};
