import '../../../core/catalog/catalog_kind.dart';
import 'text_fold.dart';

/// A coffee form field the scan can fill, in form order.
enum ScanField {
  /// Who roasted the coffee (text).
  roaster,

  /// The coffee's own name (text).
  name,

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

/// The result of reading a label.
class LabelScan {
  /// Creates a scan result.
  const LabelScan({
    this.suggestions = const [],
    this.preselected = const {},
    this.lines = const [],
  });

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
  const ScanRequest({required this.images, this.filled = const {}});

  /// Image paths, front first.
  final List<String> images;

  /// Fields the form already has a value for (no preselection).
  final Set<ScanField> filled;
}

/// The values the review hands back to the coffee form.
class CoffeePrefill {
  /// Creates a prefill.
  const CoffeePrefill({
    this.texts = const {},
    this.itemIds = const {},
    this.notes,
  });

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
