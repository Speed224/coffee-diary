# ADR-0056: Voice coach through an own `coffee_diary/speech` channel, offline voices only

- Status: Accepted · 2026-12-05 (to be implemented in R19; spec `docs/specs/r19-brew-tools.md` §3.4, BT14–BT19). Decision 5 (when it speaks) superseded by ADR-0062 (2026-12-20).
- Same trade-off as ADR-0014, ADR-0017 and ADR-0034 (own platform channel over a plugin). Builds on ADR-0049
  (guided plan, `stepLead`) and ADR-0034 (timer cues stay as they are).

## Context
Owner, 2026-12-05 (R19, mockup approved): a voice coach reads the steps of a guided recipe aloud, 3 s before each
step starts, with the phone's own text-to-speech, **offline**. A speaker toggle sits in the guided screen's top bar.
Golden rules 1 and 3: it must work in airplane mode and add as little as possible.

Facts that shape the choice:
- Android `TextToSpeech` binds to an engine (Google, Samsung, …). Apps targeting API 30+ only see the engine when
  the manifest declares `<queries><intent><action android:name="android.intent.action.TTS_SERVICE"/></intent>
  </queries>` (Android 11 behaviour changes, package visibility).
- Android engines may offer **network voices**: `Voice.isNetworkConnectionRequired()` is true, and a voice whose
  data is not downloaded carries `TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED`. `setLanguage` returns
  `LANG_MISSING_DATA` when the data is missing.
- iOS `AVSpeechSynthesizer` voices are on the device; `AVSpeechSynthesisVoice.speechVoices()` lists them; a missing
  language simply has none. Speech plays through the app's `AVAudioSession`.
- The app language can differ from the system language (Settings › Language); the coach must speak the app's.

## Options
- **A. `flutter_tts` 4.2.x** (maintained, Android/iOS/macOS/web/Windows).
  - Pro: ready API (voices with `network_required` on Android, `isLanguageInstalled`, completion callbacks).
  - Con: a dependency plus its web/Windows/macOS implementations in the lockfile; Kotlin plugin version pinning in
    its README; we would still write the offline-voice choice and the audio-session rules ourselves; per-voice
    "not installed" is not exposed; one more package to track through Flutter upgrades.
- **B. Own `MethodChannel('coffee_diary/speech')` (chosen).**
  - Android ~150 lines Kotlin on platform APIs (`TextToSpeech`, `Voice`, `AudioFocusRequest`), iOS ~90 lines Swift
    (`AVSpeechSynthesizer`, `AVAudioSession`), ~60 lines Dart.
  - Pro: no dependency; exactly the offline rule we need; same shape and test seam as `TimerCues`.
  - Con: native code we own and test by hand on devices (iOS unverified until there is an iPhone).
- **C. Pre-recorded audio clips.** Rejected: notes are free text; clips per language and per gram value do not
  scale and add MBs.

## Decision
1. **Channel** `coffee_diary/speech`, methods:
   - `prepare {language}` → `'ready' | 'noVoice' | 'unavailable'`. Creates the engine once, (re)selects a voice
     for the language. Idempotent.
   - `speak {text}` → speaks now, flushing anything queued (Android `QUEUE_FLUSH`; iOS `stopSpeaking(at:
     .immediate)` first).
   - `stop`, `release` (free the engine; `speak` after `release` needs a new `prepare`).
   - `openSettings` → Android opens the system text-to-speech settings (`com.android.settings.TTS_SETTINGS`,
     fallback `ACTION_INSTALL_TTS_DATA`) and returns true; iOS returns false (no public deep link).
2. **Offline voices only.**
   - Android: a voice qualifies when its locale's language matches, `!isNetworkConnectionRequired`, and its
     features do not contain `KEY_FEATURE_NOT_INSTALLED`. Prefer the engine's default voice when it qualifies,
     else the highest `quality`, then the lowest `latency`. None → `noVoice`. Engine init failure or no engine →
     `unavailable`. The app never requests a network voice, so airplane mode changes nothing.
   - iOS: the voices of that language from `speechVoices()`, enhanced quality first. None → `noVoice`.
3. **Audio.** Android: `AudioAttributes(USAGE_ASSISTANCE_NAVIGATION_GUIDANCE, CONTENT_TYPE_SPEECH)`, transient
   audio focus with ducking (`AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK`) per utterance, abandoned on done/error/stop.
   iOS: category `.playback`, mode `.voicePrompt`, options `[.duckOthers, .interruptSpokenAudioAndMixWithOthers]`,
   active while speaking, deactivated with `.notifyOthersOnDeactivation`. The voice follows the media volume and
   speaks in silent mode (the user turned it on). Timer cues (ADR-0034) are unchanged.
4. **Dart.** `lib/core/platform/speech.dart`: `Speech` interface, `ChannelSpeech` (swallows
   `PlatformException`/`MissingPluginException`, like `TimerCues`), `speechProvider` (overridden by a fake in
   tests). The language is the app's `Localizations.localeOf(context).languageCode`.
5. **When it speaks** is pure Dart (`guideAnnouncements`, `core/brew/guide_speech.dart`) driven by the existing
   timer events; **what** it says comes from the same instruction function as the now card
   (`core/brew/guide_text.dart`), with grams in words.
6. **Manifest:** the `<queries>` entry above. No permission; the release permission allowlist (ADR-0033) is
   unchanged.

## Consequences
- No new dependency. One manifest element. The arm64 release APK delta is measured in S10 and recorded below.
- A phone with only network voices for the app language gets the "no offline voice" message: that is intended
  (offline first). The message offers the Android settings to download one.
- Background: the guided screen keeps the screen awake; if the app goes to the background speech stops with the
  activity (no `UIBackgroundModes audio`, no foreground service). Accepted.
- Owner device checks: Italian offline voice on the owner's Android phone, missing-voice path, ducking music.
  iOS: compile check, unverified on a real iPhone.

## Notes
- Measured in S10 (2026-12-05), unsigned `flutter build apk --release --target-platform android-arm64`, same tree
  with and without the change: APK 56,820,044 → 56,820,336 bytes (**+292 B**, the zip keeps entries aligned);
  `classes.dex` +3,948 B uncompressed, `AndroidManifest.xml` +212 B, `libapp.so` unchanged in size (page padding).
- iOS: `SpeechChannel.swift` compiles in the simulator build; behaviour unverified on a real iPhone.
- Timing limit: the coach runs on timer events, not its own ticker. A step 3-4 s after the previous one has no lead
  cue (`stepLeadMinGap`), so it is read at the previous event or at its own step event, possibly less than 3 s ahead.
