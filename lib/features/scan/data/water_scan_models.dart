import '../../../core/equipment/water_params.dart';

/// What the water review reads: the photos and the values the form already
/// has (their chips start off).
class WaterScanRequest {
  /// Creates a request.
  const WaterScanRequest({required this.images, this.filled = const {}});

  /// Image paths, front first.
  final List<String> images;

  /// Params the water form already has a value for.
  final Set<WaterParam> filled;
}

/// What the water review fills in: the chosen values and, optionally, the
/// text read for the notes.
class WaterPrefill {
  /// Creates a prefill.
  const WaterPrefill({required this.values, this.notes});

  /// The chosen values.
  final WaterValues values;

  /// All text read, when the user added it to the notes.
  final String? notes;
}
