# ADR-0052: Generated coffee label image and a persisted label colour (schema v18)

- Status: Accepted · 2026-12-04 (to be implemented in R15, schema **v18**)
- Builds on ADR-0022 (coffee photo), ADR-0030 (generated images), ADR-0031 (brand painter), ADR-0010/0020
  (export/import), ADR-0048 (cosmetic values stored as text with a fallback).

## Context
Owner, R15: a coffee without a photo shows a generated "label" image built from its data, everywhere a photo would
appear (detail, Stock thumbnail, share card band, import preview); drawn on the fly, never stored. Addition: the user
picks the label's background colour ("un minimo di personalizzazione ad occhio"), later, in the coffee form with the
other data, never as a step of the import; the colour travels in the import link when the sender chose one.

## Options — the image
- **Stored generated PNG**: a file per coffee to create, invalidate on every edit, export and clean up. Rejected.
- **One widget drawn on demand (chosen)**: `CoffeeLabelArt` in the kit, layout by available size (compact initials,
  band, full label); used through a `fallback` slot on the existing `PhotoField`/`PhotoThumb`, so no screen gets a
  second "picture" widget. A missing or unreadable photo file also falls back to it.

## Options — the colour
- **Not persisted, derived only** (hash of name + roaster): no schema change, but the owner wants a choice.
- **Free colour (RGB)**: needs a colour picker and cannot guarantee readable text. Rejected.
- **A fixed palette of 8 Carta swatches, each with its own ink, plus "Automatic" (chosen).** Contrast ink vs
  background ≥ 4.5 : 1 for every swatch (tested); hex values only in `theme.dart`. Automatic = FNV-1a of the folded
  name + roaster modulo 8: stable across devices and on the web page.
- **Storage:** `coffees.labelColor` TEXT nullable, the swatch **name** (null = Automatic). Plain text with a fallback
  like method icons (ADR-0048): an unknown name (newer palette) is kept and drawn as Automatic, so new swatches need
  no schema bump. Rejected: an INTEGER index (unreadable in exports, order-dependent).
- **In the link:** a one-letter stable code per swatch (`LabelColor.code`), only when chosen (owner); the recipient
  stores it, else gets Automatic.

## Decision
1. Schema **v18**: `coffees.labelColor` (nullable text); migration `addColumn`; `exportSteps[17]` identity; fixture
   `v17.json`; import check: null or 1–32 characters; CSV unchanged. Golden rule 4 holds in the same change.
2. `LabelColor` enum (`paper, latte, ochre, sage, sky, terracotta, forest, espresso`, codes `p l o s k t f e`) and
   `defaultLabelColor` / `effectiveLabelColor` in `core/stock/label_color.dart` (pure Dart); swatches in `theme.dart`.
3. The label keeps its colours in light and dark app themes (it stands for a physical label, like a photo).
4. The picker is a `PickerField` + `showChoiceSheet` row in the coffee form only.
5. Coffees are not synced (ADR-0043), so no baseline or sync-target change.

## Consequences
- One nullable column; the generated image costs nothing to store or export.
- Every list with coffees now always shows a leading thumbnail (photo or label); the Stock card layout gains a
  56 dp leading square for coffees without a photo.
- The web page repeats the palette and the FNV-1a default (shared test vectors keep them equal).
- A name longer than the link's cap changes the recipient's Automatic colour (the hash input differs); a chosen
  colour always travels.
