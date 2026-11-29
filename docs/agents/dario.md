# Dario — Designer memory

Agent definition: [.claude/agents/dario.md](../../.claude/agents/dario.md).
Append dated bullets. Keep it under ~60 lines; Carlo prunes it.

## Current notes
- 2026-11-29: Project bootstrapped. Read AGENTS.md and the docs you own before each task.

## Learnings
- 2026-11-29 (D1): Built tokens, Carta theme, handed kit, SettingTile/choice sheet, ARB EN+IT.
- `ColorScheme.fromSeed(...).copyWith(...)` per scheme as module-level finals keeps light/dark on one `_build`.
- `SettingTile<T>` dispatches on `value is bool`; the assert allows missing `options` only for bool.
- `showChoiceSheet` inserts an off-preset `selected` and sorts only if it is `Comparable`.
- ARB plural for "Off": ICU `=0{...}` works in both languages; Italian says "Disattivato".
