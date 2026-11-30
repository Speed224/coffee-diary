import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../brew/brew_providers.dart';
import '../db/database_provider.dart';
import '../platform/reminder_scheduler.dart';
import '../settings/settings_providers.dart';
import 'rating_reminders.dart';
import 'ratings_repository.dart';

/// The ratings repository on the app database.
final ratingsRepositoryProvider = Provider<RatingsRepository>(
  (ref) => RatingsRepository(ref.watch(appDatabaseProvider)),
);

/// The rating of one brew with its tags; null when not rated.
final ratingEntryProvider = StreamProvider.family<RatingEntry?, String>(
  (ref, brewId) => ref.watch(ratingsRepositoryProvider).watch(brewId),
);

/// Whether the OS lets the app show notifications; invalidate on resume and
/// after a permission request.
final notificationsEnabledProvider = FutureProvider<bool>(
  (ref) => ref.watch(reminderSchedulerProvider).areEnabled(),
);

/// The reminder service on the unrated brews and the delay setting.
final ratingRemindersProvider = Provider<RatingReminders>((ref) {
  final reminders = RatingReminders(
    scheduler: ref.watch(reminderSchedulerProvider),
    unratedSince: ref.watch(brewsRepositoryProvider).watchUnratedSince,
    isForeground: () =>
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    minutes: ref.read(settingsProvider).ratingReminderMinutes,
  );
  ref.listen(
    settingsProvider.select((s) => s.ratingReminderMinutes),
    (_, minutes) => reminders.setMinutes(minutes),
  );
  ref.onDispose(reminders.dispose);
  return reminders;
});
