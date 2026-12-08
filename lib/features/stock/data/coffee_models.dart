import '../../../core/catalog/catalog_kind.dart';
import '../../../core/db/app_database.dart';
import '../../../core/stock/altitude.dart';
import '../../../core/stock/coffee_origins.dart';
import '../../../core/utils/text.dart';

/// Form values of a coffee (immutable); validated by the repository.
class CoffeeDraft {
  /// Creates a draft; [itemIds] holds the picked catalog ids per kind.
  const CoffeeDraft({
    required this.name,
    this.roaster,
    this.farm,
    this.notes,
    this.photoPath,
    this.labelColor,
    this.itemIds = const {},
    this.origins = const [],
  });

  /// Coffee name (required, non-blank).
  final String name;

  /// Roaster name.
  final String? roaster;

  /// Farm or producer.
  final String? farm;

  /// Free notes.
  final String? notes;

  /// The photo as a relative path `photos/<uuid>.jpg` (null = no photo).
  final String? photoPath;

  /// The generated label's colour as a `LabelColor` name (null = Automatic,
  /// ADR-0052); checked with [checkLabelColor].
  final String? labelColor;

  /// Selected catalog item ids per kind of the coffee itself (roast level,
  /// flavours; at most one for single kinds).
  final Map<CatalogKind, List<String>> itemIds;

  /// The origins in order (R20): 0..[maxCoffeeOrigins]; an origin with no
  /// value at all is not saved (RB6).
  final List<CoffeeOriginDraft> origins;
}

/// Form values of one origin of a coffee (R20, ADR-0060).
class CoffeeOriginDraft {
  /// Creates a draft; [itemIds] holds the picked ids of the origin's kinds.
  const CoffeeOriginDraft({
    this.percent,
    this.region,
    this.altitude,
    this.itemIds = const {},
  });

  /// Whole percent 1-100, only with two or more origins (null = equal share).
  final int? percent;

  /// Region within the country.
  final String? region;

  /// Growing altitude (null = unknown), checked with [checkAltitude].
  final Altitude? altitude;

  /// Picked catalog ids per origin kind (species, country, process,
  /// varieties).
  final Map<CatalogKind, List<String>> itemIds;

  /// Whether nothing is set (RB6).
  bool get isEmpty =>
      percent == null &&
      blankToNull(region) == null &&
      altitude == null &&
      itemIds.values.every((ids) => ids.isEmpty);
}

/// One origin of a coffee with its catalog values (R20).
class CoffeeOriginView {
  /// Creates a view.
  const CoffeeOriginView({required this.origin, required this.items});

  /// The origin row.
  final CoffeeOrigin origin;

  /// Its catalog values per origin kind (kinds with no value are absent).
  final Map<CatalogKind, List<CatalogItem>> items;

  /// Growing altitude, or null.
  Altitude? get altitude =>
      Altitude.of(origin.altitudeMinM, origin.altitudeMaxM);
}

/// A coffee with its resolved catalog values.
class CoffeeView {
  /// Creates a view.
  const CoffeeView({
    required this.coffee,
    required this.items,
    this.origins = const [],
  });

  /// The coffee row.
  final Coffee coffee;

  /// Its catalog values per kind (kinds with no value are absent): the
  /// coffee's own and those of every origin, deduplicated, in origin order.
  final Map<CatalogKind, List<CatalogItem>> items;

  /// Its origins in order (R20); empty = nothing known about the origin.
  final List<CoffeeOriginView> origins;

  /// Whether it is a roaster blend (two or more origins).
  bool get isBlend => origins.length > 1;

  /// The effective share (0-1) of each origin (RB5).
  List<double> get shares =>
      originShares([for (final o in origins) o.origin.percent]);
}
