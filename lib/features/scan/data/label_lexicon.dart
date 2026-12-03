import 'known_names.dart';
import 'label_keywords.dart' as words;
import 'scan_models.dart';
import 'text_fold.dart';

/// One word of the catalog (or a roaster) the label can mention.
class LexiconTerm {
  /// For a roaster or a coffee name [itemId] is the stored spelling.
  const LexiconTerm(this.field, this.itemId, this.text);

  /// The form field the value belongs to.
  final ScanField field;

  /// Catalog item id (roaster, name: the spelling to propose).
  final String itemId;

  /// A label of the value, in any language.
  final String text;
}

/// A folded word list entry: the tokens and the same without spaces.
class Phrase {
  /// Creates a phrase from already folded [tokens].
  Phrase(this.tokens) : compact = tokens.join(), ocr = ocrFold(tokens.join());

  /// Folds [text] into a phrase; null when nothing is left.
  static Phrase? of(String text) {
    final t = foldedTokens(text).map((e) => e.text).toList();
    return t.isEmpty ? null : Phrase(t);
  }

  /// Folded tokens.
  final List<String> tokens;

  /// The tokens joined without spaces ("SL 28" = "sl28").
  final String compact;

  /// [compact] with the OCR confusions folded ([ocrFold]).
  final String ocr;
}

/// One lexicon entry (ADR-0024).
class LexEntry {
  /// Creates an entry.
  const LexEntry({
    required this.field,
    required this.itemId,
    required this.label,
    required this.phrase,
    required this.hasKeyword,
  });

  /// The form field.
  final ScanField field;

  /// Catalog item id (roaster: the spelling).
  final String itemId;

  /// The label as written (suggestion text; the UI shows the catalog label).
  final String label;

  /// The folded label.
  final Phrase phrase;

  /// The label holds one of its field's keywords ("medium roast").
  final bool hasKeyword;

  /// Number of tokens of the label.
  int get tokenCount => phrase.tokens.length;
}

/// Everything the parser knows, as plain sendable data (no AppLocalizations,
/// no database): catalog labels, aliases, roasters and the word lists.
class LabelLexicon {
  LabelLexicon._({
    required this.entries,
    required this.exact,
    required this.byOcr,
    required this.byLength,
    required this.maxTokens,
    required this.maxCompact,
    required this.keywords,
    required this.boilerplate,
    required this.negatives,
    required this.roasterWords,
    required this.fillers,
    required this.needsContext,
    required this.outranks,
    required this.newValueTarget,
  });

  /// Builds the index from [terms]; the word lists default to the data files.
  factory LabelLexicon.fromTerms(
    Iterable<LexiconTerm> terms, {
    Map<ScanField, List<String>> keywords = words.fieldKeywords,
    List<String> boilerplate = words.boilerplateWords,
    List<String> negatives = words.originNegativePhrases,
    List<String> roasterWords = words.roasterWords,
    List<String> fillers = words.newValueFillers,
    Set<ScanField> needsContext = words.needsContext,
    Map<ScanField, Set<ScanField>> outranks = words.outranks,
    Map<ScanField, ScanField> newValueTarget = words.newValueTarget,
  }) {
    final kw = <ScanField, List<Phrase>>{
      for (final e in keywords.entries) e.key: _phrases(e.value),
    };
    final seen = <String>{};
    final entries = <LexEntry>[];
    for (final t in terms) {
      final phrase = Phrase.of(t.text);
      if (phrase == null) continue;
      if (!seen.add('${t.field.name}|${t.itemId}|${phrase.compact}')) continue;
      entries.add(
        LexEntry(
          field: t.field,
          itemId: t.itemId,
          label: t.text.trim(),
          phrase: phrase,
          hasKeyword: (kw[t.field] ?? const []).any(
            (k) => _containsRun(phrase.tokens, k.tokens),
          ),
        ),
      );
    }
    final exact = <String, List<LexEntry>>{};
    final byOcr = <String, List<LexEntry>>{};
    final byLength = <int, List<LexEntry>>{};
    var maxTokens = 1;
    var maxCompact = 1;
    for (final e in entries) {
      exact.putIfAbsent(e.phrase.compact, () => []).add(e);
      byOcr.putIfAbsent(e.phrase.ocr, () => []).add(e);
      byLength.putIfAbsent(e.phrase.ocr.length, () => []).add(e);
      if (e.tokenCount > maxTokens) maxTokens = e.tokenCount;
      if (e.phrase.compact.length > maxCompact) {
        maxCompact = e.phrase.compact.length;
      }
    }
    return LabelLexicon._(
      entries: entries,
      exact: exact,
      byOcr: byOcr,
      byLength: byLength,
      maxTokens: maxTokens,
      maxCompact: maxCompact,
      keywords: kw,
      boilerplate: _phrases(boilerplate),
      negatives: _phrases(negatives),
      roasterWords: _phrases(roasterWords),
      fillers: _phrases(fillers),
      needsContext: needsContext,
      outranks: outranks,
      newValueTarget: newValueTarget,
    );
  }

  /// All entries.
  final List<LexEntry> entries;

  /// Entries by their space-less folded label.
  final Map<String, List<LexEntry>> exact;

  /// Entries by their OCR-folded label ([Phrase.ocr]).
  final Map<String, List<LexEntry>> byOcr;

  /// Entries by length of the OCR-folded label (fuzzy search buckets).
  final Map<int, List<LexEntry>> byLength;

  /// Tokens of the longest label.
  final int maxTokens;

  /// Characters of the longest space-less label.
  final int maxCompact;

  /// Field keywords, folded.
  final Map<ScanField, List<Phrase>> keywords;

  /// Boilerplate phrases, folded.
  final List<Phrase> boilerplate;

  /// Origin-negative phrases, folded.
  final List<Phrase> negatives;

  /// Roaster words, folded.
  final List<Phrase> roasterWords;

  /// Filler words dropped from the start of a new value.
  final List<Phrase> fillers;

  /// Fields whose bare words need context.
  final Set<ScanField> needsContext;

  /// Kinds that win over other kinds for the same bare word.
  final Map<ScanField, Set<ScanField>> outranks;

  /// Where an unknown value on a field's line goes.
  final Map<ScanField, ScanField> newValueTarget;

  /// Whether [compact] is exactly a label of the catalog.
  bool hasExact(String compact) => exact.containsKey(compact);

  static List<Phrase> _phrases(Iterable<String> texts) => [
    for (final t in texts) ?Phrase.of(t),
  ];
}

/// Whether [run] occurs as consecutive tokens inside [tokens].
bool _containsRun(List<String> tokens, List<String> run) =>
    findRun(tokens, run, 0) >= 0;

/// Index of the first occurrence of [run] in [tokens] from [from], or -1.
int findRun(List<String> tokens, List<String> run, int from) {
  for (var i = from; i + run.length <= tokens.length; i++) {
    var ok = true;
    for (var j = 0; j < run.length; j++) {
      if (tokens[i + j] != run[j]) {
        ok = false;
        break;
      }
    }
    if (ok) return i;
  }
  return -1;
}
