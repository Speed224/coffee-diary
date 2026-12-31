import 'dart:io';
import 'dart:ui' show Locale;

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/data_transfer.dart';
import 'package:coffee_diary/core/export/export_files.dart';
import 'package:coffee_diary/core/export/export_writer.dart';
import 'package:coffee_diary/core/export/import_reader.dart';
import 'package:coffee_diary/core/export/importer.dart';
import 'package:coffee_diary/core/photos/photo_janitor.dart';
import 'package:coffee_diary/core/photos/photo_store.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_repository.dart';
import 'package:coffee_diary/core/settings/stock_view.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_file_transfer.dart';
import 'temp_dir.dart';

/// The fixed clock of the export tests.
final DateTime exportClock = DateTime.utc(2026, 3, 1, 12, 30, 45, 678);

/// Settings that differ from the defaults in every field.
const AppSettings nonDefaultSettings = AppSettings(
  locale: Locale('it'),
  handedness: Handedness.left,
  lowStockDefaultGrams: 75,
  ratingReminderMinutes: 20,
  notifications: false,
  timerHaptics: false,
  timerSound: false,
  timerKeepAwake: false,
  guideVoice: true,
  autoArchiveFinishedLots: true,
  stockView: StockView(
    status: StockFilter.archived,
    originId: 'origin:ET',
    roaster: 'Acme',
    processId: 'process:washed',
    roastLevelId: 'roastLevel:light',
    lowStockOnly: true,
    favoritesOnly: true,
    sort: StockSort.roastDate,
    descending: true,
    bagSort: BagSort.gramsLeft,
    bagDescending: true,
  ),
);

/// `data.json` text of [db] with [settings] and the fixed clock.
Future<String> exportText(
  AppDatabase db, {
  AppSettings settings = const AppSettings(),
  DateTime? at,
  PhotoStore? photos,
}) async {
  final file = File('${createTestDir().path}/data.json');
  await ExportWriter(
    db,
    photos: photos,
    now: () => at ?? exportClock,
  ).writeDataJson(file, settings);
  return file.readAsString();
}

/// Writes [text] to a new file and reads it into a plan on [db].
Future<ImportPlan> planOf(AppDatabase db, String text) async {
  final file = File('${createTestDir().path}/in.json')..writeAsStringSync(text);
  return ImportReader(db).read(file);
}

/// Replace-imports [text] into [db].
Future<void> replaceWith(AppDatabase db, String text) async {
  final plan = await planOf(db, text);
  await Importer(
    db,
    cancelReminders: () async {},
  ).apply(plan, ImportMode.replace);
}

/// A [DataTransfer] on [db] with temp directories and recorded callbacks.
class TestTransfer {
  /// Creates one.
  /// [root] reuses the directories of an earlier rig (an app restart).
  TestTransfer(this.db, {DateTime Function()? now, Directory? root}) {
    final base = root ?? createTestDir();
    this.root = base;
    temp = Directory('${base.path}/temp')..createSync(recursive: true);
    support = Directory('${base.path}/support')..createSync(recursive: true);
    photos = PhotoStore(
      Directory('${base.path}/documents')..createSync(recursive: true),
    );
    janitor = PhotoJanitor(db, photos);
    transfer = DataTransfer(
      db: db,
      janitor: janitor,
      files: ExportFiles(files, () async => temp),
      tempDir: () async => temp,
      supportDir: () async => support,
      settings: () => settings,
      cancelReminders: () async => cancelled++,
      publishSettings: (s) async {
        published.add(s);
        settings = s;
      },
      now: now ?? () => exportClock,
    );
  }

  /// The database.
  final AppDatabase db;

  /// The directory holding temp, support and documents.
  late final Directory root;

  /// The fake platform.
  final FakeFileTransfer files = FakeFileTransfer();

  /// The settings the "app" holds; replaced by published ones.
  AppSettings settings = const AppSettings();

  /// How many times reminders were cancelled.
  int cancelled = 0;

  /// Settings published after replace imports.
  final List<AppSettings> published = [];

  /// The temp directory.
  late final Directory temp;

  /// The support directory.
  late final Directory support;

  /// The photo files (`<root>/documents/photos`).
  late final PhotoStore photos;

  /// The janitor of [photos].
  late final PhotoJanitor janitor;

  /// The orchestrator under test.
  late final DataTransfer transfer;

  /// Settings stored in the database.
  Future<AppSettings> stored() => SettingsRepository(db).load();
}
