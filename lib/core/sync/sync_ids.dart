// Ids, URLs and name keys of online sync (ADR-0043). Pure Dart.

import '../utils/fold.dart';

/// The fixed id of the default source (two phones agree on it).
const String defaultSourceId = 'coffee-diary';

/// The default source's name as seeded (the user may rename it).
const String defaultSourceName = 'Coffee Diary';

/// This repository's `data/` folder (ADR-0043, owner Q2).
const String defaultSourceUrl =
    'https://raw.githubusercontent.com/Speed224/coffee-diary/main/data/';

/// The first schema version with sync sources: a replace import of an older
/// file seeds the default source (ADR-0043).
const int syncSourcesSchemaVersion = 14;

/// A record id in a dataset: lower-case letters, digits and `-`.
final RegExp syncRecordIdPattern = RegExp(r'^[a-z0-9][a-z0-9-]{0,62}$');

/// A `SyncTarget.key`: `waters`, `catalog.variety`, ...
final RegExp syncTargetKeyPattern = RegExp(r'^[a-z][a-zA-Z.]*$');

/// The local id of a synced row and of its `sync_records` row:
/// `<sourceId>:<target>:<recordId>`. The only place the shape lives.
String syncLocalId(String sourceId, String target, String recordId) =>
    '$sourceId:$target:$recordId';

/// Longest source address accepted.
const int maxSourceUrlLength = 2048;

/// [text] as a source address is stored: trimmed, `https` with a host, no
/// user info, query or fragment, the host lower-cased and a trailing `/`.
/// Throws [FormatException] for anything else.
String normalizeSourceUrl(String text) {
  final trimmed = text.trim();
  if (trimmed.length > maxSourceUrlLength) {
    throw const FormatException('address too long');
  }
  final uri = Uri.parse(trimmed);
  if (uri.scheme.toLowerCase() != 'https') {
    throw const FormatException('not https');
  }
  if (uri.host.isEmpty) throw const FormatException('no host');
  if (uri.userInfo.isNotEmpty) throw const FormatException('user info');
  if (uri.hasQuery || uri.hasFragment) {
    throw const FormatException('query or fragment');
  }
  final path = uri.path.endsWith('/') ? uri.path : '${uri.path}/';
  return Uri(
    scheme: 'https',
    host: uri.host.toLowerCase(),
    port: uri.hasPort ? uri.port : null,
    path: path,
  ).toString();
}

/// Whether [text] is a valid source address ([normalizeSourceUrl]).
bool isValidSourceUrl(String text) {
  try {
    normalizeSourceUrl(text);
    return true;
  } on FormatException {
    return false;
  }
}

/// The address of dataset [path] of the source at [base] (normalized), with
/// `?v=<version>` to get past CDN caches. Throws [FormatException] when the
/// path leaves the source's origin or base path.
Uri datasetUri(String base, String path, int version) {
  final root = Uri.parse(base);
  final resolved = root.resolve(path);
  if (resolved.scheme != 'https' ||
      resolved.origin != root.origin ||
      !resolved.path.startsWith(root.path)) {
    throw FormatException('path outside the source', path);
  }
  return resolved.replace(queryParameters: {'v': '$version'});
}

final RegExp _spaces = RegExp(r'\s+');

/// The key that compares names: trimmed, inner spaces collapsed, folded with
/// [foldForSearch] (case, accents, typographic apostrophes).
String syncNameKey(String name) =>
    foldForSearch(name.trim()).replaceAll(_spaces, ' ');

/// What sync knows about one record of a source (persisted: a new value
/// bumps the schema).
enum SyncState {
  /// Sync manages the local row: updates it while it is untouched.
  linked,

  /// Never touched or added again (deleted, edited, or used and changed
  /// upstream). Released records are the dismissed list.
  released,
}
