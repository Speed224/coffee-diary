# Changelog

All notable changes to this project are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [Unreleased]

### Added
- Project documentation, architecture, conventions and roadmap.
- AI agent team definitions with per-agent memory.
- Flutter 3.50.1 app skeleton: Android minSdk 26, iOS 15, app id `io.github.speed224.coffeediary`, display name "Coffee Diary".
- Strict lint configuration for `flutter analyze`.
- GitHub Actions CI running format, analyze and test checks.
- Placeholder app screen with a smoke test.
- Bottom navigation with Diary, Stock and Settings screens, each with an empty state.
- "New brew" button placed on the left, centre or right according to your handedness.
- Settings screen: theme (light, dark, system), language (system, English, Italian), handedness, low-stock alert, rating reminder, and timer vibration, sound and keep-screen-on.
- Settings are saved on the device and applied immediately.
- "Carta" visual style: cherry-red primary actions, coffee-brown ink, plant-green accents and pill buttons.
- English and Italian translations, including system dialogs.
- Local SQLite database (drift) for offline data storage.
- CI now runs code generation before analyze and test.
