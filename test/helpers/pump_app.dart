import 'dart:io';

import 'package:coffee_diary/app/app.dart';
import 'package:coffee_diary/core/backup/backup_providers.dart';
import 'package:coffee_diary/core/backup/backup_state.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/database_provider.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/photos/photo_providers.dart';
import 'package:coffee_diary/core/photos/photo_store.dart';
import 'package:coffee_diary/core/platform/reminder_scheduler.dart';
import 'package:coffee_diary/core/platform/timer_cues.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_providers.dart';
import 'package:coffee_diary/core/sync/sync_providers.dart';
import 'package:coffee_diary/core/ui/theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_https_fetcher.dart';
import 'fake_reminder_scheduler.dart';
import 'fake_timer_cues.dart';
import 'temp_dir.dart';
import 'test_db.dart';

/// Provider overrides every test needs: in-memory [db] and initial [settings].
///
/// Timer cues go to [cues] (a fresh [FakeTimerCues] by default); sync
/// reads from [fetcher] (default: the repository's data/, no network).
List<Override> testOverrides(
  AppDatabase db,
  AppSettings settings, {
  FakeTimerCues? cues,
  FakeHttpsFetcher Function() fetcher = FakeHttpsFetcher.dataDir,
}) {
  final root = createTestDir();
  return [
    appDatabaseProvider.overrideWithValue(db),
    initialSettingsProvider.overrideWithValue(settings),
    timerCuesProvider.overrideWithValue(cues ?? FakeTimerCues()),
    photoStoreProvider.overrideWithValue(PhotoStore(root)),
    capturesDirProvider.overrideWithValue(Directory('${root.path}/captures')),
    // Sync never reaches the network in tests: the repo's data/ is served.
    httpsFetcherFactoryProvider.overrideWithValue(fetcher),
  ];
}

/// Wraps [child] with theme, localizations and a [ProviderScope].
///
/// Locale and theme mode come from [settings]. Reusable by shell tests, which
/// can pass `CoffeeDiaryApp` via their own scope using [testOverrides].
Widget testApp(
  Widget child, {
  required AppSettings settings,
  required AppDatabase db,
  TextDirection? textDirection,
  List<Override> overrides = const [],
}) {
  return ProviderScope(
    overrides: [...testOverrides(db, settings), ...overrides],
    child: Consumer(
      builder: (context, ref, _) {
        final s = ref.watch(settingsProvider);
        return MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: s.themeMode,
          locale: s.locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: textDirection == null
              ? null
              : (context, w) =>
                    Directionality(textDirection: textDirection, child: w!),
          home: child,
        );
      },
    ),
  );
}

/// Pumps [child] in a fully configured app and returns the in-memory DB.
Future<AppDatabase> pumpApp(
  WidgetTester tester,
  Widget child, {
  AppSettings settings = const AppSettings(),
  Locale? locale,
  Handedness? handedness,
  AppDatabase? db,
  TextDirection? textDirection,
  List<Override> overrides = const [],
}) async {
  final database = db ?? createTestDb();
  final effective = settings.copyWith(
    locale: locale ?? settings.locale,
    handedness: handedness ?? settings.handedness,
  );
  await tester.pumpWidget(
    testApp(
      child,
      settings: effective,
      db: database,
      textDirection: textDirection,
      overrides: overrides,
    ),
  );
  await tester.pumpAndSettle();
  return database;
}

/// Pumps the real [CoffeeDiaryApp] (router, shell, tabs) on an in-memory DB.
///
/// Returns the DB so tests can reload persisted settings from it. [overrides]
/// are added after the standard ones (fake clock, fake keep-awake, ...);
/// [scheduler] replaces the default fake reminder scheduler.
Future<AppDatabase> pumpCoffeeDiary(
  WidgetTester tester, {
  AppSettings settings = const AppSettings(),
  AppDatabase? db,
  FakeReminderScheduler? scheduler,
  BackupStateStore? backupStore,
  FakeTimerCues? cues,
  FakeHttpsFetcher Function() fetcher = FakeHttpsFetcher.dataDir,
  List<Override> overrides = const [],
}) async {
  final database = db ?? createTestDb();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...testOverrides(database, settings, cues: cues, fetcher: fetcher),
        reminderSchedulerProvider.overrideWithValue(
          scheduler ?? FakeReminderScheduler(),
        ),
        // The app starts the automatic backup: keep it off the disk.
        backupStateStoreProvider.overrideWithValue(
          backupStore ?? MemoryBackupStateStore(),
        ),
        ...overrides,
      ],
      child: const CoffeeDiaryApp(),
    ),
  );
  await tester.pumpAndSettle();
  return database;
}

/// Makes the test surface [size] tall/wide enough for long forms and sheets;
/// restored automatically when the test ends.
void useTallView(
  WidgetTester tester, {
  Size size = const Size(800, 2400),
  double pixelRatio = 1,
}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = pixelRatio;
  addTearDown(tester.view.reset);
}

/// Makes the test surface a real phone (360x640 logical px, the default for
/// "does it work on a small screen" tests); restored when the test ends.
void usePhoneView(WidgetTester tester) =>
    useTallView(tester, size: const Size(360, 640));

/// Taps destination [label] of the bottom navigation bar and settles.
Future<void> tapNavDestination(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}
