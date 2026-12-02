# AGENTS.md — Coffee Diary

Entry point for every AI agent (and human) working on this repository.
Keep this file short: it is a map. Details live in `docs/`.

## What we are building

**Coffee Diary** is an offline-first Flutter app (Android + iOS) to log, rate and
track coffees, bags in stock and brews made with different methods.
Full product spec: [docs/PRODUCT.md](docs/PRODUCT.md).

## Golden rules (non-negotiable)

1. **Offline first.** No feature may *require* internet. Online features are optional add-ons.
2. **Reuse over parameter-copies.** Never write a second widget/function/class that differs
   from an existing one by a parameter. Extend or parametrize the existing one.
   Behaviour that varies per brew method is **data/config**, not code branches.
3. **Lightweight.** Every new dependency needs a reason in an ADR or in the PR description.
   Prefer the Flutter SDK and small, maintained packages.
4. **Everything is exportable.** Any new persisted field must appear in the export format
   (and import) in the same change. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md#export-format).
   (Device-local state such as the backup location is the only exception, ADR-0021.)
5. **All user-facing text is localized** (English default, Italian). No hard-coded strings in widgets.
6. **One-hand UX.** Primary actions respect the user's handedness setting (left / center / right).
7. **Metric units only.** Grams, millilitres, °C.
8. **English** for code, comments, docs, commits. App UI language is handled by l10n.
9. **No secrets in git.** Store secrets in 1Password; reference them via environment variables or an
   untracked `.env` file.

## Where things are

| File | Content | Owner |
|---|---|---|
| [docs/OWNER_DECISIONS.md](docs/OWNER_DECISIONS.md) | **Owner's binding UI/UX choices — read before every UI task** | Coordinator |
| [docs/PRODUCT.md](docs/PRODUCT.md) | Requirements and feature decisions | Coordinator |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Stack, layers, data model, export format | Arturo |
| [docs/CONVENTIONS.md](docs/CONVENTIONS.md) | Code style, reuse rules, git workflow | Rita |
| [docs/DESIGN.md](docs/DESIGN.md) | Visual style, theming, one-hand layout, l10n | Dario |
| [docs/TESTING.md](docs/TESTING.md) | Test strategy | Tommaso |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Milestones and status | Carlo |
| [docs/adr/](docs/adr/) | Architecture Decision Records | Arturo |
| [docs/specs/](docs/specs/) | Milestone specs | Arturo |
| [docs/agents/](docs/agents/) | Per-agent memory | each agent |
| [CHANGELOG.md](CHANGELOG.md) | Keep-a-Changelog log | Carlo |

## The team

Definitions in `.claude/agents/`. Each agent reads this file, the docs it owns, and its own
memory file before working, and appends what it learned to its memory file afterwards.

| Agent | Role | Model | Memory |
|---|---|---|---|
| **Arturo** | Architect — design, data model, ADRs | opus | [docs/agents/arturo.md](docs/agents/arturo.md) |
| **Sergio** | Developer (Sviluppatore) — implements features | sonnet → opus on escalation | [docs/agents/sergio.md](docs/agents/sergio.md) |
| **Dario** | Designer — UI components, theming, l10n | sonnet | [docs/agents/dario.md](docs/agents/dario.md) |
| **Tommaso** | Tester — unit, widget, integration tests | sonnet | [docs/agents/tommaso.md](docs/agents/tommaso.md) |
| **Rita** | Reviewer (Revisore) — quality gate | opus, high effort | [docs/agents/rita.md](docs/agents/rita.md) |
| **Carlo** | Chronicler (Cronista) — changelog, roadmap, memory hygiene | haiku | [docs/agents/carlo.md](docs/agents/carlo.md) |

**Model escalation:** Sergio starts on Sonnet. If Rita returns **CHANGES REQUIRED with a
score ≤ 2** twice in the same milestone, the coordinator switches Sergio to Opus and records
it in `docs/agents/sergio.md`.

## Workflow per feature

1. **Arturo** writes/updates the spec section and any ADR.
2. **Dario** provides or extends shared UI components and strings.
3. **Sergio** implements on a branch named as in [docs/CONVENTIONS.md](docs/CONVENTIONS.md#git)
   (`feat/…`, `fix/…`, `chore/…`, …).
4. **Tommaso** adds tests; `flutter analyze` and `flutter test` must pass.
5. **Rita** reviews against [docs/CONVENTIONS.md](docs/CONVENTIONS.md) — **one round per milestone**.
   Blocking only for severe findings (correctness, data loss, crash, security, broken golden rule);
   minor findings are fixed and verified by Tommaso's tests without a second review round.
6. **Carlo** updates CHANGELOG, ROADMAP and memory files.
7. Coordinator opens the PR, merges (squash) into `main`.

**Speed rules (owner decision 2026-11-30):** while working, run only the tests of the area you
touch (`flutter test test/<area>`); the full suite runs once before review and in CI. Build the
native apps (`flutter build apk` / `ios --simulator`) only when Android/iOS code or config changed.
