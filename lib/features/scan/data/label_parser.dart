import 'dart:isolate';

import '../../../core/platform/ocr_page.dart';
import 'known_names.dart';
import 'label_bag_facts.dart';
import 'label_guesses.dart';
import 'label_layout.dart';
import 'label_lexicon.dart';
import 'label_match.dart';
import 'label_new_values.dart';
import 'label_text_fields.dart';
import 'scan_models.dart';
import 'scan_scores.dart';
import 'text_fold.dart';

export 'scan_scores.dart';

/// Parses [pages] in a background isolate (the lexicon and pages are plain
/// data).
Future<LabelScan> parseLabelInIsolate(
  LabelLexicon lexicon,
  List<OcrPage> pages, {
  Set<ScanField> filled = const {},
  DateTime? today,
}) {
  final now = today ?? DateTime.now();
  return Isolate.run(
    () => LabelParser(lexicon).parse(pages, filled: filled, today: now),
  );
}

const _eps = 1e-9;

/// One value found on a line, before merging.
class _Hit {
  _Hit(this.suggestion, this.lineId);
  final ScanSuggestion suggestion;
  final int lineId;
}

/// Reads a bag label: catalog-driven matching, field keywords and layout, all
/// from the [lexicon] (ADR-0024). Pure and deterministic.
class LabelParser {
  /// Creates a parser over [lexicon].
  const LabelParser(this.lexicon);

  /// Catalog words, roasters and word lists.
  final LabelLexicon lexicon;

  /// Reads [pages]; `pages[0]` is the front. [filled] fields get no
  /// preselection; [today] (default now) bounds the roast date.
  LabelScan parse(
    List<OcrPage> raw, {
    Set<ScanField> filled = const {},
    DateTime? today,
  }) {
    final pages = [for (final p in raw) _joinSpaced(p)];
    final lines = [
      for (var p = 0; p < pages.length; p++)
        ...prepareLines(p, pages[p], lexicon),
    ];
    final hits = <_Hit>[];
    final matched = <int>{}; // ids of lines fully explained by the catalog
    for (final l in lines) {
      if (l.noise || l.headingOnly) continue;
      _readLine(l, hits, matched);
    }
    final logos = roasterLogos(lines, lexicon);
    final logoIds = {for (final l in logos.values) l.id};
    // Sideways, doubtful, roaster and logo lines say nothing of the name's
    // size and are never names.
    final front = [
      for (final l in lines)
        if (l.page == 0 &&
            !l.noise &&
            !isVertical(l.ocr) &&
            !isLowConfidence(l.ocr) &&
            !isRoasterLine(l, lexicon) &&
            !logoIds.contains(l.id))
          l,
    ];
    final eligible = [
      for (final l in front)
        if (nameEligible(l, lexicon) && !matched.contains(l.id)) l,
    ];
    final maxHeight = front.fold(
      0.0,
      (m, l) => l.ocr.height > m ? l.ocr.height : m,
    );
    for (final s in roasterGuesses(lines, lexicon, eligible, logos)) {
      hits.add(_Hit(s, -1));
    }
    for (final s in nameGuesses(eligible, maxHeight)) {
      hits.add(_Hit(s, -1));
    }
    final origins = {
      for (final h in hits)
        if (h.suggestion.field == ScanField.origin) h.lineId,
    };
    for (final s in regionsUnderOrigin(origins, front, eligible)) {
      hits.add(_Hit(s, -1));
    }
    final grouped = _group(hits);
    return LabelScan(
      suggestions: [for (final f in ScanField.values) ...grouped[f] ?? []],
      preselected: _preselect(grouped, filled),
      lines: [for (final l in lines) l.ocr.text],
      bag: readBagFacts(pages, today ?? DateTime.now()),
      altitude: readAltitude(pages),
    );
  }

  // Steps 2–6: catalog matches, new values, region and farm.
  void _readLine(ScanLine l, List<_Hit> hits, Set<int> matched) {
    final ctx = l.context;
    final negative = coveredBy(l.words, lexicon.negatives).isNotEmpty;
    final lowOcr = isLowConfidence(l.ocr);
    if (ctx == ScanField.region || ctx == ScanField.farm) {
      final text = displayCase(stripNoisePatterns(l.restRaw));
      if (text.length >= 2 && text.length <= 60 && !isNoise(text)) {
        hits.add(
          _Hit(
            ScanSuggestion(field: ctx!, text: text, score: ScanScores.keyValue),
            l.id,
          ),
        );
      }
    }
    final pieces = ctx != null && l.restRaw.isNotEmpty
        ? splitPieces(l.restRaw)
        : [l.raw];
    var covered = 0;
    final all = foldedTokens(l.raw).length;
    for (final piece in pieces) {
      final toks = foldedTokens(piece);
      final words = [for (final t in toks) t.text];
      final spans = matchSpans(lexicon, words);
      final used = <int>{};
      for (final span in spans) {
        final kept = _score(span, ctx, negative, lowOcr, words.length);
        if (kept.isEmpty) continue;
        for (var i = span.start; i < span.end; i++) {
          used.add(i);
        }
        for (final s in kept) {
          hits.add(_Hit(s, l.id));
        }
      }
      covered += used.length;
      if (ctx != null && ctx.kind != null) {
        for (final n in newValueGuesses(lexicon, ctx, piece, toks, used)) {
          hits.add(_Hit(n, l.id));
        }
      }
    }
    final blocked = coveredBy(l.words, lexicon.boilerplate).length;
    if (covered > 0 && covered + blocked >= all) matched.add(l.id);
  }

  List<ScanSuggestion> _score(
    SpanMatch span,
    ScanField? ctx,
    bool negative,
    bool lowOcr,
    int pieceLength,
  ) {
    var entries = span.entries;
    if (ctx != null && entries.any((e) => e.field == ctx)) {
      entries = [
        for (final e in entries)
          if (e.field == ctx) e,
      ];
    }
    // A coffee named like a catalog value ("Kenya") is that value here.
    if (entries.any((e) => e.field.kind != null)) {
      entries = [
        for (final e in entries)
          if (e.field != ScanField.name) e,
      ];
    }
    if (ctx == null) {
      final won = {for (final e in entries) ...?lexicon.outranks[e.field]};
      final rest = [
        for (final e in entries)
          if (e.hasKeyword || !won.contains(e.field)) e,
      ];
      if (rest.isNotEmpty) entries = rest;
    }
    final fields = {
      for (final e in entries)
        if (e.field.kind != null) e.field,
    };
    final base = switch (span.edits) {
      0 => ScanScores.exact,
      1 => ScanScores.oneEdit,
      _ => ScanScores.twoEdits,
    };
    final out = <ScanSuggestion>[];
    for (final e in entries) {
      var s = base;
      // A known roaster or coffee name: its stored spelling (ADR-0046). A
      // coffee name inside a longer line or under another field's heading
      // is more likely an ordinary word ("House of coffee", "Region: Cali").
      final known = e.field.kind == null;
      if (known) {
        final part =
            e.field == ScanField.name &&
            (span.start > 0 ||
                span.end < pieceLength ||
                (ctx != null && ctx != ScanField.name));
        final top = part ? ScanScores.knownPart : ScanScores.known;
        s = top - (ScanScores.exact - base);
      } else {
        final same = ctx == e.field;
        if (same || (ctx == null && e.hasKeyword)) {
          s += ScanScores.context;
        } else if (ctx != null) {
          s += ScanScores.otherContext;
        }
        // The two "no context" penalties do not stack: a bare ambiguous word
        // stays a (weak) suggestion instead of vanishing.
        final bare =
            lexicon.needsContext.contains(e.field) && !same && !e.hasKeyword;
        final ambiguous = fields.length >= 2 && ctx == null;
        if (bare && ambiguous) {
          s += ScanScores.noContext < ScanScores.ambiguous
              ? ScanScores.noContext
              : ScanScores.ambiguous;
        } else if (bare) {
          s += ScanScores.noContext;
        } else if (ambiguous) {
          s += ScanScores.ambiguous;
        }
        if (negative && e.field == ScanField.origin) s += ScanScores.negative;
      }
      if (lowOcr) s += ScanScores.lowOcr;
      if (s + _eps < ScanScores.keep) continue;
      out.add(
        ScanSuggestion(
          field: e.field,
          text: known ? e.itemId : e.label,
          itemId: known ? null : e.itemId,
          score: s.clamp(0.0, 1.0),
        ),
      );
    }
    return out;
  }

  // Step 10 (merge): same item / same folded text keeps the best score; each
  // extra line with the same catalog value adds the repeat bonus.
  Map<ScanField, List<ScanSuggestion>> _group(List<_Hit> hits) {
    final best = <String, ScanSuggestion>{};
    final lineIds = <String, Set<int>>{};
    for (final h in hits) {
      final s = h.suggestion;
      final prev = best[s.key];
      if (prev == null || s.score > prev.score) best[s.key] = s;
      if (h.lineId >= 0) (lineIds[s.key] ??= {}).add(h.lineId);
    }
    final out = <ScanField, List<ScanSuggestion>>{};
    for (final e in best.entries) {
      final s = e.value;
      var score = s.score;
      final extra = (lineIds[e.key]?.length ?? 1) - 1;
      if (extra > 0 && !s.isNew && s.score >= ScanScores.keep) {
        final bonus = ScanScores.repeat * extra;
        score += bonus > ScanScores.repeatMax ? ScanScores.repeatMax : bonus;
      }
      final fixed = score > 1 ? 1.0 : score;
      out
          .putIfAbsent(s.field, () => [])
          .add(
            ScanSuggestion(
              field: s.field,
              text: s.text,
              itemId: s.itemId,
              score: fixed,
            ),
          );
    }
    for (final e in out.entries) {
      e.value.sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        if (byScore != 0) return byScore;
        // Same score: the longer text ("Morning Glory" over "Glory") first.
        final byLength = b.text.length.compareTo(a.text.length);
        return byLength != 0 ? byLength : a.key.compareTo(b.key);
      });
      final cap = e.key == ScanField.flavor ? 12 : (e.key.kind != null ? 8 : 4);
      if (e.value.length > cap) e.value.removeRange(cap, e.value.length);
    }
    return out;
  }

  // Step 9.
  Set<String> _preselect(
    Map<ScanField, List<ScanSuggestion>> grouped,
    Set<ScanField> filled,
  ) {
    final out = <String>{};
    var roasterWords = const <String>{};
    for (final field in ScanField.values) {
      final list = grouped[field];
      if (list == null || list.isEmpty || filled.contains(field)) continue;
      final ok = [
        for (final s in list)
          if (!s.isNew && s.score + _eps >= ScanScores.select) s,
      ];
      if (ok.isEmpty) continue;
      if (field.multiple) {
        out.addAll(ok.map((s) => s.key));
      } else if (field.kind == null) {
        // A name made only of the roaster's words is its logo ("Verve").
        final pick = field == ScanField.name
            ? ok
                  .where((s) => !roasterWords.containsAll(_words(s.text)))
                  .firstOrNull
            : ok.first;
        if (pick == null) continue;
        out.add(pick.key);
        if (field == ScanField.roaster) roasterWords = _words(pick.text);
      } else {
        final rival =
            ok.length > 1 &&
            ok.first.score - ok[1].score <= ScanScores.rivalGap + _eps;
        if (!rival) out.add(ok.first.key);
      }
    }
    return out;
  }

  static Set<String> _words(String text) => tokens(foldText(text)).toSet();

  /// [page] with letter-spaced runs joined ("D A R I" -> "DARI").
  static OcrPage _joinSpaced(OcrPage page) => OcrPage([
    for (final l in page.lines) l.withText(joinSpacedLetters(l.text)),
  ]);
}
