import 'sync_plan.dart';

// What a sync run reports (ADR-0043): the engine's result types, apart from
// the engine so the UI reads them without the fetch and apply code.

/// Why a whole source was skipped.
enum SourceFailure {
  /// No connection.
  offline,

  /// The server answered with an error, timed out or failed TLS.
  unreachable,

  /// No manifest at the address (HTTP 404).
  notFound,

  /// The manifest (or the run) is not valid.
  invalid,

  /// The manifest is newer than this app reads.
  newerFormat,

  /// Not https, or redirected to http.
  insecure,
}

/// A dataset that was skipped.
class DatasetProblem {
  /// Creates the problem.
  const DatasetProblem(
    this.datasetId, {
    this.detail = '',
    this.needsNewerApp = false,
  });

  /// The manifest id of the dataset.
  final String datasetId;

  /// Where and why (record id and field), for an invalid dataset.
  final String detail;

  /// The dataset's schema is newer than this app reads.
  final bool needsNewerApp;
}

/// What a run did with one source.
class SourceReport {
  /// Creates the report.
  const SourceReport({
    required this.sourceName,
    this.failure,
    this.httpStatus,
    this.counts = const {},
    this.problems = const [],
  });

  /// The source's name.
  final String sourceName;

  /// Set when the whole source was skipped.
  final SourceFailure? failure;

  /// The HTTP status of an [SourceFailure.unreachable] answer, if any.
  final int? httpStatus;

  /// The outcomes, summed over the targets.
  final Map<SyncOutcome, int> counts;

  /// The datasets that were skipped.
  final List<DatasetProblem> problems;
}

/// The result of a run.
class SyncReport {
  /// Creates the report.
  const SyncReport(this.sources, {this.cancelled = false});

  /// One report per enabled source, in run order.
  final List<SourceReport> sources;

  /// The user cancelled: nothing was written.
  final bool cancelled;

  /// Whether the run changed or reported anything about the user's data.
  bool get changed => sources.any(
    (s) => s.counts.entries.any((e) => e.value > 0 && _changes.contains(e.key)),
  );

  static const _changes = {
    SyncOutcome.added,
    SyncOutcome.updated,
    SyncOutcome.keptEdited,
    SyncOutcome.keptUsed,
    SyncOutcome.goneUpstream,
  };

  /// Whether every source failed for want of a connection.
  bool get allOffline =>
      sources.isNotEmpty &&
      sources.every((s) => s.failure == SourceFailure.offline);

  /// Whether the result sheet is worth showing: a change, a failure or a
  /// problem. Skips alone are "Up to date" (they repeat every run).
  bool get worthShowing =>
      changed || sources.any((s) => s.failure != null || s.problems.isNotEmpty);
}

/// What a run is doing now (progress dialog).
class SyncProgress {
  /// Creates the progress.
  const SyncProgress(this.sourceName, {this.datasetId, this.applying = false});

  /// The source being read.
  final String sourceName;

  /// The dataset being downloaded; null while reading the manifest.
  final String? datasetId;

  /// Writing to the database.
  final bool applying;
}
