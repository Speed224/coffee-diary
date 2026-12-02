import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../db/app_database.dart';
import '../equipment/brew_field.dart';
import 'https_fetcher.dart';
import 'sync_content.dart';
import 'sync_format.dart';
import 'sync_ids.dart';
import 'sync_plan.dart';
import 'sync_report.dart';
import 'sync_targets.dart';

// The network phase of a sync run (ADR-0043): downloads and checks, never
// writes. The engine then applies what was read (`sync_apply.dart`).

/// What the network phase read from one source.
class FetchedSource {
  /// Creates the result for [source], empty.
  FetchedSource(this.source);

  /// The source read.
  final SyncSource source;

  /// Set when the whole source is skipped.
  SourceFailure? failure;

  /// The HTTP status of a failed manifest download.
  int? httpStatus;

  /// The manifest was read: the source takes part in the apply phase.
  bool manifestRead = false;

  /// The checked records, per target key.
  final Map<String, List<UpstreamRecord<DataClass>>> upstream = {};

  /// Targets with a dataset that was not read (no "gone upstream" then).
  final Set<String> incomplete = {};

  /// The datasets that were skipped.
  final List<DatasetProblem> problems = [];

  /// Whether the apply phase uses this source.
  bool get applies => manifestRead && failure == null;
}

/// The network phase for one source: no DB writes. Reads the manifest of
/// [source] and the datasets of [targetKeys] with [fetcher]; stops between
/// datasets once [cancelled] says so.
Future<FetchedSource> fetchSource(
  AppDatabase db,
  HttpsFetcher fetcher,
  SyncSource source,
  Set<String> targetKeys,
  DateTime now, {
  required bool Function() cancelled,
  void Function(SyncProgress)? onProgress,
}) async {
  final out = FetchedSource(source);
  onProgress?.call(SyncProgress(source.name));
  final SyncManifest manifest;
  try {
    manifest = parseManifest(
      await fetcher.get(
        Uri.parse('${source.baseUrl}manifest.json'),
        maxBytes: maxManifestBytes,
      ),
    );
  } on FetchException catch (e) {
    out
      ..failure = _failureOf(e)
      ..httpStatus = e.status;
    return out;
  } on NewerFormatException {
    return out..failure = SourceFailure.newerFormat;
  } on SyncFormatException catch (e) {
    debugPrint('Sync manifest invalid: $e');
    return out..failure = SourceFailure.invalid;
  } on FormatException {
    return out..failure = SourceFailure.insecure;
  }
  out.manifestRead = true;
  final order = [for (final t in syncTargets) t.key];
  final entries = [
    for (final d in manifest.datasets)
      if (targetKeys.contains(d.target) && order.contains(d.target)) d,
  ]..sort((a, b) => order.indexOf(a.target) - order.indexOf(b.target));
  final methods = <String, Set<BrewField>>{};
  for (final entry in entries) {
    if (cancelled()) break;
    final target = syncTargetOf(entry.target);
    if (entry.schemaVersion > target.schemaVersion) {
      out.problems.add(DatasetProblem(entry.id, needsNewerApp: true));
      out.incomplete.add(target.key);
      continue;
    }
    onProgress?.call(SyncProgress(source.name, datasetId: entry.id));
    try {
      final bytes = await fetcher.get(
        datasetUri(source.baseUrl, entry.path, entry.version),
        maxBytes: maxDatasetBytes,
      );
      final records = upstreamRecords(
        db,
        parseDataset(bytes, entry, target),
        target,
        sourceId: source.id,
        now: now,
        methods: methods,
      );
      final list = out.upstream.putIfAbsent(target.key, () => []);
      final seen = {for (final r in list) r.recordId};
      final repeated = records.where((r) => seen.contains(r.recordId));
      if (repeated.isNotEmpty) {
        throw SyncFormatException(
          '${entry.id}#${repeated.first.recordId}',
          'id repeats another dataset',
        );
      }
      list.addAll(records);
    } on FetchException catch (e) {
      if (e.failure == FetchFailure.offline ||
          e.failure == FetchFailure.timeout) {
        // The connection dropped: nothing of this source is trusted.
        out
          ..failure = _failureOf(e)
          ..upstream.clear()
          ..problems.clear();
        return out;
      }
      out.problems.add(
        DatasetProblem(
          entry.id,
          detail: e.status == null ? e.failure.name : 'HTTP ${e.status}',
        ),
      );
      out.incomplete.add(target.key);
    } on SyncFormatException catch (e) {
      out.problems.add(DatasetProblem(entry.id, detail: e.where));
      out.incomplete.add(target.key);
      debugPrint('Sync dataset invalid: $e');
    } on FormatException catch (e) {
      out.problems.add(DatasetProblem(entry.id, detail: e.message));
      out.incomplete.add(target.key);
    }
  }
  return out;
}

SourceFailure _failureOf(FetchException e) => switch (e.failure) {
  FetchFailure.offline => SourceFailure.offline,
  FetchFailure.notFound => SourceFailure.notFound,
  FetchFailure.insecure => SourceFailure.insecure,
  FetchFailure.tooLarge => SourceFailure.invalid,
  FetchFailure.timeout ||
  FetchFailure.httpStatus ||
  FetchFailure.tls => SourceFailure.unreachable,
};
