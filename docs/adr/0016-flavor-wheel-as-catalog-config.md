# ADR-0016: SCA flavor wheel as built-in catalog data with a parent map in code

- Status: Accepted · 2026-11-30 (to be implemented in M5)
- Refines ADR-0008 ("M5 adds categories as data") without changing its table or ids.

## Context
The owner wants flavor tags "from the SCA flavor wheel" plus custom tags, reusing M2's `flavor` catalog
kind (43 built-in keys, sorted A–Z, our own selection of cupping terms). The wheel is a 3-tier tree
(e.g. Fruity → Berry → Blackberry); tasters are taught to go from the centre outwards as far as they can,
so inner terms ("Fruity", "Berry") are valid tags too. About 110 terms are too many for a flat A–Z list.
The wheel *graphic* is copyrighted by SCA/WCR; plain descriptive words are not.

## Options
- **A. Flat list, more keys, A–Z.** No structure; "Berry" and "Blackberry" are far apart.
- **B. A `parentId` column on `catalog_items`** (self-reference), categories as seeded rows.
  - Pro: users could file custom tags under a category; the tree is exportable.
  - Con: a migration, a self-FK, merge rules for a tree, and a category editor UI — for a rarely needed
    feature.
- **C. Hierarchy as config on `CatalogKind`: `builtInParents` (`Map<String, String>`, child key → parent
  key) for built-ins; custom values have no parent. (chosen)**
  - Pro: no schema change; adding or moving a built-in is a code change (ADR-0008 rules: keys are never
    renamed or removed). Every node is an ordinary catalog item, so every tier is selectable and coffee
    flavor notes get the same structure for free. Generic: any kind could get parents later.
  - Con: custom tags cannot be filed under a category (they form one "Added by you" group). Older apps
    show new keys by their raw key (ADR-0008 fallback).

## Decision
- `CatalogKind` gains `builtInParents` (default `const {}`). For `flavor`: the tree in spec m5 §2.4
  (10 roots, depth ≤ 3; the 43 M2 keys kept and placed under wheel parents; 68 new keys). The wheel's
  laboratory terms (acetic, butyric, isovaleric, citric, malic acid, sour aromatics) are left out; users
  can add them as custom values. Wording is ours; no wheel graphic or lexicon text is copied.
- `flavor.sortByLabel` becomes `false` and `builtInKeys` are listed in wheel order (depth-first), so
  every flavor list (pickers, coffee and brew chips) follows the wheel; customs come last, A–Z
  (`sortCatalog` unchanged).
- Pickers group items under the label of their root key when the kind has parents; custom items go under
  `catalogCustomGroup`. The grouping is a generic `groupOf` on the shared choice sheets, not a flavor
  screen.
- Built-in labels stay in the single `catalogFlavor` ICU `select` (EN + IT). A test checks that every
  key and every parent exists, there are no cycles, and depth ≤ 3.
- Custom values that now duplicate a new built-in label are not merged automatically (the app is not
  released yet); Settings › Coffee lists › Flavor notes › Delete → replace with the built-in does it.

## Consequences
- No migration for the wheel itself (seeded on open). The M5 schema bump comes from ADR-0015's tables.
- A later "custom tag under a category" feature would be a new ADR with option B.
