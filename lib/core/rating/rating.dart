import '../utils/text.dart';

/// The taste attributes a rating may score, in UI order.
enum RatingAttribute { aroma, acidity, body, sweetness, aftertaste }

/// Lowest allowed score.
const int minScore = 1;

/// Highest allowed score.
const int maxScore = 10;

/// Form values of a rating (immutable); validated by [checkRating].
class RatingDraft {
  /// Creates a draft.
  const RatingDraft({
    required this.overall,
    this.scores = const {},
    this.flavorIds = const [],
    this.notes,
  });

  /// Overall score, 1 to 10.
  final int overall;

  /// Attribute scores; an absent key means not rated.
  final Map<RatingAttribute, int> scores;

  /// Catalog ids of the flavor tags.
  final List<String> flavorIds;

  /// Free notes; blank is stored as null.
  final String? notes;
}

/// The one score rule: [RatingDraft.overall] and every attribute score in
/// 1..10 (a [RangeError] otherwise), notes trimmed with blank as null, flavor
/// ids de-duplicated keeping their order. Returns the normalized draft.
RatingDraft checkRating(RatingDraft d) {
  void check(int score, String name) {
    if (score < minScore || score > maxScore) {
      throw RangeError.range(score, minScore, maxScore, name);
    }
  }

  check(d.overall, 'overall');
  for (final e in d.scores.entries) {
    check(e.value, e.key.name);
  }
  return RatingDraft(
    overall: d.overall,
    scores: Map.of(d.scores),
    flavorIds: d.flavorIds.toSet().toList(),
    notes: blankToNull(d.notes),
  );
}
