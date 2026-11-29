import 'package:drift/drift.dart';

import 'entity_columns.dart';
import 'lots_table.dart';

/// Brew skeleton (ADR-0009): just what stock math needs; M4 adds columns.
@DataClassName('Brew')
@TableIndex(name: 'brews_lot', columns: {#lotId})
class Brews extends Table with EntityColumns {
  /// The bag used; a lot with brews cannot be deleted.
  TextColumn get lotId =>
      text().nullable().references(Lots, #id, onDelete: KeyAction.restrict)();

  /// Coffee used, in grams.
  RealColumn get doseGrams => real()();

  /// When the brew was made (UTC).
  DateTimeColumn get brewedAt => dateTime()();
}
