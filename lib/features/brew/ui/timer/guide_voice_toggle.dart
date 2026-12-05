import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/platform/speech.dart';
import '../../../../core/settings/settings_providers.dart';
import '../../../../core/ui/snack.dart';

/// Turns the voice coach [on] or off and saves the setting (BT14, BT18).
///
/// Turning it on first asks the phone for an offline voice in the app
/// language; without one the switch stays off and a SnackBar says why, with
/// the system text-to-speech settings on Android. Shared by the guided
/// screen's speaker button and the Settings switch.
///
/// With [releaseAfterCheck] (the Settings switch: no [GuideVoice] is running)
/// the engine is freed once the availability check is done.
Future<void> setGuideVoice(
  BuildContext context,
  WidgetRef ref, {
  required bool on,
  bool releaseAfterCheck = false,
}) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final speech = ref.read(speechProvider);
  final settings = ref.read(settingsProvider.notifier);
  if (on) {
    final status = await speech.prepare(l10n.localeName);
    if (releaseAfterCheck) await speech.release();
    if (status != SpeechStatus.ready) {
      snackOn(
        messenger,
        status == SpeechStatus.noVoice
            ? l10n.guideVoiceMissing(l10n.localeName)
            : l10n.guideVoiceUnavailable,
        action: defaultTargetPlatform == TargetPlatform.android
            ? SnackBarAction(
                label: l10n.guideVoiceSettings,
                onPressed: () => speech.openSettings(),
              )
            : null,
      );
      return;
    }
  } else {
    await speech.stop();
  }
  try {
    await settings.change((x) => x.copyWith(guideVoice: on));
  } on Exception {
    snackOn(messenger, l10n.settingsSaveError);
  }
}

/// The speaker toggle in the app bar of a guided brew (BT14).
class GuideVoiceButton extends ConsumerWidget {
  /// Creates the button; [onChanged] runs after the switch was saved.
  const GuideVoiceButton({this.onChanged, super.key});

  /// Called after the setting changed, with the new value.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final on = ref.watch(settingsProvider.select((s) => s.guideVoice));
    return IconButton(
      tooltip: on ? l10n.guideVoiceOn : l10n.guideVoiceOff,
      icon: Icon(on ? Icons.volume_up : Icons.volume_off),
      onPressed: () async {
        await setGuideVoice(context, ref, on: !on);
        if (!context.mounted) return;
        onChanged?.call(ref.read(settingsProvider).guideVoice);
      },
    );
  }
}
