import 'package:drift/drift.dart';

import '../../sync/sync_ids.dart';
import 'entity_columns.dart';
import 'sync_sources_table.dart';

/// What sync knows about one record of one source (ADR-0043). The id is
/// `syncLocalId(sourceId, target, recordId)`, also the local row's id while
/// linked.
@DataClassName('SyncRecord')
@TableIndex(name: 'sync_records_source', columns: {#sourceId, #target})
class SyncRecords extends Table with EntityColumns {
  /// The source; its records go with it (the local rows stay).
  TextColumn get sourceId =>
      text().references(SyncSources, #id, onDelete: KeyAction.cascade)();

  /// A `SyncTarget.key`.
  TextColumn get target => text()();

  /// The record's id in the dataset.
  TextColumn get recordId => text()();

  /// Linked (sync manages the row) or released (never touched again).
  TextColumn get state => textEnum<SyncState>()();

  /// The canonical content sync last wrote; null when released.
  TextColumn get baseline => text().nullable()();

  /// The record is no longer at the source (kept, marked).
  BoolColumn get goneUpstream => boolean().withDefault(const Constant(false))();
}
