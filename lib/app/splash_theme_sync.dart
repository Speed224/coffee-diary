import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/platform/screen_channel.dart';
import '../core/settings/settings_providers.dart';

/// Sends the theme setting to the native splash whenever it changes; the app
/// root watches it.
final splashThemeSyncProvider = Provider<void>((ref) {
  final mode = ref.watch(settingsProvider.select((s) => s.themeMode));
  unawaited(ref.read(screenChannelProvider).setSplashTheme(mode));
});
