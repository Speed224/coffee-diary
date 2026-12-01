# Releasing Coffee Diary

Owner guide. Versioning and gates: [ADR-0032](adr/) and [ADR-0033](adr/); the full procedure is
[docs/specs/m11-release.md](specs/m11-release.md) §7 and §9. Release names: `1.0.0-rc.N` for tests,
`1.0.0` for the first final version. Tags are never moved or reused.

## 1. One-time setup: release keystore (O1)

Do this once. Losing the key means installed apps can never be updated in place.

1. Create a strong password in 1Password. On the Mac, in the repo folder:
   ```bash
   keytool -genkeypair -v -storetype PKCS12 -keystore coffee-diary-release.jks \
     -alias coffee-diary -keyalg RSA -keysize 4096 -validity 36500 \
     -dname "CN=Coffee Diary"
   ```
   Do not put a name, city or e-mail in `-dname`: the certificate is public inside every APK.
2. In 1Password create:
   - a Document item **"Coffee Diary — Android keystore"** with the `.jks` file;
   - a Login item **"Coffee Diary — Android release key"** with the password, the alias `coffee-diary`
     and the SHA-1 and SHA-256 fingerprints:
     ```bash
     keytool -list -v -keystore coffee-diary-release.jks | grep -E 'SHA1|SHA256'
     ```
3. Register the SHA-1 in Google Cloud for Google Drive (O2): Clients → Create client → Android, package
   `dev.speed224.coffeediary`. Store the SHA-1 in the "Coffee Diary — Google Cloud" 1Password item.
4. Delete the local `.jks` file. Keep the 1Password copy as the source of truth.

## 2. GitHub secrets and variables

Run from the repo folder, with `op` and `gh` signed in. Never paste secret values into files, commits
or chat. Values come from 1Password through pipes.

```bash
op document get "Coffee Diary — Android keystore" | base64 | gh secret set <KEYSTORE_SECRET_NAME>
op read "op://<vault>/Coffee Diary — Android release key/password" | gh secret set <KEYSTORE_PASSWORD_SECRET_NAME>
op read "op://<vault>/Coffee Diary — Android release key/password" | gh secret set <KEY_PASSWORD_SECRET_NAME>
gh secret set <KEY_ALIAS_SECRET_NAME> --body coffee-diary
gh variable set <CERT_SHA256_VARIABLE_NAME> --body "<SHA-256 fingerprint, colon-separated hex>"
```

Placeholders in angle brackets are the names Sergio-C confirms in `release.yml`; replace them then.
The key password and the store password are the same value (PKCS12 has one password).

For local builds, use an untracked `.env` file (see `.env.example`) or environment variables with the
same meaning. Never commit them.

## 3. Pre-release checklist

1. All milestone PRs are merged into `main` (for `1.0.0-rc.1`: M11 and F2). CI and `android.yml` are green.
2. Release PR `chore(release): <name>`: bump `pubspec.yaml` `version` and `lib/core/export/app_version.dart`;
   move the `[Unreleased]` entries in `CHANGELOG.md` to `## [<name>] - <YYYY-MM-DD>`; add
   `fastlane/metadata/android/{en-US,it-IT}/changelogs/<B>.txt`. Run `tool/release/check_version.sh`.
   Squash-merge after review.
3. Optional dry run: Actions → Release → Run workflow. It builds and signs but publishes nothing.

## 4. Tag and publish

With your OK, from an up-to-date `main`:

```bash
git tag -a v<name> -m "Coffee Diary <name>" <merge-commit>
git push origin v<name>
```

Example: `git tag -a v1.0.0-rc.1 -m "Coffee Diary 1.0.0-rc.1" <merge-commit>`.

`release.yml` then builds the signed APKs (and the iOS build), writes `SHA256SUMS.txt` and creates the
GitHub Release. The release notes contain the CHANGELOG section, the install steps and the demo data
file `coffee-diary-demo.zip`.

If a release fails: fix it in a new PR and tag the next build number. Do not move the old tag.

## 5. Test the release (rc and final)

1. Download the `arm64-v8a` APK from the release page (most phones). Use `armeabi-v7a` only for old 32-bit
   phones and `x86_64` for emulators or Chromebooks.
2. Check it: `sha256sum -c SHA256SUMS.txt`.
3. Install it over the previous build on a test phone (data is kept). Open every tab.
4. Run the checklist in [docs/specs/m11-release.md](specs/m11-release.md) §9.
5. iOS: run the §9 iOS block on the simulator. Real-iPhone-only items go into the release notes as
   "unverified on a real iPhone".
6. Fixes go out as `rc.2`, `rc.3`, and so on. Your OK publishes `1.0.0`.

## 6. Store and privacy page (owner actions, not blocking `rc.1`)

- Choose a public contact address (an alias is suggested) and put it in `docs/store/privacy-policy.html`
  and in the store forms.
- Publish `docs/store/privacy-policy.html` at `https://speed224.dev/coffee-diary/privacy`.
- Play and App Store texts live in `fastlane/metadata/`. Re-check the Data safety and privacy answers in
  [docs/specs/m11-release.md](specs/m11-release.md) §6.3 before each submission.
