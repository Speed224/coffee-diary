import 'package:drift/drift.dart';

import 'entity_columns.dart';

/// A place datasets are downloaded from (ADR-0043). The default source has
/// the fixed id `coffee-diary`; others a uuid.
@DataClassName('SyncSource')
class SyncSources extends Table with EntityColumns {
  /// Display name (required).
  TextColumn get name => text()();

  /// Normalized `https://…/` address (`normalizeSourceUrl`).
  TextColumn get baseUrl => text()();

  /// Sync reads only enabled sources.
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();

  /// The last run that read this source's manifest.
  DateTimeColumn get lastSyncedAt => dateTime().nullable()();

  /// Removed by the user but kept for its released records, so adding the
  /// same address again never re-adds rows the user deleted (v15). Hidden
  /// from lists and never synced.
  BoolColumn get removed => boolean().withDefault(const Constant(false))();
}
