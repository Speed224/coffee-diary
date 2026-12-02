import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/reminder_scheduler.dart';
import '../../../core/rating/rating_providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/setting_tile.dart';
import '../../../core/ui/theme.dart';

/// Asks the OS for notification permission, then refreshes the state.
Future<bool> _askNotifications(WidgetRef ref) async {
  final enabled = await ref.read(reminderSchedulerProvider).request();
  ref.invalidate(notificationsEnabledProvider);
  return enabled;
}

/// Asks again; when the OS no longer shows the prompt, opens system settings.
Future<void> _fixNotifications(WidgetRef ref) async {
  if (await _askNotifications(ref)) return;
  await ref.read(reminderSchedulerProvider).openSettings();
}

/// The Notifications section of Settings: the master switch, the settings of
/// each kind of notification under it (disabled while it is off) and the
/// warning row when the OS blocks them.
class NotificationsSection extends ConsumerWidget {
  /// Creates the section; [change] saves an edit (the screen's error path).
  const NotificationsSection({required this.change, super.key});

  /// Applies and saves a settings edit.
  final Future<void> Function(AppSettings Function(AppSettings)) change;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = ref.watch(settingsProvider);
    // Switching notifications on (or the reminder from off) asks for the
    // permission (R12).
    Future<void> changeAndAsk(AppSettings Function(AppSettings) edit) async {
      final wasOff = s.activeReminderMinutes == 0;
      await change(edit);
      if (wasOff && ref.read(settingsProvider).activeReminderMinutes > 0) {
        unawaited(_askNotifications(ref));
      }
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(l10n.settingsSectionNotifications),
        SettingTile<bool>(
          title: l10n.settingsNotifications,
          subtitle: l10n.settingsNotificationsHint,
          icon: Icons.notifications_outlined,
          value: s.notifications,
          onChanged: (v) => changeAndAsk((x) => x.copyWith(notifications: v)),
        ),
        SettingTile<int>(
          title: l10n.settingsRatingReminder,
          icon: Icons.star_outline,
          value: s.ratingReminderMinutes,
          options: reminderMinutesPresets,
          labelOf: l10n.durationMinutesOrOff,
          enabled: s.notifications,
          onChanged: (v) =>
              changeAndAsk((x) => x.copyWith(ratingReminderMinutes: v)),
        ),
        if (s.activeReminderMinutes > 0 &&
            ref.watch(notificationsEnabledProvider).value == false)
          ListTile(
            leading: Icon(
              Icons.notifications_off_outlined,
              color: AppTheme.colorsOf(context).warning,
            ),
            title: Text(l10n.settingsNotificationsOff),
            subtitle: Text(l10n.settingsNotificationsOffHint),
            onTap: () => _fixNotifications(ref),
          ),
      ],
    );
  }
}
