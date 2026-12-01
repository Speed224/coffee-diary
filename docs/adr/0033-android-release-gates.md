# ADR-0033: Android release gates in CI — permission allowlist, no INTERNET, size budget, 16 KB alignment

- Status: Accepted · 2026-11-30 (to be implemented in M11). §1 `INTERNET` rule amended by ADR-0037 (gate 1b)

## Context
Three golden rules are only visible in the built APK: offline (rule 1: ML Kit merges `INTERNET`, removed in
M7 with `tools:node="remove"`), lightweight (rule 3: ML Kit alone adds 13 MB to the arm64 APK, ADR-0023),
and — since 2025-11 for Play — native libraries must work with 16 KB memory pages (Android 15+). A library
bump can silently break any of them; reviewers cannot see it in a diff.

## Decision
One script, `tool/release/check_android.sh <apk>...` (reads `pubspec.yaml` itself; bash + Android build-tools that are
already on GitHub's Ubuntu runner: `aapt2`, `zipalign`, `apksigner`; `readelf` from binutils), run by
`android-build.yml` on every build it makes (PRs touching Android, `main`, tags). It fails when:
1. **Permissions:** `aapt2 dump permissions` lists `android.permission.INTERNET` (hard rule, no allowlist
   entry can permit it) or any permission not in `tool/release/android_permissions.txt` (one per line, each
   with a `#` reason). Initial list: `POST_NOTIFICATIONS` (M5 reminders), `ACCESS_NETWORK_STATE` (merged by
   ML Kit's datatransport; without `INTERNET` nothing can be sent; removing it would make Android 14+
   JobScheduler throw when the library schedules its job), `<applicationId>.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`
   (androidx.core). Anything else found on the first build is reviewed by Arturo before it is listed.
   *2026-11-30 note (M7 review, coordinator decision):* `ACCESS_NETWORK_STATE` comes with datatransport's
   `JobInfoSchedulerService` and `AlarmManagerSchedulerBroadcastReceiver`, which also stay in the release
   manifest (removing them risks crashes inside ML Kit). Its allowlist reason must say so: "ML Kit
   datatransport scheduler; inert — no `INTERNET`, nothing can upload (ADR-0023 note)". The gate checks
   permissions, not components; the no-`INTERNET` rule is what keeps this inert.
2. **Size:** an APK is larger than its line in `tool/release/size_budget.txt` (`<abi> <max bytes>  # reason`).
   Budgets start at the `1.0.0-rc.1` size rounded up to the next MiB + 2 MiB. Raising a budget is a reviewed
   change with the measured cause in the PR (rule 3).
3. **16 KB pages:** `zipalign -c -P 16 4` fails, or a `.so` of a 64-bit ABI has a `LOAD` segment aligned
   below `0x4000` (`readelf -lW`).
4. **Version:** `aapt2 dump badging` shows a `versionCode` different from the pubspec build number or a
   `versionName` different from the pubspec version name, on any APK.
5. **Signature (signed builds only):** `apksigner verify --print-certs` SHA-256 differs from
   `ANDROID_CERT_SHA256`.
The script also prints a size table (bytes per APK and per top-level entry kind) into the job summary.
`shellcheck` runs on `tool/release/*.sh` in the same job.

## Consequences
- PRs that touch Android pay a ~6–8 min build; Dart-only PRs do not (path filter), and `main` always runs.
- A new permission, a size regression or a non-16 KB library is a red build, not a store rejection.
- AAB download size (bundletool) is not gated: the split APK is the stricter proxy; the Play Console shows the
  real download size once Play is used.
