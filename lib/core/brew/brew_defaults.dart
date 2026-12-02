import '../db/app_database.dart';
import '../stock/stock_math.dart';

/// What a new brew starts with (B2).
class BrewDefaults {
  /// Creates the defaults.
  const BrewDefaults({
    required this.methodId,
    required this.lotId,
    this.waterId,
  });

  /// The method preselected.
  final String methodId;

  /// The bag preselected, or null.
  final String? lotId;

  /// The water preselected, or null (WA9).
  final String? waterId;
}

/// Picks the starting method and bag of a new brew.
///
/// [sortedMethods] must be non-empty and in picker order: the first method
/// that is not archived wins (the first one when all are). [lastLotId] is the
/// bag of the latest brew; it is kept only while it exists and is not archived.
/// [lastWaterId] is the water of the latest brew, kept by the same rule
/// against [waters].
BrewDefaults chooseBrewDefaults({
  required List<BrewMethod> sortedMethods,
  required String? lastLotId,
  required List<LotChoice> choices,
  required String? lastWaterId,
  required List<Water> waters,
}) {
  final method =
      sortedMethods.where((m) => !m.archived).firstOrNull ??
      sortedMethods.first;
  final usable = choices.any(
    (c) => c.stock.lot.id == lastLotId && !c.stock.lot.archived,
  );
  final water = waters.any((w) => w.id == lastWaterId && !w.archived);
  return BrewDefaults(
    methodId: method.id,
    lotId: usable ? lastLotId : null,
    waterId: water ? lastWaterId : null,
  );
}
