import 'package:drift/drift.dart';

/// Key/value settings storage; `value` holds a JSON-encoded setting.
@DataClassName('SettingRow')
class SettingsTable extends Table {
  @override
  String get tableName => 'settings';

  /// Setting key (same as the `AppSettings` JSON key).
  TextColumn get key => text()();

  /// JSON-encoded setting value.
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}
