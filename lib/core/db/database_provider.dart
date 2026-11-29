import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// The app database; tests override it with `AppDatabase.inMemory()`.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.open();
  ref.onDispose(db.close);
  return db;
});
