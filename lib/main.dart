import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'core/db/app_database.dart';
import 'core/db/database_provider.dart';
import 'core/photos/photo_janitor.dart';
import 'core/photos/photo_providers.dart';
import 'core/photos/photo_store.dart';
import 'core/settings/settings_providers.dart';
import 'core/settings/settings_repository.dart';
import 'features/stats/data/world_map_license.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = AppDatabase.open();
  final settings = await SettingsRepository(db).load();
  final store = PhotoStore(await getApplicationDocumentsDirectory());
  final captures = Directory(
    '${(await getTemporaryDirectory()).path}/captures',
  );
  final janitor = PhotoJanitor(db, store, captures: captures);
  registerMapLicense();
  runApp(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        initialSettingsProvider.overrideWithValue(settings),
        photoStoreProvider.overrideWithValue(store),
        capturesDirProvider.overrideWithValue(captures),
        photoJanitorProvider.overrideWithValue(janitor),
      ],
      child: const CoffeeDiaryApp(),
    ),
  );
  unawaited(janitor.sweep());
}
