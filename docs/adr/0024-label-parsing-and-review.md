# ADR-0024: Reading a bag label — catalog-driven matching as data, then a review step

- Status: Accepted · 2026-11-30 (to be implemented in M7)
- Builds on ADR-0008 (one catalog, built-in keys, ICU labels per kind) and ADR-0023 (OCR lines).

## Context
OCR gives unstructured lines ("ETHIOPIA GUJI", "Process: Natural", "Note: cioccolato fondente, ciliegia",
"Roasted in Italy", "250 g"). The coffee form needs: roaster, name, origin, process, roast level,
varieties, flavor notes, region, farm. Labels mix languages (EN, IT, ES, PT, FR, DE), all-caps
typography, line breaks and OCR errors. Everything must stay offline and light; the owner accepted that
the user corrects the result.

## Options
- **A. Regex per field** ("Origin: (.*)") only. Misses labels without "key: value" lines (most fronts),
  needs a regex set per language, and cannot map "Etiopia"/"Äthiopien" to `origin:ET`.
- **B. An on-device language model / classifier.** Tens to hundreds of MB, training data we do not have,
  opaque errors. Rejected by rule 3.
- **C. A cloud API.** Breaks rule 1. Rejected.
- **D. Catalog-driven matching + field keywords + a few layout heuristics, all as data, then a review.
  (chosen)**

## Decision
1. **Lexicon from the catalog** (no second list of values): every catalog item, built-in and custom, is
   matched by its labels in **every shipped locale** (EN, IT via `lookupAppLocalizations`), its custom
   label, and optional extra **aliases** per built-in key (`label_aliases.dart`: ES/PT/FR/DE names, common
   variants such as "Geisha", "SL-28", "Heirloom", "fully washed"). A new built-in or a new app language
   improves reading with no parser change. The user's existing roaster names are a lexicon too.
2. **Field keywords as data** (`label_keywords.dart`: "Origin/Origine/Origen/Herkunft…", "Process/
   Lavorazione/Proceso…", "Notes/Note/Sentori/Notas…") give context to a line and to the line under a
   heading; unknown values on such a line become "new value" suggestions. Boilerplate words ("single
   origin", "whole bean", "250 g") and negative phrases ("roasted in", "made in") are data too.
3. **Matching** on folded text (lowercase, diacritics removed), token windows compared without spaces
   ("SL 28" = "sl28"), exact or bounded edit distance (1 edit from 6 letters, 2 from 11), longest match
   wins. **Scores** (0–1) combine exactness, context, ambiguity across kinds and OCR confidence; constants
   live in one place and are pinned by tests.
4. **Text fields** (roaster, name) use layout: the largest lines of the front photo, adjacent lines of the
   same size joined, known roasters, roaster keywords and web domains.
5. **Review, never auto-save:** suggestions are shown as chips per field in form order; confident ones
   (≥ 0.6, field still empty, no close rival for single-valued fields) are preselected; selected chips are
   written into the form (single = replace, multiple = add); the user still saves the form.
6. Pure Dart, deterministic, run in `Isolate.run`; tested with OCR fixtures in several languages.

## Consequences
- Accuracy depends on the alias/keyword data more than on code; improving it is a data change with a
  fixture test. Real bags from the owner's device test become fixtures.
- No values are invented: anything not in the catalog appears only as an explicit "new value" chip.
- Non-Latin labels and handwritten text are out of scope (OCR engine limit, ADR-0023).
