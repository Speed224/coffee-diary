# Coffee Diary

An offline-first Flutter app for Android and iOS to log, rate and track your coffees,
your coffee stock and the brews you make with V60, Chemex, espresso and more.

Designed by a human, developed with AI: the code, tests and docs are written by a team of AI agents
(see [AGENTS.md](AGENTS.md)) under the owner's direction.

- Works fully offline. Your data stays on your device; the app collects nothing.
- Export everything (JSON + photos in a ZIP, CSV for spreadsheets) and import it back.
- Optional backup to a folder you pick or to your own Google Drive (Android).
- Light / dark / system theme. English and Italian.
- One-hand friendly: move primary buttons left, center or right.

Privacy policy: https://speed224.dev/coffee-diary/privacy

## Install

Download the latest build from the project's **Releases** page on GitHub.

- Android: pick the APK for your phone. Most phones need `arm64-v8a`; `armeabi-v7a` is for old 32-bit
  phones and `x86_64` for emulators and Chromebooks. Install it and allow installs from this source when
  Android asks.
- Verify the download: `sha256sum -c SHA256SUMS.txt` (the file is on the same Release page).
- Release candidates (`-rc.N`) are for testing; the first final version is `1.0.0`.

## Development

Requirements: Flutter (stable), Xcode (iOS), Android SDK.

```bash
flutter pub get
flutter run
flutter analyze && flutter test
```

Project docs start at [AGENTS.md](AGENTS.md).

## Releasing

The step-by-step owner guide, including the signing keystore and the tag, is in
[docs/RELEASING.md](docs/RELEASING.md).
