import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/db/database_provider.dart';
import '../core/l10n/l10n.dart';
import '../core/photos/photo_janitor.dart';
import '../core/photos/photo_providers.dart';
import '../core/photos/photo_store.dart';
import '../core/recovery/diary_recovery.dart';
import '../core/settings/app_settings.dart';
import '../core/settings/settings_providers.dart';
import '../core/ui/theme.dart';
import '../features/recovery/ui/recovery_screen.dart';
import 'app.dart';

/// Opens the diary and runs the app on it, or the recovery screen when it
/// does not open (ADR-0064). [captures] is the raw camera captures folder.
Future<void> launch(DiaryRecovery recovery, Directory captures) async {
  void run(OpenedDiary diary) => _runDiary(diary, recovery.documents, captures);
  final OpenedDiary diary;
  try {
    diary = await recovery.open();
  } on Object catch (e, stack) {
    debugPrint('The diary does not open: $e\n$stack');
    runApp(
      ProviderScope(
        overrides: [
          initialSettingsProvider.overrideWithValue(const AppSettings()),
        ],
        child: RecoveryApp(recovery: recovery, error: e, onOpened: run),
      ),
    );
    return;
  }
  run(diary);
}

void _runDiary(OpenedDiary diary, Directory documents, Directory captures) {
  final store = PhotoStore(documents);
  final janitor = PhotoJanitor(diary.db, store, captures: captures);
  runApp(
    ProviderScope(
      // Never the state of the recovery app: its overrides differ.
      key: UniqueKey(),
      overrides: [
        appDatabaseProvider.overrideWithValue(diary.db),
        initialSettingsProvider.overrideWithValue(diary.settings),
        photoStoreProvider.overrideWithValue(store),
        capturesDirProvider.overrideWithValue(captures),
        photoJanitorProvider.overrideWithValue(janitor),
      ],
      child: const CoffeeDiaryApp(),
    ),
  );
  unawaited(janitor.sweep());
}

/// The recovery screen as an app of its own: the settings are in the diary
/// that does not open, so it follows the system theme and language.
class RecoveryApp extends StatelessWidget {
  /// Creates it; see [RecoveryScreen].
  const RecoveryApp({
    required this.recovery,
    required this.error,
    required this.onOpened,
    super.key,
  });

  /// Does the work.
  final DiaryRecovery recovery;

  /// What kept the diary from opening.
  final Object error;

  /// Starts the app on the diary that opened.
  final void Function(OpenedDiary diary) onOpened;

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    onGenerateTitle: (context) => context.l10n.appTitle,
    home: RecoveryScreen(recovery: recovery, error: error, onOpened: onOpened),
  );
}
