import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/l10n/l10n.dart';

import '../core/settings/settings_providers.dart';
import '../core/ui/theme.dart';
import '../features/rating/ui/rating_reminder_host.dart';
import '../features/settings/ui/backup_host.dart';
import 'launch_action_host.dart';
import 'router.dart';
import 'splash_theme_sync.dart';

/// Root widget of Coffee Diary.
class CoffeeDiaryApp extends ConsumerWidget {
  const CoffeeDiaryApp({super.key});

  static final ThemeData _light = AppTheme.light();
  static final ThemeData _dark = AppTheme.dark();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    ref.watch(splashThemeSyncProvider);
    final locale = ref.watch(settingsProvider.select((s) => s.locale));
    return MaterialApp.router(
      routerConfig: ref.watch(routerProvider),
      theme: _light,
      darkTheme: _dark,
      themeMode: themeMode,
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => RatingReminderHost(
        child: LaunchActionHost(child: BackupHost(child: child!)),
      ),
      onGenerateTitle: (context) => context.l10n.appTitle,
    );
  }
}
