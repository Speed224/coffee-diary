import '../../../core/equipment/water_params.dart';

/// What the water review reads: the photos and the values the form already
/// has (their chips start off).
class WaterScanRequest {
  /// Creates a request.
  const WaterScanRequest({
    required this.images,
    this.filled = const {},
    this.newWater = false,
    this.nameFilled = false,
    this.brandFilled = false,
  });

  /// Image paths, front first.
  final List<String> images;

  /// Params the water form already has a value for.
  final Set<WaterParam> filled;

  /// A new water: the review offers the waters the user already has
  /// ("Update this water", ADR-0045).
  final bool newWater;

  /// Whether the form already has a name (its chip starts off).
  final bool nameFilled;

  /// Whether the form already has a brand (its chip starts off).
  final bool brandFilled;
}

/// What the water review fills in: the chosen values and, optionally, the
/// text read for the notes, the name and brand of a known water, or the
/// known water to update instead.
class WaterPrefill {
  /// Creates a prefill.
  const WaterPrefill({
    required this.values,
    this.notes,
    this.name,
    this.brand,
    this.waterId,
  });

  /// The chosen values.
  final WaterValues values;

  /// All text read, when the user added it to the notes.
  final String? notes;

  /// The name picked from a known water.
  final String? name;

  /// The brand picked from a known water.
  final String? brand;

  /// "Update this water": the known water that takes [values] and [notes]
  /// instead of the form that opened the review.
  final String? waterId;

  /// The values and notes only, for the form of [waterId].
  WaterPrefill get valuesOnly => WaterPrefill(values: values, notes: notes);
}
