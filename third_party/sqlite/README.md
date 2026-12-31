# SQLite amalgamation (vendored)

The `sqlite3` package's build hook compiles SQLite from `sqlite3.c` here instead of downloading a
prebuilt library from GitHub releases at build time (`hooks.user_defines.sqlite3` in `pubspec.yaml`).
The download failed often in CI (HTTP 618 `jwt:expired` on the signed release-asset redirect) and needs
network for every fresh `.dart_tool`. With the sources in the repository, `flutter build`, `flutter test`
and `dart run drift_dev` work offline with only the C toolchain they already use (Android NDK, Xcode
clang, the host `cc`/`clang` on Linux).

## Source

- SQLite **3.55.0** (`2026-12-07 14:18:39 c63252be...`), the same version as the prebuilt binaries of
  `sqlite3` 3.9.5.
- `https://sqlite.org/2026/sqlite-amalgamation-3550000.zip`, 3,076,745 bytes,
  SHA3-256 `d1ae05ff834bde94ce8d795034d3727ea12fae09711b96703539ba580b824214` (as listed on
  <https://sqlite.org/download.html>), SHA-256 `c3408626159420e3096ff78825648787eb92e3e1250ecbae1ea096cfeb1fd782`.
- Committed files, unmodified from the zip:
  - `sqlite3.c` SHA-256 `d16663a4682aed21b2e595c68d94758b94c1efba655636093cf18f12b4c1df5a`
  - `sqlite3.h` SHA-256 `40f64c4288bb9ec835d5f8926bfcbb610e715af625d4041a4d82beaaa3945ed6`
- Licence: public domain, <https://sqlite.org/copyright.html>.

Compile-time options are the package defaults (the same list as its prebuilt binaries); the hook adds
`-Wl,-z,max-page-size=16384` on Android, so the libraries pass the 16 KB gate.

## Update (when bumping `sqlite3`)

1. Check which SQLite version the new `sqlite3` release ships (its CHANGELOG / GitHub release).
2. Download the matching amalgamation zip outside the repository, check its SHA3-256 against
   sqlite.org (`openssl dgst -sha3-256 <zip>`), and copy `sqlite3.c` and `sqlite3.h` here.
3. Update the version and hashes above (`shasum -a 256 sqlite3.c sqlite3.h`).
4. `rm -rf .dart_tool/hooks_runner`, then `flutter test test/core/db` and a release APK build with
   `tool/release/check_android.sh`.

`test/core/db/sqlite_build_test.dart` checks that the runtime SQLite matches `sqlite3.h` here.
