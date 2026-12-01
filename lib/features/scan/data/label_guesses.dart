import 'label_layout.dart';
import 'label_lexicon.dart';
import 'label_match.dart';
import 'label_text_fields.dart';
import 'scan_models.dart';
import 'scan_scores.dart';
import 'text_fold.dart';

// Guesses of the text fields that need no catalog: roaster lines and logos,
// name candidates, regions under a country (ADR-0024).

final _digitsOnly = RegExp(r'^\d+$');

/// Whether [l] may be a name: no context, 3–40 characters, not a "roasted
/// in" line, and some word that is neither boilerplate nor a number.
bool nameEligible(ScanLine l, LabelLexicon lex) {
  if (l.context != null || l.raw.length < 3 || l.raw.length > 40) {
    return false;
  }
  final words = [
    for (final t in foldedTokens(stripNoisePatterns(l.raw))) t.text,
  ];
  if (coveredBy(l.words, lex.negatives).isNotEmpty) return false;
  final blocked = coveredBy(words, lex.boilerplate);
  return [
    for (var i = 0; i < words.length; i++)
      if (!blocked.contains(i) && !_digitsOnly.hasMatch(words[i])) i,
  ].isNotEmpty;
}

/// Whether [l] holds a roaster word ("… Coffee Roasters"), tolerating an
/// OCR typo in a long one-word roaster word ("Torrefattor!") that is not
/// itself boilerplate ("roasted").
bool isRoasterLine(ScanLine l, LabelLexicon lex) {
  if (coveredBy(l.words, lex.roasterWords).isNotEmpty) return true;
  final blocked = coveredBy(l.words, lex.boilerplate);
  for (var i = 0; i < l.words.length; i++) {
    final w = l.words[i];
    final allowed = maxEdits(w.length);
    if (allowed == 0 || blocked.contains(i)) continue;
    for (final r in lex.roasterWords) {
      if (r.tokens.length == 1 &&
          boundedDistance(w, r.compact, allowed) != null) {
        return true;
      }
    }
  }
  return false;
}

/// Logos standing on a roaster line ("NOWHERE" over "Future Coffee
/// Roasters"): a line at least twice as tall right above it, by the id of
/// the roaster line.
Map<int, ScanLine> roasterLogos(List<ScanLine> lines, LabelLexicon lex) => {
  for (final l in lines)
    if (!l.noise && l.context == null && isRoasterLine(l, lex))
      for (final logo in lines)
        if (logo.page == l.page &&
            !logo.noise &&
            logo.context == null &&
            !isRoasterLine(logo, lex) &&
            logo.ocr.height >= 2 * l.ocr.height &&
            isBelow(logo.ocr, l.ocr))
          if (_wordsOnly.hasMatch(logo.raw)) l.id: logo,
};

final _wordsOnly = RegExp(r"^[\p{L}][\p{L}\s&'.-]*$", unicode: true);

/// Roaster guesses that need no catalog: "Roasted by: x", lines with a roaster
/// word (without a leading "a product of", joined to their [logos]), web
/// addresses, and the largest line of the front [eligible] lines.
List<ScanSuggestion> roasterGuesses(
  List<ScanLine> lines,
  LabelLexicon lex,
  List<ScanLine> eligible,
  Map<int, ScanLine> logos,
) {
  final out = <ScanSuggestion>[];
  for (final l in lines) {
    final web = webRoasterName(l.raw);
    if (web != null) {
      out.add(textSuggestion(ScanField.roaster, web, ScanScores.roasterWeb));
    }
    if (l.noise) continue;
    if (l.context == ScanField.roaster && l.restRaw.length >= 2) {
      out.add(
        textSuggestion(ScanField.roaster, l.restRaw, ScanScores.roasterBy),
      );
    } else if (l.context == null &&
        l.raw.length <= 60 &&
        isRoasterLine(l, lex)) {
      // "A product of Verve Coffee Roasters" -> "Verve Coffee Roasters", but
      // "Coffee Roasters" stays whole.
      final lead = [...lex.fillers, ...lex.boilerplate];
      var skip = leadingRun(l.words, lead);
      final rest = l.words.sublist(skip);
      final generic = coveredBy(rest, [...lead, ...lex.roasterWords]);
      if (generic.length == rest.length) skip = 0;
      final text = l.raw.substring(l.tokens[skip].start);
      out.add(textSuggestion(ScanField.roaster, text, ScanScores.roasterLine));
      final logo = logos[l.id];
      if (logo != null) {
        final joined = '${logo.raw} $text';
        out.add(
          textSuggestion(ScanField.roaster, joined, ScanScores.roasterLine),
        );
      }
    }
  }
  if (eligible.isNotEmpty) {
    final largest = eligible.reduce(
      (a, b) => b.ocr.height > a.ocr.height ? b : a,
    );
    out.add(
      textSuggestion(ScanField.roaster, largest.raw, ScanScores.roasterLargest),
    );
  }
  return out;
}

/// A smaller line right under a front line that is just a country
/// ("Colombia" / "Quindio - Buenavista"), offered as the region; [origins]
/// are the ids of lines with an origin match.
Iterable<ScanSuggestion> regionsUnderOrigin(
  Set<int> origins,
  List<ScanLine> front,
  List<ScanLine> eligible,
) sync* {
  for (final o in front) {
    if (o.context != null || !origins.contains(o.id)) continue;
    final under = eligible.where(
      (l) => l.ocr.height <= 0.8 * o.ocr.height && isBelow(o.ocr, l.ocr),
    );
    if (under.isEmpty) continue;
    final l = under.reduce((a, b) => b.ocr.top < a.ocr.top ? b : a);
    yield ScanSuggestion(
      field: ScanField.region,
      text: displayCase(l.raw),
      score: ScanScores.newValue,
    );
  }
}
