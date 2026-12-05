import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/app_database.dart';
import '../db/database_provider.dart';
import '../equipment/equipment_providers.dart';
import '../platform/reminder_scheduler.dart';
import '../settings/settings_providers.dart';
import 'maintenance_math.dart';
import 'maintenance_reminders.dart';
import 'maintenance_repository.dart';

/// The maintenance repository on the app database.
final maintenanceRepositoryProvider = Provider<MaintenanceRepository>(
  (ref) => MaintenanceRepository(ref.watch(appDatabaseProvider)),
);

/// Every maintenance item with its derived state, due ones first.
final maintenanceStatusesProvider = StreamProvider<List<MaintenanceStatus>>(
  (ref) => ref.watch(maintenanceRepositoryProvider).watchAll(DateTime.now),
);

/// The notification service on the maintenance items, the grinder names and
/// the notifications switch.
final maintenanceRemindersProvider = Provider<MaintenanceReminders>((ref) {
  final reminders = MaintenanceReminders(
    scheduler: ref.watch(reminderSchedulerProvider),
    statuses: ref.watch(maintenanceRepositoryProvider).watchAll(DateTime.now),
    enabled: ref.read(settingsProvider).notifications,
  );
  ref
    ..listen(
      settingsProvider.select((s) => s.notifications),
      (_, on) => reminders.setEnabled(enabled: on),
    )
    ..listen(grindersProvider, (_, grinders) {
      reminders.setGrinderNames({
        for (final g in grinders.value ?? const <Grinder>[]) g.id: g.name,
      });
    }, fireImmediately: true)
    ..onDispose(reminders.dispose);
  return reminders;
});
