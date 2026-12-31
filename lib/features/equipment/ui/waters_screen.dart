import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/ordered_sections.dart';
import '../../../core/equipment/water_judgement.dart';
import '../../../core/equipment/water_labels.dart';
import '../../../core/equipment/water_values.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/sync/source_tag.dart';
import '../../../core/sync/sync_button.dart';
import '../../../core/ui/entity_list_page.dart';
import '../../../core/ui/help_hint.dart';
import '../../../core/ui/status_chip.dart';
import '../../../core/ui/waiting_page.dart';
import 'water_judgement_sheet.dart';

/// Lists the waters in the user's order (drag or Move up/down), archived
/// ones in their own section (ADR-0039).
class WatersScreen extends ConsumerWidget {
  const WatersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final waters = ref.watch(watersProvider);
    final all = waters.value;
    final tag = watchSourceTags(context, ref, 'waters');
    return EntityListPage(
      title: l10n.equipmentWaters,
      actions: [
        const SyncButton(targets: {'waters'}),
        // The same "?" as inside each water (owner, R9).
        HelpButton(
          tooltip: l10n.watersJudgeHelp,
          onPressed: () => showWaterJudgementSheet(context, null),
        ),
      ],
      sections: all == null
          ? null
          : orderedSections(
              items: all,
              repository: ref.read(watersRepositoryProvider),
              rowOf: (w, actions) => EntityRow(
                id: w.id,
                title: w.name,
                subtitle: waterSubtitle(l10n, locale, w),
                subtitleOneLine: true,
                leading: const Icon(waterIcon),
                tag: tag(w.id),
                trailing: switch (judgeWater(w.values).verdict) {
                  final v? => StatusChip(
                    dense: true,
                    label: waterVerdictShortLabel(l10n, v),
                    tone: waterVerdictTone(v),
                  ),
                  null => null,
                },
                onTap: () => context.push(AppRoutes.waterEdit(w.id)),
                actions: actions,
              ),
              archivedTitle: l10n.watersArchived,
              deleteTitle: l10n.waterDeleteTitle,
              l10n: l10n,
            ),
      failed: waters.loadFailed,
      emptyIcon: waterIcon,
      emptyTitle: l10n.watersEmptyTitle,
      emptyMessage: '${l10n.watersEmptyMessage}\n${l10n.emptySyncHint}',
      addLabel: l10n.waterAdd,
      onAdd: () => context.push(AppRoutes.waterNew),
      inUseMessage: l10n.waterInUse,
    );
  }
}
