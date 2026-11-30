# ADR-0018: Own minimal ZIP reader/writer and CSV encoder on `dart:io`

- Status: Accepted · 2026-11-30 (to be implemented in M6)
- Replaces the *planned* `archive` entry in ARCHITECTURE (never added). CSV was already "own encoder".
- Same trade-off as ADR-0014 and ADR-0017 (own small code over a dependency).

## Context
F6 / N1: the backup is a ZIP with `data.json` and (from M7) `photos/`. Export must stream (photos can add
hundreds of MB), import must read our own files safely (no path traversal, no zip bombs) and refuse
damaged ones. CSV is a flat brews file for spreadsheets. Golden rule 3 asks for few, small dependencies;
the app ships on Android and iOS only, where `dart:io` is available.

## Options for the ZIP container
- **A. `archive` 4.x** (pure Dart, maintained, MIT).
  - Pro: every codec, streaming `InputFileStream`/`OutputFileStream`, years of use.
  - Con: pulls `posix` (FFI to libc) and `ffi`; ten releases in three months (4.1 → 4.7); many codecs
    we never use (tar, bzip2, xz). Its own size limits and path checks are not ours to tune.
- **B. Our own `ZipWriter`/`ZipReader` over `dart:io` (chosen).**
  - `ZLibEncoder(raw: true)` / `ZLibDecoder(raw: true)` already give DEFLATE in the SDK; we add CRC-32
    (table-based, ~20 lines), local headers, the central directory and the end record (~250 lines).
  - Scope on purpose: methods 0 (stored) and 8 (deflate), UTF-8 names (flag bit 11), no ZIP64
    (≤ 65 535 entries, every size < 4 GiB), no encryption, no multi-disk. Anything else → "unreadable".
  - Reading uses the central directory (so data descriptors written by other tools work), checks CRC-32
    and declared sizes, and enforces our limits while inflating (stops at the limit, not after).
  - Pro: no dependency; streaming from/to `RandomAccessFile` by design; limits and name rules are ours.
  - Con: a binary format we own. Mitigated by tests: round trip, a fixture made by the `zip` CLI, and
    `unzip -t` on our output when the tool exists (CI ubuntu has it).

## Options for CSV
- `csv` package: small, but one more dependency for ~40 lines of RFC 4180. **Own encoder (chosen)**, as
  ARCHITECTURE already said.

## Decision
- `lib/core/export/zip.dart`: `ZipWriter` (add file entry from a path or bytes, stored or deflated, then
  `close`) and `ZipReader` (open a path, list entries, read an entry to bytes with a byte limit, copy an
  entry to a file with a byte limit). Entry names are data, never paths: callers match them against a
  whitelist (`data.json`, `photos/<name>` with a strict pattern).
- `lib/core/export/csv.dart`: `encodeCsvRow` — RFC 4180 (comma, `"` quoting, doubled quotes, CRLF), UTF-8
  with BOM, locale-independent numbers via one `csvNumber`, and formula-safe text cells (a cell starting
  with `=`, `+`, `-`, `@`, tab or CR gets a leading `'`).

## Consequences
- No new Dart dependency for M6's file formats. A ZIP64 or encrypted backup is refused with a clear message.
- M7 photos are added as stored (already-compressed JPEG) entries, streamed from disk.
- Revisit (new ADR) if we need to read archives made by other apps, ZIP64, or more codecs.
