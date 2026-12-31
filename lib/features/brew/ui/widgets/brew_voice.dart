import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/platform/speech.dart';
import '../../../../core/settings/settings_providers.dart';
import '../../../../core/ui/guide_voice_toggle.dart';
import '../../../../core/ui/snack.dart';
import '../timer/brew_timer.dart';
import '../timer/guide_voice.dart';

/// The voice coach of the brew form on [context]'s screen. The strings are
/// read when a step is due, the "lost" SnackBar only while it is mounted.
GuideVoice brewGuideVoice(BuildContext context, WidgetRef ref) => GuideVoice(
  speech: ref.read(speechProvider),
  settings: () => ref.read(settingsProvider),
  l10n: () => context.l10n,
  onLost: (_) {
    if (context.mounted) snack(context, context.l10n.guideVoiceUnavailable);
  },
);

/// The speaker button of the form's app bar: turning the voice on makes the
/// coach forget a past failure; either way it follows [timer] again.
Widget brewVoiceButton(GuideVoice voice, BrewTimer timer) => GuideVoiceButton(
  onChanged: (on) {
    if (on) voice.forget();
    unawaited(voice.update(timer));
  },
);
