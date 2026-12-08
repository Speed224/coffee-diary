/// The kinds of catalog values and their behaviour (ADR-0008).
///
/// Built-in keys are the ARB `select` cases; they are never renamed or removed.
enum CatalogKind {
  /// Country of origin; keys are ISO 3166-1 alpha-2 codes.
  origin(
    multiple: false,
    sortByLabel: false,
    perOrigin: true,
    // By production, USDA FAS 2025/26 (July 2026), then FAOSTAT 2024
    // (spec f1 §2.8).
    builtInKeys: [
      'BR', 'VN', 'CO', 'ID', 'ET', 'UG', 'IN', 'HN', 'PE', 'MX', 'GT', 'NI', //
      'CN', 'TZ', 'CI', 'CR', 'CD', 'TH', 'KE', 'MG', 'PG', 'SV', 'VE', 'CM',
      'LA', 'PH', 'YE', 'DO', 'BO', 'EC', 'RW', 'MW', 'TL', 'MM', 'ZM', 'AO',
      'BI', 'JM', 'PA', 'CU', 'HT', 'US', 'TW', 'PR', 'ZW', 'NP', 'AU',
    ],
  ),

  /// Green coffee processing method.
  process(
    multiple: false,
    sortByLabel: true,
    perOrigin: true,
    builtInKeys: [
      'washed',
      'natural',
      'honey',
      'pulpedNatural',
      'wetHulled',
      'anaerobic',
      'carbonicMaceration',
    ],
  ),

  /// Roast level, ordered from light to dark.
  roastLevel(
    multiple: false,
    sortByLabel: false,
    perOrigin: false,
    builtInKeys: ['light', 'mediumLight', 'medium', 'mediumDark', 'dark'],
  ),

  /// Coffee varieties (several per coffee).
  variety(
    multiple: true,
    sortByLabel: true,
    perOrigin: true,
    builtInKeys: [
      'bourbon', 'typica', 'caturra', 'catuai', 'mundoNovo', 'pacas', //
      'villaSarchi', 'pacamara', 'maragogipe', 'gesha', 'sl28', 'sl34',
      'ruiru11', 'batian', 'castillo', 'colombia', 'catimor', 'sarchimor',
      'ethiopianLandrace', 'java', 'sidra', 'pinkBourbon', 'yellowBourbon',
      'laurina', 'marsellesa', 'parainema', 'wushWush', 'robusta', 'liberica',
    ],
  ),

  /// Flavor notes (several per coffee and per rating), as the SCA wheel
  /// vocabulary in wheel order (ADR-0016).
  flavor(
    multiple: true,
    sortByLabel: false,
    perOrigin: false,
    builtInKeys: [
      'fruity',
      'berry',
      'blackberry',
      'raspberry',
      'blueberry',
      'strawberry',
      'blackcurrant',
      'driedFruit',
      'raisin',
      'prune',
      'otherFruit',
      'coconut',
      'cherry',
      'pomegranate',
      'pineapple',
      'grape',
      'apple',
      'peach',
      'pear',
      'apricot',
      'plum',
      'mango',
      'passionFruit',
      'citrusFruit',
      'grapefruit',
      'orange',
      'lemon',
      'lime',
      'bergamot',
      'sourFermented',
      'sour',
      'alcoholFermented',
      'winey',
      'whiskey',
      'fermented',
      'overripe',
      'greenVegetative',
      'oliveOil',
      'raw',
      'underRipe',
      'peapod',
      'fresh',
      'darkGreen',
      'vegetative',
      'hayLike',
      'herbLike',
      'beany',
      'paperyMusty',
      'stale',
      'cardboard',
      'papery',
      'woody',
      'cedar',
      'moldyDamp',
      'mustyDusty',
      'mustyEarthy',
      'animalic',
      'meatyBrothy',
      'phenolic',
      'chemical',
      'bitter',
      'salty',
      'medicinal',
      'petroleum',
      'skunky',
      'rubber',
      'roasted',
      'pipeTobacco',
      'tobacco',
      'burnt',
      'acrid',
      'ashy',
      'smoky',
      'brownRoast',
      'cereal',
      'grain',
      'malt',
      'spices',
      'pungent',
      'pepper',
      'blackPepper',
      'brownSpice',
      'anise',
      'nutmeg',
      'cinnamon',
      'clove',
      'nuttyCocoa',
      'nutty',
      'peanut',
      'hazelnut',
      'almond',
      'cocoa',
      'chocolate',
      'darkChocolate',
      'milkChocolate',
      'sweet',
      'brownSugar',
      'molasses',
      'mapleSyrup',
      'caramel',
      'honey',
      'vanilla',
      'vanillin',
      'overallSweet',
      'sweetAromatics',
      'floral',
      'blackTea',
      'chamomile',
      'rose',
      'jasmine',
      'hibiscus',
    ],
    builtInParents: {
      'berry': 'fruity',
      'blackberry': 'berry',
      'raspberry': 'berry',
      'blueberry': 'berry',
      'strawberry': 'berry',
      'blackcurrant': 'berry',
      'driedFruit': 'fruity',
      'raisin': 'driedFruit',
      'prune': 'driedFruit',
      'otherFruit': 'fruity',
      'coconut': 'otherFruit',
      'cherry': 'otherFruit',
      'pomegranate': 'otherFruit',
      'pineapple': 'otherFruit',
      'grape': 'otherFruit',
      'apple': 'otherFruit',
      'peach': 'otherFruit',
      'pear': 'otherFruit',
      'apricot': 'otherFruit',
      'plum': 'otherFruit',
      'mango': 'otherFruit',
      'passionFruit': 'otherFruit',
      'citrusFruit': 'fruity',
      'grapefruit': 'citrusFruit',
      'orange': 'citrusFruit',
      'lemon': 'citrusFruit',
      'lime': 'citrusFruit',
      'bergamot': 'citrusFruit',
      'sour': 'sourFermented',
      'alcoholFermented': 'sourFermented',
      'winey': 'alcoholFermented',
      'whiskey': 'alcoholFermented',
      'fermented': 'alcoholFermented',
      'overripe': 'alcoholFermented',
      'oliveOil': 'greenVegetative',
      'raw': 'greenVegetative',
      'underRipe': 'greenVegetative',
      'peapod': 'greenVegetative',
      'fresh': 'greenVegetative',
      'darkGreen': 'greenVegetative',
      'vegetative': 'greenVegetative',
      'hayLike': 'greenVegetative',
      'herbLike': 'greenVegetative',
      'beany': 'greenVegetative',
      'stale': 'paperyMusty',
      'cardboard': 'paperyMusty',
      'papery': 'paperyMusty',
      'woody': 'paperyMusty',
      'cedar': 'paperyMusty',
      'moldyDamp': 'paperyMusty',
      'mustyDusty': 'paperyMusty',
      'mustyEarthy': 'paperyMusty',
      'animalic': 'paperyMusty',
      'meatyBrothy': 'paperyMusty',
      'phenolic': 'paperyMusty',
      'bitter': 'chemical',
      'salty': 'chemical',
      'medicinal': 'chemical',
      'petroleum': 'chemical',
      'skunky': 'chemical',
      'rubber': 'chemical',
      'pipeTobacco': 'roasted',
      'tobacco': 'roasted',
      'burnt': 'roasted',
      'acrid': 'burnt',
      'ashy': 'burnt',
      'smoky': 'burnt',
      'brownRoast': 'burnt',
      'cereal': 'roasted',
      'grain': 'cereal',
      'malt': 'cereal',
      'pungent': 'spices',
      'pepper': 'spices',
      'blackPepper': 'pepper',
      'brownSpice': 'spices',
      'anise': 'brownSpice',
      'nutmeg': 'brownSpice',
      'cinnamon': 'brownSpice',
      'clove': 'brownSpice',
      'nutty': 'nuttyCocoa',
      'peanut': 'nutty',
      'hazelnut': 'nutty',
      'almond': 'nutty',
      'cocoa': 'nuttyCocoa',
      'chocolate': 'cocoa',
      'darkChocolate': 'cocoa',
      'milkChocolate': 'cocoa',
      'brownSugar': 'sweet',
      'molasses': 'brownSugar',
      'mapleSyrup': 'brownSugar',
      'caramel': 'brownSugar',
      'honey': 'brownSugar',
      'vanilla': 'sweet',
      'vanillin': 'sweet',
      'overallSweet': 'sweet',
      'sweetAromatics': 'sweet',
      'blackTea': 'floral',
      'chamomile': 'floral',
      'rose': 'floral',
      'jasmine': 'floral',
      'hibiscus': 'floral',
    },
  ),

  /// Coffee species of an origin (R20, ADR-0060). Appended last: the enum is
  /// stored by name and the order of the origin block is [originKinds].
  species(
    multiple: false,
    sortByLabel: false,
    perOrigin: true,
    builtInKeys: ['arabica', 'robusta', 'liberica', 'excelsa'],
  );

  const CatalogKind({
    required this.multiple,
    required this.sortByLabel,
    required this.perOrigin,
    required this.builtInKeys,
    this.builtInParents = const {},
  });

  /// Whether a coffee may have several values of this kind.
  final bool multiple;

  /// Whether the value lives on a coffee's origin (true) or on the coffee
  /// itself (false), R20.
  final bool perOrigin;

  /// Sort by label (true) or keep built-in key order (false).
  final bool sortByLabel;

  /// Ordered built-in keys, seeded on every open.
  final List<String> builtInKeys;

  /// Child key to parent key for built-ins that form a tree (ADR-0016);
  /// roots and custom values have no entry.
  final Map<String, String> builtInParents;

  /// The root of [key]'s tree; a key without a parent is its own root.
  String rootOf(String key) {
    var at = key;
    for (var parent = builtInParents[at]; parent != null;) {
      at = parent;
      parent = builtInParents[at];
    }
    return at;
  }
}

/// The kinds an origin holds, in the order of its form block (R20).
const List<CatalogKind> originKinds = [
  CatalogKind.species,
  CatalogKind.origin,
  CatalogKind.process,
  CatalogKind.variety,
];
