import '../../../core/catalog/catalog_kind.dart';
import '../../../core/stock/altitude.dart';
import 'text_fold.dart';

/// A coffee form field the scan can fill, in form order.
enum ScanField {
  /// Who roasted the coffee (text).
  roaster,

  /// The coffee's own name (text).
  name,

  /// Coffee species (R20).
  species(CatalogKind.species),

  /// Country of origin.
  origin(CatalogKind.origin),

  /// Processing method.
  process(CatalogKind.process),

  /// Roast level.
  roastLevel(CatalogKind.roastLevel),

  /// Varieties (several).
  variety(CatalogKind.variety),

  /// Flavor notes (several).
  flavor(CatalogKind.flavor),

  /// Region inside the origin (text).
  region,

  /// Farm or producer (text).
  farm;

  const ScanField([this.kind]);

  /// The catalog the field draws from; null for a text field.
  final CatalogKind? kind;

  /// Whether the field takes several values.
  bool get multiple => kind?.multiple ?? false;

  /// The field that fills a catalog [kind].
  static ScanField forKind(CatalogKind kind) =>
      values.firstWhere((f) => f.kind == kind);
}

/// One value the scan proposes; [itemId] null on a catalog field is a new
/// custom value named [text].
class ScanSuggestion {
  /// Creates a suggestion with a [score] from 0 to 1.
  const ScanSuggestion({
    required this.field,
    required this.text,
    this.itemId,
    required this.score,
  });

  /// The form field it fills.
  final ScanField field;

  /// Text to show (and to store for text fields and new values).
  final String text;

  /// Catalog item id; null for text fields and new values.
  final String? itemId;

  /// Confidence 0–1.
  final double score;

  /// Whether this is a new custom catalog value.
  bool get isNew => field.kind != null && itemId == null;

  /// `<field>|<itemId or folded text>`; identity of the suggestion.
  String get key => '${field.name}|${itemId ?? foldText(text)}';

  @override
  bool operator ==(Object other) => other is ScanSuggestion && other.key == key;

  @override
  int get hashCode => key.hashCode;

  @override
  String toString() =>
      'ScanSuggestion($key "$text" ${score.toStringAsFixed(2)})';
}

/// A bag field the scan can fill (the coffee form's first bag, a new bag).
enum BagFact {
  /// Roast date, next to a roast heading.
  roastDate,

  /// Net weight in grams.
  weight,

  /// Price, with a currency mark.
  price,
}

/// What a label says about the bag itself.
class BagFacts {
  /// Creates the facts; every value is optional.
  const BagFacts({this.roastDate, this.weightGrams, this.price});

  /// Roast date (date-only UTC), never in the future.
  final DateTime? roastDate;

  /// Net weight in whole grams (ounces converted).
  final int? weightGrams;

  /// Price as printed.
  final double? price;

  /// The facts that have a value, in form order.
  Set<BagFact> get present => {
    if (roastDate != null) BagFact.roastDate,
    if (weightGrams != null) BagFact.weight,
    if (price != null) BagFact.price,
  };

  /// Only the facts in [keep].
  BagFacts only(Set<BagFact> keep) => BagFacts(
    roastDate: keep.contains(BagFact.roastDate) ? roastDate : null,
    weightGrams: keep.contains(BagFact.weight) ? weightGrams : null,
    price: keep.contains(BagFact.price) ? price : null,
  );

  @override
  String toString() => 'BagFacts($roastDate, $weightGrams g, $price)';
}

/// The result of reading a label.
class LabelScan {
  /// Creates a scan result.
  const LabelScan({
    this.suggestions = const [],
    this.preselected = const {},
    this.lines = const [],
    this.bag = const BagFacts(),
    this.altitude,
  });

  /// The coffee's altitude, read only with a unit or an altitude heading
  /// (ADR-0042); offered preselected unless the form has one.
  final Altitude? altitude;

  /// Roast date, weight and price read from the label. Each is read only with
  /// its heading, unit or currency, so all are offered preselected.
  final BagFacts bag;

  /// Grouped by [ScanField] order, best first.
  final List<ScanSuggestion> suggestions;

  /// Keys of the suggestions chosen by default.
  final Set<String> preselected;

  /// All text read, in page order.
  final List<String> lines;

  /// The suggestions of one [field], best first.
  List<ScanSuggestion> of(ScanField field) => [
    for (final s in suggestions)
      if (s.field == field) s,
  ];
}

/// What the coffee form passes to the review route (`extra`).
class ScanRequest {
  /// Creates a request; `images[0]` is the coffee photo's source.
  const ScanRequest({
    required this.images,
    this.filled = const {},
    this.newCoffee = false,
    this.bagFilled = const {},
    this.altitudeFilled = false,
  });

  /// Image paths, front first.
  final List<String> images;

  /// Fields the form already has a value for (no preselection).
  final Set<ScanField> filled;

  /// A new coffee: the review offers the bag facts and the coffees the user
  /// already has ("Add a bag?").
  final bool newCoffee;

  /// Bag fields the form already has a value for (no preselection).
  final Set<BagFact> bagFilled;

  /// Whether the form already has an altitude (no preselection).
  final bool altitudeFilled;
}

/// What the review pops: a [CoffeePrefill] or a [ScanAddBag].
sealed class ScanOutcome {
  const ScanOutcome();
}

/// "Add a bag" to coffee [coffeeId] instead of creating a new coffee.
class ScanAddBag extends ScanOutcome {
  /// Creates the outcome; [bag] prefills the bag form.
  const ScanAddBag({
    required this.coffeeId,
    this.bag = const BagFacts(),
    this.usePhoto = false,
    this.photoPath,
  });

  /// The coffee the label is.
  final String coffeeId;

  /// Bag values to prefill.
  final BagFacts bag;

  /// Whether the photo becomes that coffee's photo (it had none).
  final bool usePhoto;

  /// The stored photo handed to the bag form (set by the coffee form when
  /// [usePhoto]); it is saved with the bag or deleted.
  final String? photoPath;

  /// A copy carrying the stored [photoPath].
  ScanAddBag withPhoto(String? photoPath) => ScanAddBag(
    coffeeId: coffeeId,
    bag: bag,
    usePhoto: usePhoto,
    photoPath: photoPath,
  );
}

/// The values the review hands back to the coffee form.
class CoffeePrefill extends ScanOutcome {
  /// Creates a prefill.
  const CoffeePrefill({
    this.texts = const {},
    this.itemIds = const {},
    this.notes,
    this.bag = const BagFacts(),
    this.altitude,
  });

  /// The coffee's altitude, when picked.
  final Altitude? altitude;

  /// Values for the first bag.
  final BagFacts bag;

  /// roaster, name, region, farm.
  final Map<ScanField, String> texts;

  /// Catalog item ids per kind (new custom values already created).
  final Map<CatalogKind, List<String>> itemIds;

  /// Text to append to the notes.
  final String? notes;
}

/// Single kinds: replaced when the prefill has a value; multi kinds: added,
/// order kept, no duplicates.
Map<CatalogKind, List<String>> mergeItemIds(
  Map<CatalogKind, List<String>> current,
  CoffeePrefill p,
) {
  final out = {
    for (final e in current.entries) e.key: [...e.value],
  };
  for (final e in p.itemIds.entries) {
    if (e.value.isEmpty) continue;
    if (e.key.multiple) {
      final list = out.putIfAbsent(e.key, () => []);
      for (final id in e.value) {
        if (!list.contains(id)) list.add(id);
      }
    } else {
      out[e.key] = [e.value.first];
    }
  }
  return out;
}

/// Appends [extra] to [notes] after a blank line; blanks are ignored.
String appendNotes(String notes, String? extra) {
  final add = extra?.trim() ?? '';
  if (add.isEmpty) return notes;
  final base = notes.trimRight();
  return base.isEmpty ? add : '$base\n\n$add';
}
