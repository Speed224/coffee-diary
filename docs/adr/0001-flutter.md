# ADR-0001: Flutter as the app framework

- Status: Accepted · 2026-11-29

## Context
One codebase for Android and iOS (project rule: reuse, no duplicated code). Requirements:
small install size, light/dark Material theming, heavy custom drawing (timer, share card,
offline map), on-device OCR, offline SQLite.

## Options
- **Flutter** — ~10–17 MB per-ABI APK, Material 3 and theming built in, `CustomPainter` and
  `RepaintBoundary.toImage` for card/map, official `gen-l10n`, mature ML Kit plugin, drift.
- **React Native + Expo** — larger JS/TS talent pool, faster release cadence; typically larger
  binaries, theming/drawing/OCR need more third-party libraries and a custom dev build.
- Native (Kotlin + Swift) — two codebases; rejected by the reuse rule.

## Decision
Flutter, stable channel. Owner confirmed on 2026-11-29.

## Consequences
Dart for all app code. Code is maintained mainly by the agent team; owner reads it occasionally.
