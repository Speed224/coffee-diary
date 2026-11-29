import 'dart:convert';

import '../db/app_database.dart';
import 'app_settings.dart';

/// Persists [AppSettings] as one JSON row per key in the `settings` table.
class SettingsRepository {
  /// Creates a repository on [db].
  SettingsRepository(this._db);

  final AppDatabase _db;

  /// Loads settings; rows with invalid JSON are skipped (default used).
  Future<AppSettings> load() async {
    final rows = await _db.select(_db.settingsTable).get();
    final json = <String, Object?>{};
    for (final row in rows) {
      try {
        json[row.key] = jsonDecode(row.value);
      } on FormatException {
        continue;
      }
    }
    return AppSettings.fromJson(json);
  }

  /// Upserts every setting in a single batch.
  Future<void> save(AppSettings settings) async {
    await _db.batch((batch) {
      batch.insertAllOnConflictUpdate(_db.settingsTable, [
        for (final e in settings.toJson().entries)
          SettingsTableCompanion.insert(key: e.key, value: jsonEncode(e.value)),
      ]);
    });
  }
}
