import 'dart:io';
import 'dart:typed_data';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/sync/https_fetcher.dart';
import 'package:coffee_diary/core/sync/sync_engine.dart';
import 'package:coffee_diary/core/sync/sync_ids.dart';

/// Serves files from memory by URL (query ignored); no network. A missing
/// URL is a 404, [offline] fails every request.
class FakeHttpsFetcher implements HttpsFetcher {
  /// Creates a fetcher serving [files] (URL without query to bytes).
  FakeHttpsFetcher([Map<String, Uint8List>? files]) : files = files ?? {};

  /// The repository's `data/` folder served at the default source's URL.
  factory FakeHttpsFetcher.dataDir() => FakeHttpsFetcher({
    for (final f in Directory('data').listSync())
      if (f is File && f.path.endsWith('.json'))
        '$defaultSourceUrl${f.uri.pathSegments.last}': f.readAsBytesSync(),
  });

  /// The served files.
  final Map<String, Uint8List> files;

  /// Every request fails with `offline`.
  bool offline = false;

  /// Thrown as is by every request (an error the engine does not expect).
  Object? error;

  /// The URLs requested, in order (query included).
  final List<Uri> requests = [];

  @override
  Future<Uint8List> get(Uri uri, {required int maxBytes}) async {
    requests.add(uri);
    checkFetchUri(uri);
    if (offline) throw const FetchException(FetchFailure.offline);
    if (error case final e?) throw e;
    final bytes = files['${uri.origin}${uri.path}'];
    if (bytes == null) {
      throw const FetchException(FetchFailure.notFound, status: 404);
    }
    if (bytes.length > maxBytes) {
      throw const FetchException(FetchFailure.tooLarge);
    }
    return bytes;
  }

  @override
  void close() {}
}

/// Syncs [targets] into [db] from [fetcher] (default: the repository's
/// `data/` at the default source), as the Sync button does.
Future<SyncReport> syncInto(
  AppDatabase db, {
  Set<String> targets = const {'waters'},
  HttpsFetcher? fetcher,
  DateTime Function()? now,
}) => SyncEngine(
  db,
  fetcher ?? FakeHttpsFetcher.dataDir(),
  now: now,
).run(targets);
