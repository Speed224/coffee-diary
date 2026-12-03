import 'known_names.dart';
import 'label_lexicon.dart';
import 'scan_models.dart';
import 'text_fold.dart';

/// Edits tolerated for a word of [length] letters: none below 6, one from 6,
/// two from 11 (OCR typos, ADR-0024).
int maxEdits(int length) => length >= 11 ? 2 : (length >= 6 ? 1 : 0);

/// A heading found at the start of a line ("Origin:", "Lavorazione").
typedef Heading = ({ScanField field, int tokenCount});

/// The field keyword that starts [tokens], longest first, tolerating typos
/// only against keywords of as many words ("Torrefattor!" is not
/// "torrefatto da").
Heading? headingAt(LabelLexicon lex, List<String> tokens) {
  final limit = tokens.length < 4 ? tokens.length : 4;
  for (var k = limit; k >= 1; k--) {
    final compact = tokens.take(k).join();
    for (final e in lex.keywords.entries) {
      for (final kw in e.value) {
        if (kw.compact == compact) return (field: e.key, tokenCount: k);
      }
    }
  }
  for (var k = limit; k >= 1; k--) {
    final compact = tokens.take(k).join();
    final allowed = maxEdits(compact.length);
    if (allowed == 0) continue;
    for (final e in lex.keywords.entries) {
      for (final kw in e.value) {
        if (kw.tokens.length == k &&
            boundedDistance(compact, kw.compact, allowed) != null) {
          return (field: e.key, tokenCount: k);
        }
      }
    }
  }
  return null;
}

/// How many leading [tokens] are made of [phrases] ("a product of …"); at
/// least one token is always left.
int leadingRun(List<String> tokens, List<Phrase> phrases) {
  var from = 0;
  for (var moved = true; moved && from < tokens.length;) {
    moved = false;
    for (final p in phrases) {
      if (p.tokens.length < tokens.length - from &&
          findRun(tokens.sublist(from), p.tokens, 0) == 0) {
        from += p.tokens.length;
        moved = true;
        break;
      }
    }
  }
  return from;
}

/// Token indexes covered by any of [phrases].
Set<int> coveredBy(List<String> tokens, List<Phrase> phrases) {
  final out = <int>{};
  for (final p in phrases) {
    var at = findRun(tokens, p.tokens, 0);
    while (at >= 0) {
      for (var j = 0; j < p.tokens.length; j++) {
        out.add(at + j);
      }
      at = findRun(tokens, p.tokens, at + 1);
    }
  }
  return out;
}

/// A catalog match: the token span [start, end) and the entries it may mean.
class SpanMatch {
  /// Creates a match.
  const SpanMatch(this.start, this.end, this.edits, this.entries);

  /// First token of the span.
  final int start;

  /// Token after the span.
  final int end;

  /// Edit distance (0 = exact).
  final int edits;

  /// Entries sharing the matched label (several when ambiguous).
  final List<LexEntry> entries;

  /// Whether the two spans share a token.
  bool overlaps(SpanMatch o) => start < o.end && o.start < end;
}

/// Non-overlapping catalog matches in [tokens]: longest span first, then
/// fewer edits. Boilerplate and "roasted in" phrases never match; keywords
/// only match exactly. A span equal to a label once OCR confusions are
/// folded ("K0na", 4+ letters, [confusionAllowed]) counts as one edit
/// (ADR-0046).
List<SpanMatch> matchSpans(LabelLexicon lex, List<String> tokens) {
  final blocked = coveredBy(tokens, [...lex.boilerplate, ...lex.negatives]);
  final keyword = coveredBy(tokens, [
    for (final k in lex.keywords.values) ...k,
  ]);
  final found = <SpanMatch>[];
  final longest = lex.maxTokens + 1;
  for (var i = 0; i < tokens.length; i++) {
    final buf = StringBuffer();
    for (var n = 1; n <= longest && i + n <= tokens.length; n++) {
      buf.write(tokens[i + n - 1]);
      final compact = buf.toString();
      if (compact.length > lex.maxCompact + 2) break;
      final span = [for (var j = i; j < i + n; j++) j];
      if (span.every(blocked.contains)) continue;
      final hit = lex.exact[compact];
      if (hit != null) {
        found.add(SpanMatch(i, i + n, 0, hit));
        continue;
      }
      if (span.every(keyword.contains)) continue;
      final confused = [
        if (compact.length >= 4)
          for (final e in lex.byOcr[ocrFold(compact)] ?? const <LexEntry>[])
            if (confusionAllowed(e.phrase.compact.length, compact)) e,
      ];
      if (confused.isNotEmpty) {
        found.add(SpanMatch(i, i + n, 1, confused));
        continue;
      }
      final fuzzy = _fuzzy(lex, compact);
      if (fuzzy != null) found.add(SpanMatch(i, i + n, fuzzy.$1, fuzzy.$2));
    }
  }
  found.sort((a, b) {
    int chars(SpanMatch m) =>
        tokens.sublist(m.start, m.end).fold(0, (n, t) => n + t.length);
    final byChars = chars(b).compareTo(chars(a));
    if (byChars != 0) return byChars;
    final byEdits = a.edits.compareTo(b.edits);
    return byEdits != 0 ? byEdits : a.start.compareTo(b.start);
  });
  final out = <SpanMatch>[];
  for (final m in found) {
    if (!out.any(m.overlaps)) out.add(m);
  }
  out.sort((a, b) => a.start.compareTo(b.start));
  return out;
}

(int, List<LexEntry>)? _fuzzy(LabelLexicon lex, String compact) {
  if (compact.length < 6) return null;
  final ocr = ocrFold(compact);
  int? best;
  var bestEntries = <LexEntry>[];
  for (var len = ocr.length - 2; len <= ocr.length + 2; len++) {
    for (final e in lex.byLength[len] ?? const <LexEntry>[]) {
      final allowed = maxEdits(ocr.length < len ? ocr.length : len);
      if (allowed == 0) continue;
      final d = boundedDistance(
        ocr,
        e.phrase.ocr,
        allowed,
        transpositions: true,
      );
      if (d == null) continue;
      if (best == null || d < best) {
        best = d;
        bestEntries = [e];
      } else if (d == best) {
        bestEntries.add(e);
      }
    }
  }
  return best == null ? null : (best, bestEntries);
}
