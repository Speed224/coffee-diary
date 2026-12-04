# ADR-0050: Coffee import links: data in the URL fragment, Android App Links through the launch channel

- Status: Accepted · 2026-12-04 (to be implemented in R15, spec `docs/specs/r15-coffee-qr-import.md`)
- Supersedes ADR-0045 §2–§4 in part: the channel's pending value becomes `{action, link}` and
  `ShortcutTrampolineActivity` is renamed `LaunchTrampolineActivity` (the rest of ADR-0045 stands).
- Builds on ADR-0045 (launch channel, trampoline), ADR-0043 (catalog values from sources, name matching in every
  locale), ADR-0019 (share through `coffee_diary/files`), ADR-0030 (share card).

## Context
Owner, R15: sharing a coffee must let the recipient import it; a QR code must do the same. Owner answers: an https
link on `speed224.dev` carrying the data itself (no server, nothing stored online, data in the fragment); with the
app installed the link opens an Import preview (Android App Links, signing SHA-256 `EF:ED:…:1E:4F`, same key for Play
and GitHub APKs); without it a web page shows the coffee and links to the app; iOS universal links need an Apple
Developer account, so iOS shows the web page for now. Rules: offline (1), reuse (2), lightweight (3), everything
exported (4), localized (5).

## Options — where the data travel
- **Fragment of an https URL (chosen, owner).** Browsers never send the fragment (not in the request line, not in
  `Referer`), so the web server and its logs (Cloudflare Workers observability) see only `/coffee-diary/c/`. Needs no
  backend and no storage; the link works offline once the app is installed.
- Query string or path: reaches the server and its logs. Rejected (owner).
- Short id + server storage: needs a backend, an online step to share, and stores user data. Rejected (rule 1, owner).
- Custom scheme (`coffeediary://`): not clickable in most chat apps, no web fallback, hijackable. Rejected.

## Options — encoding (measured with `qr` 4.0.1, spec §1.5)
- JSON → base64url: 272 bytes for a realistic coffee (QR v17 at level H). Unreadable, +33 %.
- JSON → raw deflate → base64url: 222 bytes (v16); the web page then needs `DecompressionStream`.
- **Positional text, `~`-separated, percent-encoded values, built-ins as keys, customs as `*label` (chosen):** 182
  bytes (v14). Readable in a debugger, decodable in 60 lines of JS with no dependency, URL-safe for every linkifier
  we checked (Android `Patterns.WEB_URL` keeps `~ , * + %`).
- Built-in catalog values travel as **keys** (language-neutral; the recipient sees them in its own language, the web
  page uses a generated EN/IT label file). Indices would be shorter but are not stable (the origin order changed in F1).
- Versioned (`#1~…`): a higher version → "needs a newer app"; extra tail fields are ignored, so optional additions
  can stay in v1.
- Size budget = the QR budget (280 bytes, ADR-0051) with a fixed truncation order; the share text uses the same link.

## Options — opening the link in the app
- **Flutter's built-in deep linking** (`flutter_deeplinking_enabled`, default on): the engine hands the path to
  go_router, which **`go`es** there: the stack is replaced, so an unsaved brew form or a running timer would be lost
  on a warm start, and a cold start has no diary under the preview. go_router has no "push instead" hook for platform
  routes. Rejected; explicitly disabled in the manifest so a stray VIEW intent never reaches it.
- **`app_links` / `uni_links` packages:** a plugin (Android + iOS + desktop code) for one intent filter and one
  callback, and still needs our own push logic. Rejected (rule 3; ADR-0014/0017/0045 precedent).
- **Our launch channel (ADR-0045), chosen.** ADR-0045 foresaw it: "a future deep link adds a `LaunchAction` value and
  one native mapping". The Android intent filter goes on an **exported `activity-alias` of the (renamed)
  `LaunchTrampolineActivity`**: one class, the shortcut entry stays unexported, and the trampoline forwards to
  `MainActivity` with fixed flags (`NEW_TASK | SINGLE_TOP | REORDER_TO_FRONT`, no data URI). Callers' flags (chat
  apps, browsers) therefore never decide whether the running task is cleared. Dart pushes `/coffees/import` (or
  replaces an import already on top), so whatever is open stays underneath.
- The web page's "Open in Coffee Diary" uses an Android `intent:` URL to the same alias with the fragment as the
  extra `coffee_diary.fragment` (an `intent:` URL cannot carry a data fragment). This also covers in-app browsers
  and links Android has not verified.

## Decision
1. Link `https://speed224.dev/coffee-diary/c/#1~name~roaster~origin~region~farm~altitude~process~roast~varieties~flavours~colour`,
   codec in `lib/core/coffee_link/coffee_link.dart` (pure Dart, never throws on decode). Content: the coffee "scheda"
   only, never bags, prices, ratings, brews, notes or the photo.
2. Android: `autoVerify` intent filter for `https://speed224.dev/coffee-diary/c/` on the exported alias;
   `assetlinks.json` on the site; `flutter_deeplinking_enabled = false`. The channel's pending value becomes
   `{action, link}`; iOS keeps returning the plain action name until universal links exist.
3. Import = read-only preview + one `+` tap; catalog values resolve built-in key → built-in, label → built-in in any
   locale → existing custom/synced value → new custom value. One transaction through `CoffeesRepository.create`;
   the result is an ordinary coffee (exported like any other; no provenance column).
4. Web page `/coffee-diary/c/`: static, decodes in the browser, no external request, `noindex`, `no-referrer`.
5. iOS universal links are a later step (AASA + associated-domains entitlement + `scene(_:continue:)`); no Dart change.

## Consequences
- No dependency, no permission. One exported component more (the alias); it accepts only VIEW intents for our path,
  and Dart validates the link anyway (a bad link shows an error, never writes). An exported alias can still receive
  explicit intents from any app, so the intent filter is not a guard: the real guards are the trampoline's exact host
  and path check, the Dart decoder, and the user's tap on Import (nothing is written before it).
- `ShortcutTrampolineActivity` stays as a non-exported alias of the trampoline so "New brew" shortcuts pinned before the
  rename keep working.
- App Links verification needs the site to serve `/.well-known/assetlinks.json` with no redirect; until then (or if
  the device could not verify) links open the web page, whose Open button still reaches the app.
- The web decoder is a second implementation of the codec: parity is enforced by a shared vectors file
  (`test/fixtures/coffee_link/vectors.json`) run by the Dart test and by `node --test` in the site repo.
- Chat apps fetch the page for a preview: the server sees a request for `/coffee-diary/c/` only.
- A decoded list keeps at most 10 values (a longer one is partial): a hostile link cannot flood the catalog.
- A link generated by a newer app with a new format version asks to update; new built-in keys import as customs
  (named from the key).
