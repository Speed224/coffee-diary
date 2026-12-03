# ADR-0048: Method icons — a larger library or one emoji

- Status: Accepted · 2026-12-03 (R11, no schema change).
- Amends ADR-0011 (`brew_methods.icon` held only a `MethodIcon` name). Builds on ADR-0010/0020 (export, import)
  and ADR-0043 (methods are a synced dataset).
- Owner request (R11, confirmed): "In new methods, let me choose a custom icon": both a larger icon library and
  emoji.

## Context
`MethodIcon` had 8 values picked from icon-only chips in the method form. Eight icons cannot tell a user's
Kalita from their V60, and the owner wants emoji too. The icon is cosmetic (ADR-0011): it must never break a
read, an import or a sync.

## Options
- **A. New column `emoji`** next to `icon`. A schema bump, an export step and a sync schema bump for a cosmetic
  value; two columns that can disagree. Rejected.
- **B. One text column, two forms (chosen).** `icon` holds a library name (`pourOver`) or `emoji:<one emoji>`.
  Old apps read an emoji value as an unknown name and show the cup, which ADR-0011 already allows.
- **C. Any text as an icon** (a letter, a word). Not an icon; reads badly at 24 dp. Rejected.
- Emoji picker package: a dependency for something the system keyboard already does. Rejected.

## Decision
1. **Storage:** `brew_methods.icon` stays TEXT, no migration. Values: a `MethodIcon` name, or `emoji:` followed
   by exactly one emoji. Anything else (a newer app's name, a malformed emoji) is **kept** and shown as the cup.
2. **One validation, shared** (`methodEmoji` in `core/equipment/method_icon.dart`): the trimmed text is one
   grapheme cluster (`characters`, shipped with the Flutter SDK), at most 16 UTF-16 code units, and holds an
   emoji mark: an `Extended_Pictographic` code point, a regional indicator (flags) or the keycap mark. So ZWJ
   sequences (👩‍🍳), flags (🇮🇹), skin tones (👍🏽) and keycaps (1️⃣) pass; two emoji, letters, digits and
   punctuation do not. Used by the form (inline "Use a single emoji"), by `MethodIconValue.parse` (display) and
   by `normalizeMethodIcon`, the `icon` column normalizer that import and sync both run (`normalizeRow`): a
   valid emoji value is canonicalized (`emoji: ☕ ` → `emoji:☕`), everything else passes unchanged.
3. **Sync:** the methods record check now only requires a non-empty text `icon` (it used to reject unknown
   names); same rule as import. The record format and the "edited" check are unchanged.
4. **Library as data:** `enum MethodIcon` carries its glyph (`MethodIcon.glyph`); the names live in the
   `methodIconName` ARB select. 30 icons, all Material icons in the SDK; the first 8 names and glyphs are the
   old ones. New names are appended, never renamed.
5. **Type:** `sealed class MethodIconValue` with `enum MethodIcon` and `MethodEmoji` as its two forms;
   `.stored` is the column text. `MethodDraft.icon` and `BrewMethod.methodIcon` are `MethodIconValue`.
6. **One display widget:** `MethodIconView(value, size:, color:)` draws an `Icon` or the emoji as text in the
   same square box, centred, never tinted (no text scaling: the box sets the size). Every method icon goes
   through it: methods list, method pickers, the diary rows, stats "brew time" card, share card. Generic kit
   widgets take a leading **widget** for this (`EntityRow.leading`, `showChoiceSheet(leadingOf:)`,
   `PickerField.prefix`), not `IconData`.
7. **Form:** an "Icon" picker field (current icon + its name, or "Emoji") opens a safe sheet: a grid of the
   library (tooltips with the names; a tap picks and closes, no OK) and, at the bottom in the thumb zone, an
   "Emoji" field typed or pasted with the system keyboard. A valid emoji applies live; the sheet closes on
   dismiss or Done; an invalid text shows the inline error and changes nothing. Built-in methods can change
   their icon too (they already could, ADR-0011).

## Consequences
- No schema, export-format or sync-format change; older apps show the cup for new icons and emoji.
- Editing a method whose stored icon is unknown to this app (a newer app's name) and saving writes the shown
  icon (the cup) unless the user picks another one. Accepted: cosmetic, and only on an explicit save.
- How an emoji looks depends on the device's emoji font; the share card shows it as the device draws it.
