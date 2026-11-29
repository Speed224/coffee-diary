import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database_provider.dart';
import 'app_settings.dart';
import 'settings_repository.dart';

/// The settings repository on the app database.
final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(appDatabaseProvider)),
);

/// Settings loaded before the first frame; overridden in `main` and tests.
final initialSettingsProvider = Provider<AppSettings>(
  (ref) => throw UnimplementedError('Override initialSettingsProvider'),
);

/// Current settings; edit them through [SettingsController.change].
final settingsProvider = NotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);

/// Only the handedness, so widgets rebuild when just that changes.
final handednessProvider = Provider<Handedness>(
  (ref) => ref.watch(settingsProvider.select((s) => s.handedness)),
);

/// Holds the settings and persists every change.
class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.watch(initialSettingsProvider);

  /// Applies [edit], saves the result, then publishes it.
  Future<void> change(AppSettings Function(AppSettings) edit) async {
    final next = edit(state);
    await ref.read(settingsRepositoryProvider).save(next);
    state = next;
  }
}
