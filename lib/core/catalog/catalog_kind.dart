/// The kinds of catalog values and their behaviour (ADR-0008).
///
/// Built-in keys are the ARB `select` cases; they are never renamed or removed.
enum CatalogKind {
  /// Country of origin; keys are ISO 3166-1 alpha-2 codes.
  origin(
    multiple: false,
    sortByLabel: true,
    builtInKeys: [
      'AO', 'AU', 'BI', 'BO', 'BR', 'CD', 'CI', 'CM', 'CN', 'CO', 'CR', 'CU', //
      'DO', 'EC', 'ET', 'GT', 'HN', 'HT', 'ID', 'IN', 'JM', 'KE', 'LA', 'MG',
      'MM', 'MW', 'MX', 'NI', 'NP', 'PA', 'PE', 'PG', 'PH', 'PR', 'RW', 'SV',
      'TH', 'TL', 'TW', 'TZ', 'UG', 'US', 'VE', 'VN', 'YE', 'ZM', 'ZW',
    ],
  ),

  /// Green coffee processing method.
  process(
    multiple: false,
    sortByLabel: true,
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
    builtInKeys: ['light', 'mediumLight', 'medium', 'mediumDark', 'dark'],
  ),

  /// Coffee varieties (several per coffee).
  variety(
    multiple: true,
    sortByLabel: true,
    builtInKeys: [
      'bourbon', 'typica', 'caturra', 'catuai', 'mundoNovo', 'pacas', //
      'villaSarchi', 'pacamara', 'maragogipe', 'gesha', 'sl28', 'sl34',
      'ruiru11', 'batian', 'castillo', 'colombia', 'catimor', 'sarchimor',
      'ethiopianLandrace', 'java', 'sidra', 'pinkBourbon', 'yellowBourbon',
      'laurina', 'marsellesa', 'parainema', 'wushWush', 'robusta', 'liberica',
    ],
  ),

  /// Flavor notes (several per coffee; reused by brews in M5).
  flavor(
    multiple: true,
    sortByLabel: true,
    builtInKeys: [
      'blackberry', 'blueberry', 'raspberry', 'strawberry', 'cherry', //
      'blackcurrant', 'grape', 'apple', 'pear', 'peach', 'apricot', 'plum',
      'lemon', 'lime', 'orange', 'grapefruit', 'bergamot', 'pineapple',
      'mango', 'passionFruit', 'raisin', 'jasmine', 'rose', 'hibiscus',
      'blackTea', 'honey', 'caramel', 'brownSugar', 'molasses', 'vanilla',
      'chocolate', 'darkChocolate', 'milkChocolate', 'cocoa', 'hazelnut',
      'almond', 'peanut', 'cinnamon', 'clove', 'blackPepper', 'tobacco',
      'cedar', 'winey',
    ],
  );

  const CatalogKind({
    required this.multiple,
    required this.sortByLabel,
    required this.builtInKeys,
  });

  /// Whether a coffee may have several values of this kind.
  final bool multiple;

  /// Sort by label (true) or keep built-in key order (false).
  final bool sortByLabel;

  /// Ordered built-in keys, seeded on every open.
  final List<String> builtInKeys;
}
