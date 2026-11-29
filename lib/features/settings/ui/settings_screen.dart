import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/setting_tile.dart';

// The language option type is a language code; '' means "follow the system".
// (A nullable option would be indistinguishable from a dismissed sheet.)
const String _systemLanguage = '';

/// All user settings, one [SettingTile] per setting.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s = ref.watch(settingsProvider);
    void change(AppSettings Function(AppSettings) edit) =>
        ref.read(settingsProvider.notifier).change(edit);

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
          SettingTile<String>(
            title: l10n.settingsLanguage,
            icon: Icons.language,
            value: s.locale?.languageCode ?? _systemLanguage,
            options: [
              _systemLanguage,
              for (final l in AppLocalizations.supportedLocales) l.languageCode,
            ],
            labelOf: (code) => code == _systemLanguage
                ? l10n.settingsLanguageSystem
                : lookupAppLocalizations(Locale(code)).languageNativeName,
            onChanged: (code) => change(
              (x) => x.copyWith(
                locale: code == _systemLanguage ? null : Locale(code),
              ),
            ),
          ),
          SettingTile<Handedness>(
            title: l10n.settingsHandedness,
            icon: Icons.pan_tool_outlined,
            value: s.handedness,
            options: Handedness.values,
            labelOf: (h) => switch (h) {
              Handedness.left => l10n.settingsHandednessLeft,
              Handedness.center => l10n.settingsHandednessCenter,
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
          SectionHeader(l10n.settingsSectionBrewing),
          SettingTile<int>(
            title: l10n.settingsRatingReminder,
            icon: Icons.star_outline,
            value: s.ratingReminderMinutes,
            options: reminderMinutesPresets,
            labelOf: l10n.durationMinutesOrOff,
            onChanged: (v) =>
                change((x) => x.copyWith(ratingReminderMinutes: v)),
          ),
          SettingTile<bool>(
            title: l10n.settingsTimerHaptics,
            icon: Icons.vibration,
            value: s.timerHaptics,
            labelOf: (_) => '',
            onChanged: (v) => change((x) => x.copyWith(timerHaptics: v)),
          ),
          SettingTile<bool>(
            title: l10n.settingsTimerSound,
            icon: Icons.volume_up_outlined,
            value: s.timerSound,
            labelOf: (_) => '',
            onChanged: (v) => change((x) => x.copyWith(timerSound: v)),
          ),
          SettingTile<bool>(
            title: l10n.settingsTimerKeepAwake,
            icon: Icons.screen_lock_portrait_outlined,
            value: s.timerKeepAwake,
            labelOf: (_) => '',
            onChanged: (v) => change((x) => x.copyWith(timerKeepAwake: v)),
          ),
        ],
      ),
    );
  }
}
