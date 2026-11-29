# ADR-0003: Project memory layout and AI agent team

- Status: Accepted · 2026-11-29

## Decision
- `AGENTS.md` is the entry point (cross-tool de-facto standard). It is a short map, not a dump.
  `CLAUDE.md` contains only `@AGENTS.md` so Claude Code loads the same file.
- Topic docs in `docs/` with a single owner each; decisions in `docs/adr/` (one file per decision,
  never rewritten — superseded by a new ADR).
- Agents defined in `.claude/agents/<name>.md`; each has a memory log in `docs/agents/<name>.md`.
- Team: Arturo (Architect), Sergio (Developer), Dario (Designer), Tommaso (Tester),
  Rita (Reviewer), Carlo (Chronicler). Italian names, initial matches the role.
- Sergio starts on Sonnet; escalates to Opus after two quality rejections by Rita in a milestone.

## Consequences
Every agent reads `AGENTS.md` + its memory before working and appends learnings afterwards.
Carlo prunes memory files so they stay short.
