import 'scan_models.dart';
import 'text_fold.dart';

// "Is this a coffee I already have?" (owner feedback 2026-12-01): scores the
// user's coffees (archived ones too) against a label by name and roaster,
// with origin and varieties as tie-break. Pure; words are folded like the
// parser's.

/// A coffee the user already has, as the matcher sees it.
class KnownCoffee {
  /// Creates the summary of coffee [id].
  const KnownCoffee({
    required this.id,
    required this.name,
    this.roaster,
    this.originIds = const {},
    this.varietyIds = const {},
    this.hasPhoto = false,
  });

  /// Coffee id.
  final String id;

  /// Its name.
  final String name;

  /// Its roaster, if any.
  final String? roaster;

  /// Origin catalog ids.
  final Set<String> originIds;

  /// Variety catalog ids.
  final Set<String> varietyIds;

  /// Whether it already has a photo.
  final bool hasPhoto;
}

/// A coffee the label probably is, with a 0–1 [score].
class CoffeeMatch {
  /// Creates a match.
  const CoffeeMatch(this.coffee, this.score);

  /// The coffee.
  final KnownCoffee coffee;

  /// Confidence 0–1.
  final double score;

  @override
  String toString() => 'CoffeeMatch(${coffee.name} $score)';
}

/// Weights and thresholds of [matchCoffees]; tests pin them.
abstract final class MatchScores {
  /// Weight of the name.
  static const name = 0.55;

  /// Weight of the roaster.
  static const roaster = 0.35;

  /// Roaster part of a coffee saved without roaster: name alone never reaches
  /// [sure] without the origin and the varieties agreeing.
  static const noRoaster = 0.15;

  /// Bonus when an origin agrees.
  static const origin = 0.05;

  /// Bonus when a variety agrees.
  static const variety = 0.05;

  /// A name or roaster found inside a longer line counts this much.
  static const inside = 0.7;

  /// From this score up the review offers "Add a bag".
  static const sure = 0.85;

  /// Matches this close to the best are listed together.
  static const close = 0.1;

  /// At most this many matches are listed.
  static const maxListed = 3;
}

double _similarity(String a, String b) {
  if (a.isEmpty || b.isEmpty) return 0;
  final longest = a.length > b.length ? a.length : b.length;
  final d = boundedDistance(a, b, longest) ?? longest;
  return 1 - d / longest;
}

/// How well [target] (folded) is written in one of [texts] (folded): whole,
/// or inside a longer text (discounted by [MatchScores.inside]).
double _found(String target, List<String> texts) {
  final want = tokens(target);
  if (want.isEmpty) return 0;
  var best = 0.0;
  for (final text in texts) {
    final have = tokens(text);
    if (have.length <= want.length) {
      final s = _similarity(target, text);
      if (s > best) best = s;
      continue;
    }
    for (var i = 0; i + want.length <= have.length; i++) {
      final window = have.sublist(i, i + want.length).join(' ');
      final s = _similarity(target, window) * MatchScores.inside;
      if (s > best) best = s;
    }
  }
  return best;
}

/// The coffees [scan] probably is, best first: only those from
/// [MatchScores.sure] up and within [MatchScores.close] of the best.
List<CoffeeMatch> matchCoffees(LabelScan scan, Iterable<KnownCoffee> coffees) {
  final texts = <String>{
    for (final s in scan.suggestions)
      if (s.field == ScanField.name || s.field == ScanField.roaster)
        foldText(s.text),
    for (final l in scan.lines) foldText(l),
  }.where((t) => t.isNotEmpty).toList();
  final origins = {for (final s in scan.of(ScanField.origin)) ?s.itemId};
  final varieties = {for (final s in scan.of(ScanField.variety)) ?s.itemId};
  final out = <CoffeeMatch>[];
  for (final c in coffees) {
    final roaster = foldText(c.roaster ?? '');
    var score = MatchScores.name * _found(foldText(c.name), texts);
    score += roaster.isEmpty
        ? MatchScores.noRoaster
        : MatchScores.roaster * _found(roaster, texts);
    if (c.originIds.any(origins.contains)) score += MatchScores.origin;
    if (c.varietyIds.any(varieties.contains)) score += MatchScores.variety;
    if (score >= MatchScores.sure) out.add(CoffeeMatch(c, score));
  }
  if (out.isEmpty) return out;
  out.sort((a, b) => b.score.compareTo(a.score));
  final top = out.first.score;
  return [
    for (final m in out)
      if (top - m.score <= MatchScores.close) m,
  ].take(MatchScores.maxListed).toList();
}
