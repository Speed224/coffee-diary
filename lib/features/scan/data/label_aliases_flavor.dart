/// Extra label words per flavor key: the most common notes in ES, PT, FR, DE
/// (plus a few EN variants). Folded on load.
const Map<String, List<String>> flavorAliases = {
  'fruity': ['afrutado', 'frutado', 'fruité', 'fruchtig', 'fruttato'],
  'berry': [
    'berries', 'frutas del bosque', 'frutti di bosco', 'fruits des bois', //
    'waldbeeren', 'frutos silvestres', 'bayas',
    'frutos rojos', 'frutas vermelhas', 'fruits rouges', 'beeren', //
    'red berries', 'red fruits', 'frutti rossi',
  ],
  'blackberry': ['mora', 'amora', 'mûre', 'brombeere'],
  'raspberry': ['frambuesa', 'framboesa', 'framboise', 'himbeere'],
  'blueberry': ['arándano', 'mirtilo', 'myrtille', 'blaubeere'],
  'strawberry': ['fresa', 'morango', 'fraise', 'erdbeere'],
  'blackcurrant': [
    'grosella negra', 'groselha preta', 'cassis', 'schwarze johannisbeere', //
    'ribes nero',
  ],
  'driedFruit': [
    'frutas secas', 'fruits secs', 'trockenfrüchte', 'frutta secca', //
    'dried fruits',
  ],
  'cherry': ['cherries', 'cereza', 'cereja', 'cerise', 'kirsche', 'cherries'],
  'plum': ['plums', 'ciruela', 'ameixa', 'pflaume', 'prugna'],
  'peach': [
    'peaches',
    'durazno',
    'melocotón',
    'pêssego',
    'pêche',
    'pfirsich',
    'pesca',
  ],
  'apricot': ['albaricoque', 'damasco', 'abricot', 'aprikose', 'albicocca'],
  'apple': [
    'green apple',
    'manzana verde',
    'maçã verde',
    'pomme verte',
    'grüner apfel',
    'mela verde',
    'manzana',
    'maçã',
    'pomme',
    'apfel',
    'mela',
  ],
  'pear': ['pera', 'poire', 'birne'],
  'mango': ['manga'],
  'pineapple': ['piña', 'abacaxi', 'ananas'],
  'passionFruit': [
    'maracuyá', 'maracujá', 'maracuja', 'fruit de la passion', //
    'passionsfrucht', 'frutto della passione',
  ],
  'grape': ['uva', 'traube', 'weintraube'],
  'citrusFruit': [
    'cítrico', 'citrico', 'citrique', 'zitrusfrucht', 'agrume', 'citrica', //
    'cítricos', 'agrumes', 'zitrusfrüchte', 'agrumi', 'citrus', //
    'citrus fruits',
  ],
  'grapefruit': ['toronja', 'pomelo', 'pamplemousse', 'pompelmo'],
  'orange': ['naranja', 'laranja', 'apfelsine', 'arancia'],
  'lemon': ['limón', 'limão', 'citron', 'zitrone', 'limone'],
  'lime': ['lima', 'limette'],
  'bergamot': ['bergamota', 'bergamotte', 'bergamotto'],
  'winey': [
    'wine',
    'vino',
    'vinho',
    'vin',
    'wein',
    'vinoso',
    'vineux',
    'weinig',
    'wine like',
  ],
  'smoky': [
    'smoke',
    'smokey',
    'ahumado',
    'defumado',
    'fumé',
    'rauchig',
    'affumicato',
  ],
  'woody': ['madera', 'madeira', 'bois', 'holzig', 'legnoso'],
  'cedar': ['cedro', 'cèdre', 'zeder'],
  'tobacco': ['pipe tobacco', 'tabaco', 'tabac', 'tabak', 'tabacco'],
  'malt': ['malta', 'malz'],
  'spices': [
    'spicy',
    'speziato',
    'especiado',
    'épicé',
    'würzig',
    'especias',
    'especiarias',
    'épices',
    'gewürze',
    'spezie',
  ],
  'pepper': ['pimienta', 'pimenta', 'poivre', 'pfeffer', 'pepe'],
  'anise': ['anís', 'anis', 'anice'],
  'nutmeg': [
    'nuez moscada', 'noz-moscada', 'noix de muscade', 'muskatnuss', //
    'noce moscata',
  ],
  'cinnamon': ['canela', 'cannelle', 'zimt', 'cannella'],
  'clove': [
    'clavo', 'cravo', 'clou de girofle', 'nelke', 'chiodi di garofano', //
    'chiodo di garofano',
  ],
  'nutty': [
    'nuts',
    'nussig',
    'frutos secos',
    'noix',
    'noci',
    'nueces',
    'nozes',
  ],
  'hazelnut': ['avellana', 'avelã', 'noisette', 'haselnuss', 'nocciola'],
  'almond': ['almendra', 'amêndoa', 'amande', 'mandel', 'mandorla'],
  'cocoa': ['cacao', 'cacau', 'kakao'],
  'chocolate': ['chocolat', 'schokolade', 'cioccolato', 'chocolate'],
  'darkChocolate': [
    'chocolate negro', 'chocolate amargo', 'chocolate oscuro', //
    'chocolat noir', 'dunkle schokolade', 'zartbitterschokolade',
    'dark chocolate', 'cioccolato fondente', 'chocolate preto',
  ],
  'milkChocolate': [
    'chocolate con leche', 'chocolate ao leite', 'chocolat au lait', //
    'milchschokolade', 'vollmilchschokolade', 'cioccolato al latte',
  ],
  'sweet': ['dulce', 'doce', 'doux', 'süß', 'dolce'],
  'brownSugar': [
    'rapadura',
    'cassonade',
    'azúcar de caña',
    'zucchero grezzo',
    'muscovado', //
    'azúcar moreno', 'azúcar morena', 'açúcar mascavo', 'sucre roux', //
    'brauner zucker', 'zucchero di canna', 'panela', 'panela sugar',
  ],
  'molasses': ['melaza', 'melaço', 'mélasse', 'melasse', 'melassa'],
  'mapleSyrup': [
    'jarabe de arce',
    'sirop d’érable',
    'sciroppo d’acero',
    'maple',
    'sirope de arce',
    'xarope de bordo',
    'ahornsirup',
  ],
  'caramel': ['toffee', 'caramelo', 'karamell', 'caramello', 'caramelle'],
  'honey': ['miel', 'mel', 'honig', 'miele'],
  'vanilla': ['vainilla', 'baunilha', 'vanille', 'vaniglia'],
  'floral': [
    'flowery',
    'floral notes',
    'flores',
    'fleurs',
    'blumig',
    'floreale',
    'florais',
    'flowers',
  ],
  'rose': ['rosa', 'rosen', 'rose petals'],
  'jasmine': ['jazmín', 'jasmim', 'jasmin', 'gelsomino'],
  'chamomile': ['manzanilla', 'camomila', 'camomille', 'kamille', 'camomilla'],
  'blackTea': [
    'té negro', 'chá preto', 'thé noir', 'schwarztee', 'tè nero', //
    'black tea',
  ],
  'coconut': ['coco', 'noix de coco', 'kokos', 'cocco'],
  'raisin': ['pasas', 'passas', 'raisins secs', 'rosinen', 'uvetta'],
  'hibiscus': [
    'flor de jamaica', 'hibisco', 'hibiscus flower', 'hibiskus', //
    'ibisco',
  ],
  'peanut': [
    'cacahuate', 'cacahuete', 'maní', 'amendoim', 'cacahuète', 'erdnuss', //
    'arachide', 'arachidi',
  ],
  'pomegranate': ['granada', 'romã', 'grenade', 'granatapfel', 'melograno'],
  'blackPepper': [
    'pimienta negra', 'pimenta preta', 'poivre noir', 'schwarzer pfeffer', //
    'pepe nero',
  ],
  'prune': ['ciruela pasa', 'ameixa seca', 'pruneau', 'backpflaume'],
};
