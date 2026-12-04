# ADR-0051: QR codes with the `qr` package, painted by us with the brand mark; print-ready label PNG

- Status: Accepted · 2026-12-04 (to be implemented in R15)
- Builds on ADR-0030 (generated images = captured widgets), ADR-0031 (one brand painter), ADR-0050 (the link).

## Context
Owner, R15: a QR card to share or print as a label, with the app logo in the centre, Carta light/dark, error
correction high enough for the logo, a square high-resolution image ready to print (e.g. 5 × 5 cm). Offline,
lightweight (rule 3).

## Options — QR encoder
- **Own encoder.** Byte/alphanumeric segments, bit buffer, Reed-Solomon over GF(256) with per-version block tables
  (40 versions × 4 levels), function patterns, alignment table, BCH version/format info, 8 masks with penalty
  scoring: ~800 lines plus tables, where one wrong table entry gives codes that some scanners read and others do not.
  Not trivial; rejected.
- **`qr_flutter`**: a widget over `qr` with its own image embedding; we need our own painter anyway (brand mark,
  pixel snapping, theme roles). A second package for nothing. Rejected.
- **`qr` 4.0.1 (chosen)**: kevmoo.com verified publisher, BSD-3-Clause, pure Dart, ~1,800 lines, one dependency
  (`meta`, already in our lockfile through Flutter), maintained (published Nov 2026), full mask selection by penalty.
  Size probe: +96 KB in a macOS arm64 AOT snapshot; the R15 PR records the arm64 APK delta.
- Barcode **scanning** is not needed: the phone's camera app opens the link (ADR-0050).

## Options — error correction and logo (measured, spec §1.5)
Decoding probe with `zxing2` 0.2.4 on the painted matrix (centre knockout, 4-module quiet zone, 3–12 px per module):
| Link | Level | Version | Knockout side → modules covered | Result |
|---|---|---|---|---|
| realistic, 182 B | Q | 12 | up to 34 % → 12.5 % | decodes |
| realistic, 182 B | H | 14 | up to 34 % → 11.7 % | decodes |
| rich, 278 B | H | 17 | up to 30 % → 10.1 % | decodes at every scale |
A synthetic 'xxxx…' payload at H v17 failed zxing2's finder detection at some scales **with no logo** (repeated bytes
make finder-like runs); it decodes at other scales, so it is a detector heuristic, not an encoder error. Real links
are not repetitive.

## Decision
1. Level **H**; link budget **280 bytes** → QR **version ≤ 17** (85 modules). At 5 cm with the quiet zone that is
   ≥ 0.54 mm per module, comfortable for phone cameras.
2. Logo knockout = centred square of the odd number of modules ≥ 22 % of the side (≈ 5 % of modules, half of what
   was measured to work), filled with paper, with `paintCoffeeMark` at 80 % inside. Margin covers print smudges and
   curved bags.
3. `QrCodeView` (kit) paints one `Path` of dark modules without anti-aliasing, module size floored to whole
   physical pixels at the capture ratio; quiet zone 4 modules.
4. QR card = square widget 360 × 360 captured at 1181 / 360 → **1181 × 1181 PNG**, with a `pHYs` chunk of
   600 dpi (23,622 px/m) inserted by our own 30-line helper (CRC from ADR-0018): printed at native size it is
   **5.0 × 5.0 cm**. Dark variant = dark frame around a light QR tile: inverted codes are not read by every scanner.
5. Share and Save reuse the share card's capture/deliver path (one implementation); Share also carries the link as
   text.
6. Dev dependency **`zxing2` ^0.2.4** (pure Dart; `charcode`, `collection`, `fixnum`, `meta`; not shipped): a test
   decodes our painted QR back to the link, so knockout or snapping changes cannot silently break scanning.

## Consequences
- One runtime package (+~0.1 MB), one dev package; no native code, no permission.
- Visual and scan checks with real cameras and a printed label are device items (owner/coordinator), CI checks the
  decode with zxing2 and the PNG header/size/density.
- A longer link format later needs a new budget decision (larger version) or a format change.
