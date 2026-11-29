# ADR-0005: Share card is an original design

- Status: Accepted · 2026-11-29

## Context
The owner likes the card of [ridemountainpig/coffee-diary](https://github.com/ridemountainpig/coffee-diary)
(single portrait card: cup icon, title, date, bean type, origin, flavor, note).
On 2026-11-29 that repository has **no license file**: default copyright applies, so its code,
layout, icons and fonts cannot be reused without the author's permission. Its icons appear to come
from SVG Repo (per-icon licenses) and it embeds the Kodchasan font.

## Decision
Implement our own card from scratch in Flutter (`RepaintBoundary` → PNG → system share sheet).
Only the general idea "a shareable summary card of a coffee" is taken; no code, SVG, icon,
font or exact layout is copied. Icons come from Material Symbols (Apache 2.0) or are drawn by us.

## Consequences
If we later want a closer look-alike, ask the author for a license grant first.
