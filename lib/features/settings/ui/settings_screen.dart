import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/backup/backup_providers.dart';
import '../../../core/backup/backup_state.dart';
import '../../../core/catalog/catalog_kind.dart';
import '../../../core/equipment/grinder_labels.dart';
import '../../../core/equipment/water_labels.dart';
import '../../../core/export/app_version.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/reminder_scheduler.dart';
import '../../../core/rating/rating_providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/ui/action_tile.dart';
import '../../../core/ui/coffee_mark.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/setting_tile.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/theme.dart';
import 'backup_status.dart';
import 'web_links.dart';

typedef _NavRow = ({
  IconData icon,
  String Function(AppLocalizations) title,
  String route,
});

/// The rows of the Equipment section.
final List<_NavRow> _equipmentRows = [
  (
    icon: Icons.local_cafe_outlined,
    title: (l10n) => l10n.equipmentMethods,
    route: AppRoutes.methods,
  ),
  (
    icon: grinderIcon,
    title: (l10n) => l10n.equipmentGrinders,
    route: AppRoutes.grinders,
  ),
  (
    icon: waterIcon,
    title: (l10n) => l10n.equipmentWaters,
    route: AppRoutes.waters,
  ),
  (
    icon: Icons.menu_book_outlined,
    title: (l10n) => l10n.equipmentRecipes,
    route: AppRoutes.recipes,
  ),
];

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

/// All user settings, one [SettingTile] per setting.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = ref.watch(settingsProvider);
    final backup = ref.watch(backupStateProvider).value ?? const BackupState();
    final messenger = ScaffoldMessenger.of(context);
    Future<void> change(AppSettings Function(AppSettings) edit) async {
      try {
        await ref.read(settingsProvider.notifier).change(edit);
      } on Exception {
        snackOn(messenger, l10n.settingsSaveError);
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.navSettings)),
      body: ListView(
        children: [
          SectionHeader(l10n.settingsSectionAppearance),
          SettingTile<ThemeMode>(
            title: l10n.settingsThemeMode,
            icon: Icons.brightness_6_outlined,
            value: s.themeMode,
            options: ThemeMode.values,
            labelOf: (m) => switch (m) {
              ThemeMode.system => l10n.settingsThemeSystem,
              ThemeMode.light => l10n.settingsThemeLight,
              ThemeMode.dark => l10n.settingsThemeDark,
            },
            onChanged: (v) => change((x) => x.copyWith(themeMode: v)),
          ),
          SettingTile<Locale?>(
            title: l10n.settingsLanguage,
            icon: Icons.language,
            value: s.locale,
            options: [null, ...AppLocalizations.supportedLocales],
            labelOf: (locale) => locale == null
                ? l10n.settingsLanguageSystem
                : _nativeName(locale),
            onChanged: (locale) => change((x) => x.copyWith(locale: locale)),
          ),
          SettingTile<Handedness>(
            title: l10n.settingsHandedness,
            icon: Icons.pan_tool_outlined,
            value: s.handedness,
            options: Handedness.values,
            labelOf: (h) => switch (h) {
              Handedness.left => l10n.settingsHandednessLeft,
              Handedness.centerLeft => l10n.settingsHandednessCenterLeft,
              Handedness.centerRight => l10n.settingsHandednessCenterRight,
              Handedness.right => l10n.settingsHandednessRight,
            },
            onChanged: (v) => change((x) => x.copyWith(handedness: v)),
          ),
          SectionHeader(l10n.settingsSectionStock),
          SettingTile<int>(
            title: l10n.settingsLowStockDefault,
            icon: Icons.production_quantity_limits,
            value: s.lowStockDefaultGrams,
            options: lowStockGramsPresets,
            labelOf: (g) => l10n.unitGrams(g),
            onChanged: (v) =>
                change((x) => x.copyWith(lowStockDefaultGrams: v)),
          ),
          SettingTile<bool>(
            title: l10n.settingsAutoArchive,
            icon: Icons.archive_outlined,
            value: s.autoArchiveFinishedLots,
            onChanged: (v) =>
                change((x) => x.copyWith(autoArchiveFinishedLots: v)),
          ),
          SectionHeader(l10n.settingsSectionCatalog),
          for (final kind in CatalogKind.values)
            ActionTile(
              icon: Icons.list_alt_outlined,
              title: l10n.catalogKindPlural(kind.name),
              navigates: true,
              onTap: () => context.push(AppRoutes.catalogValues(kind)),
            ),
          SectionHeader(l10n.settingsSectionBrewing),
          SettingTile<int>(
            title: l10n.settingsRatingReminder,
            icon: Icons.star_outline,
            value: s.ratingReminderMinutes,
            options: reminderMinutesPresets,
            labelOf: l10n.durationMinutesOrOff,
            onChanged: (v) async {
              final wasOff = s.ratingReminderMinutes == 0;
              await change((x) => x.copyWith(ratingReminderMinutes: v));
              // Switching the reminder on asks for the permission (R12).
              if (wasOff && v > 0) unawaited(_askNotifications(ref));
            },
          ),
          if (s.ratingReminderMinutes > 0 &&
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
          SettingTile<bool>(
            title: l10n.settingsTimerHaptics,
            subtitle: l10n.settingsTimerHapticsHint,
            icon: Icons.vibration,
            value: s.timerHaptics,
            onChanged: (v) => change((x) => x.copyWith(timerHaptics: v)),
          ),
          SettingTile<bool>(
            title: l10n.settingsTimerSound,
            subtitle: l10n.settingsTimerSoundHint,
            icon: Icons.volume_up_outlined,
            value: s.timerSound,
            onChanged: (v) => change((x) => x.copyWith(timerSound: v)),
          ),
          SettingTile<bool>(
            title: l10n.settingsTimerKeepAwake,
            icon: Icons.screen_lock_portrait_outlined,
            value: s.timerKeepAwake,
            onChanged: (v) => change((x) => x.copyWith(timerKeepAwake: v)),
          ),
          SectionHeader(l10n.settingsSectionEquipment),
          for (final row in _equipmentRows)
            ActionTile(
              icon: row.icon,
              title: row.title(l10n),
              navigates: true,
              onTap: () => context.push(row.route),
            ),
          SectionHeader(l10n.settingsSectionData),
          ActionTile(
            icon: Icons.backup_outlined,
            title: l10n.dataTitle,
            subtitle: backupStatusText(
              l10n,
              backup,
              Localizations.localeOf(context).toLanguageTag(),
            ),
            error: backup.failing,
            navigates: true,
            onTap: () => context.push(AppRoutes.data),
          ),
          SectionHeader(l10n.settingsSectionAbout),
          // Plain tile: an ActionTile without onTap would look disabled.
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(l10n.aboutVersion),
            subtitle: const Text(appVersion),
          ),
          ActionTile(
            icon: Icons.language,
            title: l10n.aboutWebsite,
            subtitle: displayUrl(websiteUrl),
            onTap: () => openWebLink(context, ref, websiteUrl),
          ),
          ActionTile(
            icon: Icons.privacy_tip_outlined,
            title: l10n.aboutPrivacy,
            navigates: true,
            onTap: () => context.push(AppRoutes.privacy),
          ),
          ActionTile(
            icon: Icons.description_outlined,
            title: l10n.aboutLicenses,
            navigates: true,
            onTap: () => showLicensePage(
              context: context,
              applicationName: l10n.appTitle,
              applicationVersion: appVersion,
              applicationIcon: const CoffeeMark(size: 48),
            ),
          ),
        ],
      ),
    );
  }
}

String _nativeName(Locale locale) =>
    AppLocalizations.delegate.isSupported(locale)
    ? lookupAppLocalizations(locale).languageNativeName
    : locale.toLanguageTag();
