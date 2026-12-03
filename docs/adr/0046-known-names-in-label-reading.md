# ADR-0046: Known names in label reading, tolerant to OCR errors

- Status: Accepted · 2026-12-03 (R9, rc.12). No schema change, no dependency.
- Builds on ADR-0024 (label reading as data: lexicon, parser, review), ADR-0039/0040 (water labels) and the
  "coffee you already have" card (spec m7 §12).
- Owner request (OCR improvement level 1, approved): recognise coffee and water labels better by matching the
  text against names the app already knows, tolerating OCR errors. Logo or image recognition is out of scope.

## Context
The OCR misreads letters ("Lev1ssima", "LEVlSSIMA", "Dar1 Coffee"), drops or adds spaces, and stylized roaster
labels print letter-spaced capitals ("D A R I"). The parser already knew the catalog and the user's roasters
(the lexicon), but its typo rule was plain Levenshtein with no edit below 6 letters, so a 4–5 letter word with
one confusion never matched, and it did not know the user's coffee names or waters. The "already have" card
used an unbounded similarity. Water labels proposed values only, never which water it is.

## Options
1. **A new, separate known-names index next to the lexicon.** A second window matcher over the same lines for
   roasters and names would copy `matchSpans` with another threshold (rule 2). Rejected for the bag.
2. **A package** (fuzzy matching). A dependency for ~60 lines of code. Rejected (rule 3).
3. **One set of matching primitives, used by the lexicon, the coffee card and the water matcher. (chosen)**

## Decision
- **Primitives** (`features/scan/data/known_names.dart`, pure Dart): `ocrFold` folds OCR confusions on folded,
  space-less text (`rn`→m, `vv`→w, `cl`→d, then 0→o, 1/i→l, 5→s, 8→b; both sides of a comparison);
  `nameSimilarity` = 1 when equal (spaces ignored), 0.98 when only confusions differ, else
  `1 − edits/length` with optimal-string-alignment Damerau edits (`boundedDistance(transpositions: true)`) on
  folded text, within `ocrMaxEdits`: names under 4 letters must match exactly, 4–5 letters tolerate
  confusions only, and only when the read token looks misread (a digit or `rn`/`vv`/`cl`): a plain word is
  itself ("Ball" is not "Bali", "Dara" not "Clara"; `confusionAllowed`, Rita rc.12); then 1 edit from 6
  letters and 2 from 11 (the parser's `maxEdits`). `bestWindow` scores a
  name against token windows of 1–4 tokens (or one more than the name); `joinSpacedLetters` joins runs of 3+
  single letters before matching.
- **Bag labels.** The lexicon is the known-names index: catalog values (built-in, synced and custom, every
  language and alias), the roasters on the user's coffees and now the **coffee names** (distinct, archived
  coffees too). It is built when a review opens (as before); nothing is stored. A span that equals a known
  label once confusions are folded (4+ letters) matches as one edit; the fuzzy step compares folded text with
  transpositions. A known roaster or name proposes its stored spelling as a normal chip (`ScanScores.known`),
  so "Dar1 Coffee" proposes "Dari Coffee". A known coffee name that is only part of a longer line ("House
  of coffee") or follows another field's heading ("Region: Cali") scores `ScanScores.knownPart` (0.5):
  offered, never preselected (Rita rc.12). The user still confirms; a filled form field is never preselected.
  A coffee named like a catalog value ("Kenya") is not proposed as the name where that value is read.
  The parser joins letter-spaced runs before reading lines.
- **"Already have" card.** `matchCoffees` scores name and roaster with `bestWindow` (weights and the 0.85
  threshold unchanged; a match inside a longer line still counts ×0.7).
- **Water labels.** `matchWaters` (`water_match.dart`) scores the user's waters (synced and archived too) by
  name, and by name and brand when it has one (the mean, so a "Naturale" of another brand does not match).
  From 0.85 up the review proposes the name and brand chips, and on a new water shows the shared match card:
  "Update this water", a labelled tonal button (the form gives way to that water's edit form, prefilled with
  the chosen values and keeping what was typed in the new form) or "It's a different water" (hides the
  card). The card is one widget for coffees and waters (`ScanMatchCard<T>`).

## Consequences
- More catalog spans match (confusion-only forms of 4–5 letter labels); these score as one edit, below exact.
- A known short name (< 4 letters) is found only when written exactly.
- Matching cost grows with the user's names; a few hundred names over a label's lines stay well under the
  parse time (windows are length-pruned before any edit distance).
- Later (not in scope): logos and images; proposing a water name with no known water.
