import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/export/export_providers.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/recovery/set_aside.dart';
import '../../../core/ui/action_tile.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/share_or_save.dart';
import '../../../core/ui/snack.dart';

/// The diaries the recovery screen set aside (ADR-0064), first on the data
/// page; nothing when there are none.
List<Widget> setAsideSection(
  BuildContext context,
  WidgetRef ref,
  String locale,
) {
  final l10n = context.l10n;
  return [
    for (final diary
        in ref.watch(setAsideProvider).value ?? const <SetAsideDiary>[]) ...[
      SectionHeader(l10n.setAsideTitle),
      ActionTile(
        icon: Icons.save_alt,
        title: l10n.resetSaveCopy,
        subtitle: l10n.setAsideSaveHint(
          DateFormat.yMMMd(locale).format(diary.at),
        ),
        onTap: () => copyDiaryFiles(
          context,
          ref,
          title: l10n.resetSaveCopy,
          pack: (target) => packDiary(diary.dir, target),
        ),
      ),
      ActionTile(
        icon: Icons.delete_outline,
        title: l10n.commonDelete,
        subtitle: l10n.setAsideDeleteHint,
        onTap: () => _delete(context, ref, diary),
      ),
    ],
  ];
}

Future<void> _delete(
  BuildContext context,
  WidgetRef ref,
  SetAsideDiary diary,
) async {
  final l10n = context.l10n;
  final ok = await showConfirmDialog(
    context: context,
    title: l10n.setAsideDeleteTitle,
    message: l10n.setAsideDeleteMessage,
    confirmLabel: l10n.commonDelete,
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  final container = ProviderScope.containerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    await diary.delete();
  } on Exception {
    snackOn(messenger, l10n.resetFailed);
  }
  container.invalidate(setAsideProvider);
}
