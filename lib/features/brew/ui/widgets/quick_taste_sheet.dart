import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/brew_providers.dart';
import '../../../../core/brew/cup_taste.dart';
import '../../../../core/db/repository_exceptions.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/choice_sheet.dart';

/// "How was it?": one tap on the strongest sensation of brew [brewId]
/// (ADR-0061). Saved through the brews repository; dismissing saves nothing.
/// "Not set" is offered first only while a taste is set ([current]).
Future<void> showQuickTasteSheet(
  BuildContext context,
  WidgetRef ref, {
  required String brewId,
  CupTaste? current,
}) async {
  final l10n = context.l10n;
  final picked = await showChoiceSheet<CupTaste?>(
    context: context,
    title: l10n.quickTasteTitle,
    options: [if (current != null) null, ...CupTaste.values],
    selected: current,
    labelOf: (t) =>
        t == null ? l10n.quickTasteNone : l10n.quickTasteLabel(t.name),
    subtitleOf: (t) => t == null ? null : l10n.quickTasteHint(t.name),
  );
  if (picked == null) return;
  try {
    await ref.read(brewsRepositoryProvider).setQuickTaste(brewId, picked.value);
  } on NotFoundException {
    // The brew was deleted meanwhile: nothing to save.
  }
}
