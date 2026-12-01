# SQLite amalgamation (vendored)

The `sqlite3` package's build hook compiles SQLite from `sqlite3.c` here instead of downloading a
prebuilt library from GitHub releases at build time (`hooks.user_defines.sqlite3` in `pubspec.yaml`).
The download failed often in CI (HTTP 618 `jwt:expired` on the signed release-asset redirect) and needs
network for every fresh `.dart_tool`. With the sources in the repository, `flutter build`, `flutter test`
and `dart run drift_dev` work offline with only the C toolchain they already use (Android NDK, Xcode
clang, the host `cc`/`clang` on Linux).

## Source

- SQLite **3.54.1** (`2026-10-16 14:45:20 555e07ef...`), the same version as the prebuilt binaries of
  `sqlite3` 3.9.2.
- `https://sqlite.org/2026/sqlite-amalgamation-3540100.zip`, 2,990,966 bytes,
  SHA3-256 `92281c86e2957f9b9305890f9ac04204caa7b677cc868dc326d942689df28e30` (as listed on
  <https://sqlite.org/download.html>), SHA-256 `0a9c8e34352dad46006aa82836d5383bff9dc6bc9ce5a60553c05aa30e6ad1f9`.
- Committed files, unmodified from the zip:
  - `sqlite3.c` SHA-256 `0c657666d819f261cc4007526ad57e1669de9949df7a8ea847aa284a2bf0ee52`
  - `sqlite3.h` SHA-256 `d6c84557261893439b341d2e6c35187ae3ea24fbfd843ad94616f72d89242b8c`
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
