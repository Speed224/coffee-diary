import 'sync_ids.dart';

// The sync rules in one place (ADR-0043, spec §4.3, owner answer Q1). Pure
// Dart: the engine loads the inputs, calls [planTarget] and applies the plan.

/// What happened to one upstream record, as reported to the user.
enum SyncOutcome {
  /// A new record was added.
  added,

  /// An untouched, unused record was updated.
  updated,

  /// Upstream changed a record the user edited: kept as the user's.
  keptEdited,

  /// Upstream changed a record the user used: released, kept unchanged.
  keptUsed,

  /// A record is no longer at the source: kept, marked.
  goneUpstream,

  /// Not added: the user has a row with the same name (or the same id).
  skippedTaken,

  /// Not added: a row it references (a recipe's method) is missing.
  skippedMissingMethod,
}

/// One record of the source, ready to be written.
class UpstreamRecord<R> {
  /// Creates the record.
  const UpstreamRecord({
    required this.recordId,
    required this.row,
    required this.content,
    required this.nameKey,
    this.refsMissing = false,
  });

  /// The id in the dataset.
  final String recordId;

  /// The local row it becomes (opaque to the planner).
  final R row;

  /// Its content (`syncContent`).
  final String content;

  /// Its name key (`syncRowNameKey`).
  final String nameKey;

  /// A row it references does not exist (yet).
  final bool refsMissing;
}

/// A row of the target table as the planner sees it.
class LocalRow {
  /// Creates the view.
  const LocalRow({required this.content, required this.nameKey});

  /// Its content (`syncContent`).
  final String content;

  /// Its name key.
  final String nameKey;
}

/// The stored provenance of one record (a `sync_records` row).
class KnownRecord {
  /// Creates the view.
  const KnownRecord({
    required this.state,
    this.baseline,
    this.goneUpstream = false,
  });

  /// Linked or released.
  final SyncState state;

  /// The content sync last wrote; null when released.
  final String? baseline;

  /// No longer at the source.
  final bool goneUpstream;
}

/// A `sync_records` row to write (insert or update).
class RecordWrite extends KnownRecord {
  /// Creates the write.
  const RecordWrite(
    this.recordId, {
    required super.state,
    super.baseline,
    super.goneUpstream,
  });

  /// The id in the dataset.
  final String recordId;
}

/// What to write for one target of one source.
class SyncTargetPlan<R> {
  /// Creates the plan.
  const SyncTargetPlan({
    required this.inserts,
    required this.updates,
    required this.records,
    required this.counts,
  });

  /// New rows, in dataset order.
  final List<UpstreamRecord<R>> inserts;

  /// Rows to overwrite with upstream content.
  final List<UpstreamRecord<R>> updates;

  /// Provenance rows to write.
  final List<RecordWrite> records;

  /// Reported outcomes.
  final Map<SyncOutcome, int> counts;
}

/// Plans one target of source [sourceId] (spec §4.3 with Q1):
///
/// - a new record is added unless its id or name is taken, or a row it
///   references is missing;
/// - released records are never touched or re-added;
/// - a linked record whose row is gone (deleted) is released;
/// - an edited row (content ≠ baseline) is released: the user's forever;
/// - an unchanged upstream record changes nothing (clears `goneUpstream`);
/// - a changed upstream record of a **used** row releases it, row untouched;
/// - otherwise the row is updated.
///
/// When [complete] (every dataset of this target was read), a linked record
/// missing upstream is released if deleted or edited, else marked gone.
///
/// Contents are compared with [same] (the engine passes
/// `SyncContentEquality`, which survives new columns); string equality by
/// default.
SyncTargetPlan<R> planTarget<R>({
  required String sourceId,
  required String targetKey,
  required List<UpstreamRecord<R>> upstream,
  required Map<String, KnownRecord> records,
  required Map<String, LocalRow> rows,
  required Set<String> used,
  required Set<String> takenNameKeys,
  required bool complete,
  bool Function(String content, String? baseline) same = _sameString,
}) {
  final inserts = <UpstreamRecord<R>>[];
  final updates = <UpstreamRecord<R>>[];
  final writes = <RecordWrite>[];
  final counts = <SyncOutcome, int>{};
  final taken = {...takenNameKeys};
  void count(SyncOutcome o) => counts[o] = (counts[o] ?? 0) + 1;
  void release(String id) =>
      writes.add(RecordWrite(id, state: SyncState.released));

  for (final r in upstream) {
    final k = syncLocalId(sourceId, targetKey, r.recordId);
    final rec = records[r.recordId];
    final row = rows[k];
    if (rec == null) {
      if (row != null || taken.contains(r.nameKey)) {
        count(SyncOutcome.skippedTaken);
      } else if (r.refsMissing) {
        count(SyncOutcome.skippedMissingMethod);
      } else {
        inserts.add(r);
        taken.add(r.nameKey);
        writes.add(
          RecordWrite(r.recordId, state: SyncState.linked, baseline: r.content),
        );
        count(SyncOutcome.added);
      }
      continue;
    }
    if (rec.state == SyncState.released) continue;
    if (row == null) {
      release(r.recordId);
    } else if (!same(row.content, rec.baseline)) {
      release(r.recordId);
      if (!same(r.content, rec.baseline)) count(SyncOutcome.keptEdited);
    } else if (same(r.content, rec.baseline)) {
      if (rec.goneUpstream) {
        writes.add(
          RecordWrite(r.recordId, state: SyncState.linked, baseline: r.content),
        );
      }
    } else if (used.contains(k)) {
      release(r.recordId);
      count(SyncOutcome.keptUsed);
    } else if (!r.refsMissing) {
      updates.add(r);
      writes.add(
        RecordWrite(r.recordId, state: SyncState.linked, baseline: r.content),
      );
      count(SyncOutcome.updated);
    }
  }

  if (complete) {
    final upstreamIds = {for (final r in upstream) r.recordId};
    for (final MapEntry(key: id, value: rec) in records.entries) {
      if (rec.state != SyncState.linked || upstreamIds.contains(id)) continue;
      final row = rows[syncLocalId(sourceId, targetKey, id)];
      if (row == null || !same(row.content, rec.baseline)) {
        release(id);
      } else if (!rec.goneUpstream) {
        writes.add(
          RecordWrite(
            id,
            state: SyncState.linked,
            baseline: rec.baseline,
            goneUpstream: true,
          ),
        );
        count(SyncOutcome.goneUpstream);
      }
    }
  }
  return SyncTargetPlan(
    inserts: inserts,
    updates: updates,
    records: writes,
    counts: counts,
  );
}

bool _sameString(String content, String? baseline) => content == baseline;
