import 'coffee_match.dart';
import 'known_names.dart';
import 'text_fold.dart';

// "Is this a water I already have?" (ADR-0045): the user's waters (synced
// and archived ones too) found in a label by name and brand, tolerating OCR
// errors. Pure.

/// A water the user already has, as the matcher sees it.
class KnownWater {
  /// Creates the summary of water [id].
  const KnownWater({required this.id, required this.name, this.brand});

  /// Water id.
  final String id;

  /// Its name.
  final String name;

  /// Its brand, if any.
  final String? brand;
}

/// A water the label probably is, with a 0–1 [score].
class WaterMatch {
  /// Creates a match.
  const WaterMatch(this.water, this.score);

  /// The water.
  final KnownWater water;

  /// Confidence 0–1.
  final double score;

  @override
  String toString() => 'WaterMatch(${water.name} $score)';
}

/// The best window score of [name] in any of [lines] (folded tokens).
double _found(String? name, List<List<String>> lines) {
  final words = tokens(foldText(name ?? ''));
  var best = 0.0;
  for (final line in lines) {
    final s = bestWindow(words, line)?.score ?? 0;
    if (s > best) best = s;
  }
  return best;
}

/// The waters [lines] probably are, best first ([listedMatches] rules): the
/// name, or the mean of name and brand when the water has a brand (so
/// "Naturale" of another brand is not a match).
List<WaterMatch> matchWaters(
  Iterable<String> lines,
  Iterable<KnownWater> waters,
) {
  final folded = foldedLines(lines);
  return listedMatches([
    for (final w in waters)
      WaterMatch(
        w,
        w.brand?.trim().isNotEmpty ?? false
            ? (_found(w.name, folded) + _found(w.brand, folded)) / 2
            : _found(w.name, folded),
      ),
  ], (m) => m.score);
}
