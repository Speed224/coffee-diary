import 'dart:ui' show Locale;

import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../l10n/l10n.dart';
import 'stock_view.dart';

/// Where primary actions sit: a left- or right-hand layout at the screen edge
/// or shifted toward the middle (`core/ui/handed.dart`).
enum Handedness { left, centerLeft, centerRight, right }

/// Handedness names written by older versions (settings rows and backups):
/// `center` (until 1.0.0-rc.8) laid actions out like today's center-left.
const Map<String, Handedness> _legacyHandedness = {
  'center': Handedness.centerLeft,
};

/// Allowed low-stock thresholds offered in the UI (grams).
const List<int> lowStockGramsPresets = [25, 50, 100, 150, 200, 250];

/// Shortest rating reminder delay in minutes (R8).
const int minRatingReminderMinutes = 1;

/// Longest rating reminder delay in minutes (R8).
const int maxRatingReminderMinutes = 60;

/// Default rating reminder delay in minutes.
const int defaultRatingReminderMinutes = 15;

/// Largest delay older versions stored (up to 240 minutes, 0 = off); read
/// as is and brought into range by [normalizeSettings].
const int _storedMaxReminderMinutes = 240;

const Object _unset = Object();
final RegExp _languageCode = RegExp(r'^[a-z]{2,3}$');

/// Immutable user settings. The JSON form is also `data.json.settings`
/// in the export format; each field name is its JSON key.
class AppSettings {
  /// Creates settings; every parameter defaults to the app default.
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.locale,
    this.handedness = Handedness.right,
    this.lowStockDefaultGrams = 50,
    this.ratingReminderMinutes = defaultRatingReminderMinutes,
    this.notifications = true,
    this.timerHaptics = true,
    this.timerSound = true,
    this.timerKeepAwake = true,
    this.guideVoice = false,
    this.autoArchiveFinishedLots = false,
    this.stockView = const StockView(),
  });

  /// Reads settings from JSON; never throws. Missing, unknown, wrong-type or
  /// out-of-range values fall back to the default.
  factory AppSettings.fromJson(Map<String, Object?> json) {
    const d = AppSettings();
    final language = json['locale'];
    return AppSettings(
      themeMode: _enumOf(ThemeMode.values, json['themeMode'], d.themeMode),
      locale: language is String && _languageCode.hasMatch(language)
          ? Locale(language)
          : d.locale,
      handedness:
          _legacyHandedness[json['handedness']] ??
          _enumOf(Handedness.values, json['handedness'], d.handedness),
      lowStockDefaultGrams: _intOf(
        json['lowStockDefaultGrams'],
        0,
        5000,
        d.lowStockDefaultGrams,
      ),
      ratingReminderMinutes: _intOf(
        json['ratingReminderMinutes'],
        0,
        _storedMaxReminderMinutes,
        d.ratingReminderMinutes,
      ),
      notifications: _boolOf(json['notifications'], d.notifications),
      timerHaptics: _boolOf(json['timerHaptics'], d.timerHaptics),
      timerSound: _boolOf(json['timerSound'], d.timerSound),
      timerKeepAwake: _boolOf(json['timerKeepAwake'], d.timerKeepAwake),
      guideVoice: _boolOf(json['guideVoice'], d.guideVoice),
      autoArchiveFinishedLots: _boolOf(
        json['autoArchiveFinishedLots'],
        d.autoArchiveFinishedLots,
      ),
      stockView: StockView.fromJson(json),
    );
  }

  /// Light, dark or follow the system.
  final ThemeMode themeMode;

  /// Forced UI language; `null` follows the system.
  final Locale? locale;

  /// Side of the screen for primary actions.
  final Handedness handedness;

  /// Default low-stock threshold for new bags, in grams (0-5000).
  final int lowStockDefaultGrams;

  /// Minutes after a brew before the rating reminder (1-60).
  final int ratingReminderMinutes;

  /// Master switch: false silences every notification the app sends.
  final bool notifications;

  /// The rating reminder delay in effect: 0 (off) while [notifications] is
  /// off, whatever [ratingReminderMinutes] says.
  int get activeReminderMinutes => notifications ? ratingReminderMinutes : 0;

  /// Vibrate on timer events.
  final bool timerHaptics;

  /// Play a sound on timer events.
  final bool timerSound;

  /// Keep the screen awake while the timer runs.
  final bool timerKeepAwake;

  /// Read guided recipe steps aloud with the phone's offline voice (R19).
  final bool guideVoice;

  /// Archive a bag automatically when it runs out (otherwise ask).
  final bool autoArchiveFinishedLots;

  /// Sort and filters of the Stock tab (flat `stock*` JSON keys).
  final StockView stockView;

  /// Returns a copy with the given fields replaced; pass `locale: null` to
  /// reset the language to the system one.
  AppSettings copyWith({
    ThemeMode? themeMode,
    Object? locale = _unset,
    Handedness? handedness,
    int? lowStockDefaultGrams,
    int? ratingReminderMinutes,
    bool? notifications,
    bool? timerHaptics,
    bool? timerSound,
    bool? timerKeepAwake,
    bool? guideVoice,
    bool? autoArchiveFinishedLots,
    StockView? stockView,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      locale: identical(locale, _unset) ? this.locale : locale as Locale?,
      handedness: handedness ?? this.handedness,
      lowStockDefaultGrams: lowStockDefaultGrams ?? this.lowStockDefaultGrams,
      ratingReminderMinutes:
          ratingReminderMinutes ?? this.ratingReminderMinutes,
      notifications: notifications ?? this.notifications,
      timerHaptics: timerHaptics ?? this.timerHaptics,
      timerSound: timerSound ?? this.timerSound,
      timerKeepAwake: timerKeepAwake ?? this.timerKeepAwake,
      guideVoice: guideVoice ?? this.guideVoice,
      autoArchiveFinishedLots:
          autoArchiveFinishedLots ?? this.autoArchiveFinishedLots,
      stockView: stockView ?? this.stockView,
    );
  }

  /// Flat JSON map (enums by name, locale as language code or `null`).
  Map<String, Object?> toJson() => {
    'themeMode': themeMode.name,
    'locale': locale?.languageCode,
    'handedness': handedness.name,
    'lowStockDefaultGrams': lowStockDefaultGrams,
    'ratingReminderMinutes': ratingReminderMinutes,
    'notifications': notifications,
    'timerHaptics': timerHaptics,
    'timerSound': timerSound,
    'timerKeepAwake': timerKeepAwake,
    'guideVoice': guideVoice,
    'autoArchiveFinishedLots': autoArchiveFinishedLots,
    ...stockView.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.themeMode == themeMode &&
      other.locale == locale &&
      other.handedness == handedness &&
      other.lowStockDefaultGrams == lowStockDefaultGrams &&
      other.ratingReminderMinutes == ratingReminderMinutes &&
      other.notifications == notifications &&
      other.timerHaptics == timerHaptics &&
      other.timerSound == timerSound &&
      other.timerKeepAwake == timerKeepAwake &&
      other.guideVoice == guideVoice &&
      other.autoArchiveFinishedLots == autoArchiveFinishedLots &&
      other.stockView == stockView;

  @override
  int get hashCode => Object.hash(
    themeMode,
    locale,
    handedness,
    lowStockDefaultGrams,
    ratingReminderMinutes,
    notifications,
    timerHaptics,
    timerSound,
    timerKeepAwake,
    guideVoice,
    autoArchiveFinishedLots,
    stockView,
  );
}

T _enumOf<T extends Enum>(List<T> values, Object? raw, T fallback) {
  for (final v in values) {
    if (v.name == raw) return v;
  }
  return fallback;
}

int _intOf(Object? raw, int min, int max, int fallback) =>
    raw is int && raw >= min && raw <= max ? raw : fallback;

bool _boolOf(Object? raw, bool fallback) => raw is bool ? raw : fallback;

/// Brings settings into their valid shape; the one rule shared by the
/// settings controller and the import normalizer. A locale the app doesn't
/// ship resets to `null` (follow the system); a reminder delay above the
/// maximum clamps to it; an old delay of 0 (which meant "off") becomes the
/// notifications switch off plus the default delay.
AppSettings normalizeSettings(AppSettings settings) {
  var next = settings;
  final locale = next.locale;
  if (locale != null &&
      !AppLocalizations.supportedLocales.any(
        (l) => l.languageCode == locale.languageCode,
      )) {
    next = next.copyWith(locale: null);
  }
  final minutes = next.ratingReminderMinutes;
  if (minutes < minRatingReminderMinutes) {
    next = next.copyWith(
      notifications: false,
      ratingReminderMinutes: defaultRatingReminderMinutes,
    );
  } else if (minutes > maxRatingReminderMinutes) {
    next = next.copyWith(ratingReminderMinutes: maxRatingReminderMinutes);
  }
  return next;
}
