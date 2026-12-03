import 'label_match.dart';
import 'text_fold.dart';

// Names the app already knows (coffees, roasters, waters), found in OCR text
// that may misread letters, drop or add spaces, or space letters out
// ("D A R I"). Pure Dart; built on demand when a review opens (ADR-0046).

/// Letter pairs the OCR writes for one letter, folded first ("rn" for "m").
const ocrMultiConfusions = [('rn', 'm'), ('vv', 'w'), ('cl', 'd')];

/// Characters the OCR mixes up, folded to one of them ("1", "i" -> "l").
const ocrConfusions = {'0': 'o', '1': 'l', 'i': 'l', '5': 's', '8': 'b'};

final _letters = RegExp(r'^\p{L}+$', unicode: true);

/// Whether [compact] (folded) is a plain word: letters only, no digit and
/// none of the [ocrMultiConfusions] pairs. Nothing in it looks misread.
bool isPlainWord(String compact) =>
    _letters.hasMatch(compact) &&
    !ocrMultiConfusions.any((p) => compact.contains(p.$1));

/// Whether [text] may read as a name of [nameLength] letters through the OCR
/// confusions alone: a plain word never does for 4–5 letter names ("ball" is
/// not "Bali", "dara" not "Clara"), so ordinary words stay themselves.
bool confusionAllowed(int nameLength, String text) =>
    nameLength > 5 || !isPlainWord(text);

/// [compact] (folded, no spaces) with the OCR confusions folded: both sides
/// of a comparison go through it ("lev1ssima" and "levissima" agree).
String ocrFold(String compact) {
  var s = compact;
  for (final (from, to) in ocrMultiConfusions) {
    s = s.replaceAll(from, to);
  }
  final out = StringBuffer();
  for (final c in s.split('')) {
    out.write(ocrConfusions[c] ?? c);
  }
  return out.toString();
}

/// Edits a name of [length] folded letters tolerates beyond the OCR
/// confusions: below 4 letters none, not even a confusion (-1); then
/// [maxEdits] (0 below 6, 1 from 6, 2 from 11).
int ocrMaxEdits(int length) => length < 4 ? -1 : maxEdits(length);

/// Scores of [nameSimilarity]; tests pin them.
abstract final class KnownScores {
  /// Same letters, spaces aside.
  static const exact = 1.0;

  /// Same letters once the OCR confusions are folded.
  static const confusion = 0.98;
}

final _spacedLetters = RegExp(
  r'(?<![\p{L}\d])\p{L}(?: \p{L}){2,}(?![\p{L}\d])',
  unicode: true,
);

/// [text] with runs of three or more single letters joined ("D A R I
/// Coffee" -> "DARI Coffee"); a wider gap keeps the words apart.
String joinSpacedLetters(String text) =>
    text.replaceAllMapped(_spacedLetters, (m) => m[0]!.replaceAll(' ', ''));

/// How well [text] reads as [name], both folded (spaces are ignored): 1 when
/// equal, [KnownScores.confusion] when only OCR confusions differ (and
/// [confusionAllowed]), else
/// `1 - edits / length` within [ocrMaxEdits]; null past it.
double? nameSimilarity(String name, String text) {
  final a = name.replaceAll(' ', '');
  final b = text.replaceAll(' ', '');
  if (a.isEmpty || b.isEmpty) return null;
  if (a == b) return KnownScores.exact;
  final allowed = ocrMaxEdits(a.length);
  if (allowed < 0) return null;
  final sa = ocrFold(a);
  final sb = ocrFold(b);
  if (sa == sb) {
    return confusionAllowed(a.length, b) ? KnownScores.confusion : null;
  }
  if (allowed == 0) return null;
  final d = boundedDistance(sa, sb, allowed, transpositions: true);
  if (d == null) return null;
  final longest = sa.length > sb.length ? sa.length : sb.length;
  return 1 - d / longest;
}

/// Most tokens a window holds, unless the name itself is longer.
const maxWindowTokens = 4;

/// The best [nameSimilarity] of [name] over the token windows of [line]
/// (both folded tokens; windows of 1 to [maxWindowTokens] tokens, or one
/// more than the name); `whole` when the window is the whole line.
({double score, bool whole})? bestWindow(List<String> name, List<String> line) {
  if (name.isEmpty || line.isEmpty) return null;
  final target = name.join();
  final widest = name.length + 1 > maxWindowTokens
      ? name.length + 1
      : maxWindowTokens;
  ({double score, bool whole})? best;
  for (var i = 0; i < line.length; i++) {
    final buf = StringBuffer();
    for (var n = 1; n <= widest && i + n <= line.length; n++) {
      buf.write(line[i + n - 1]);
      final window = buf.toString();
      if (window.length > target.length + 2) break;
      final s = nameSimilarity(target, window);
      if (s == null) continue;
      final whole = i == 0 && n == line.length;
      if (best == null ||
          s > best.score ||
          (s == best.score && whole && !best.whole)) {
        best = (score: s, whole: whole);
      }
    }
  }
  return best;
}

/// The folded tokens of each of [lines], letter-spaced runs joined.
List<List<String>> foldedLines(Iterable<String> lines) => [
  for (final l in lines)
    if (tokens(foldText(joinSpacedLetters(l))) case final t when t.isNotEmpty)
      t,
];
