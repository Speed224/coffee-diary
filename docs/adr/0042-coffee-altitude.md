# ADR-0042: Coffee altitude as a metre range

- Status: Accepted · 2026-12-02 (schema **v12**). Number chosen after 0041 (taken by a parallel change); it may
  need renumbering at merge.
- Builds on ADR-0010/0020 (export, import), ADR-0024 (label words as data), ADR-0030 (share card).

## Context
Owner request: "Many roasters print the coffee's altitude. Add this field too." Labels print it as one value
("1900 m") or as a range ("1800–2100 m s.l.m.", "1.800 - 2.100 masl", "5,900 ft"). Rules that apply: metric
only (7), everything exported (4), behaviour as data (2), no dependency (3).

## Decision
1. **Where it lives.** On the coffee (the product), not on the bag: two bags of one coffee grew at the same
   altitude. Two nullable `INTEGER` columns `coffees.altitudeMinM` and `altitudeMaxM`, metres above sea level.
   - A single value stores `min = max`; a range stores both. Both or none.
   - One rule, `checkAltitude` (`core/stock/altitude.dart`, pure Dart), used by the repository, the import
     check and the label reader: whole metres, 0–6000, min ≤ max.
   - Rejected: one text column ("1800–2100 masl"). It cannot be validated, compared or exported as numbers.
   - Rejected: a single midpoint. It drops what the label says.
2. **Metric only.** Feet on a label are converted when the label is read (× 0.3048, rounded to 10 m). Nothing
   stores or shows feet.
3. **Form.** One "Altitude" row: two whole-number `NumberField`s in a `FieldPair` ("Altitude" | "Up to"),
   suffix "m", placed after region. An empty "Up to" means a single value. A min above the max is an inline
   error. Rejected: one text field accepting "1800-2100", because it needs a second parser and a text
   keyboard, and the number keyboard has no dash on iOS.
4. **Display.** Coffee detail row "Altitude: 1800–2100 m" or "1900 m" (`altitudeLabel`). On the share
   card it is appended to the varieties line ("Gesha · 1800–2100 m"). There is no switch for it: like region
   and farm, it shows when present. The brew detail shows only the coffee's name, so nothing changes there.
5. **Label reading.** The existing bag-fact reader (`label_bag_facts.dart`) gains `readAltitude`. Headings,
   units (metres, "m s.l.m.", "msnm", "masl", feet), range words and the feet factor are data in
   `label_bag_words.dart`. A value counts with an altitude unit, or after an altitude heading on the same line
   (then in metres). Thousands separators "1.800" and "1,800" both mean 1800. The review shows it as an
   "Altitude" chip, preselected unless the form already has an altitude, for a new coffee and when editing.
6. **Export.** `coffees` rows carry both columns (numbers or null). `exportSteps[11]` is the identity: v11
   rows have none. Import runs `checkAltitude` (`invalidData`). The brews CSV adds `altitudeMin` and
   `altitudeMax` (numeric, metres) after `variety`.

## Later (not now)
Stats by altitude band and an altitude filter in Stock can read the two columns. No schema change is needed.

## Consequences
- Schema v12 and a fixture `v11.json`. A coffee row without altitude stays as it was.
- The scan review carries a coffee-level fact next to the bag facts (`LabelScan.altitude`,
  `CoffeePrefill.altitude`). `BagFacts` stays about the bag.
