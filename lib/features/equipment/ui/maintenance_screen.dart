import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/repository_exceptions.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/grinder_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/maintenance/maintenance_math.dart';
import '../../../core/maintenance/maintenance_providers.dart';
import '../../../core/maintenance/maintenance_repository.dart';
import '../../../core/ui/entity_list_page.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/theme.dart';
import '../../../core/ui/waiting_page.dart';
import '../../../core/utils/mass_format.dart';

/// Lists the maintenance items, due ones first, with "Done today" (ADR-0057).
class MaintenanceScreen extends ConsumerWidget {
  const MaintenanceScreen({super.key});

  // The item may have been deleted meanwhile: nothing to restore then.
  Future<void> _undo(
    MaintenanceRepository repo,
    String id,
    DateTime previous,
  ) async {
    try {
      await repo.setLastDone(id, previous);
    } on NotFoundException {
      // Gone: the Undo is a no-op.
    }
  }

  /// "Done today" with an Undo SnackBar: the previous moment comes back.
  Future<void> _done(
    BuildContext context,
    WidgetRef ref,
    MaintenanceItem item,
  ) async {
    final l10n = context.l10n;
    final repo = ref.read(maintenanceRepositoryProvider);
    final previous = await repo.markDone(item.id);
    if (!context.mounted) return;
    snack(
      context,
      l10n.maintenanceDoneSnack(item.name),
      action: SnackBarAction(
        label: l10n.commonUndo,
        onPressed: () => unawaited(_undo(repo, item.id, previous)),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final statuses = ref.watch(maintenanceStatusesProvider);
    final grinders = {
      for (final g in ref.watch(grindersProvider).value ?? const <Grinder>[])
        g.id: g.name,
    };
    final repo = ref.read(maintenanceRepositoryProvider);

    EntityAction doneAction(MaintenanceItem item) => EntityAction(
      icon: Icons.check,
      label: l10n.maintenanceDoneToday,
      onSelected: (context) => _done(context, ref, item),
    );

    EntityRow rowOf(MaintenanceStatus s) {
      final item = s.item;
      final grinder = grinders[item.grinderId];
      final done = doneAction(item);
      return EntityRow(
        id: item.id,
        title: item.name,
        subtitle: [
          ?grinder,
          _everyLabel(l10n, locale, item),
          _stateLabel(l10n, s),
        ].join(' · '),
        progress: s.due ? 1 : s.progress,
        progressColor: _barColor(
          Theme.of(context),
          AppTheme.colorsOf(context),
          s,
        ),
        leading: Icon(
          item.grinderId == null ? Icons.build_outlined : grinderIcon,
        ),
        trailing: s.due
            ? Builder(
                builder: (context) => FilledButton.tonal(
                  onPressed: () => unawaited(runEntityAction(context, done)),
                  child: Text(l10n.maintenanceDoneToday),
                ),
              )
            : null,
        onTap: () => context.push(AppRoutes.maintenanceEdit(item.id)),
        actions: [
          done,
          EntityAction(
            icon: Icons.delete_outline,
            label: l10n.commonDelete,
            confirm: EntityConfirm(
              title: l10n.maintenanceDeleteTitle,
              confirmLabel: l10n.commonDelete,
              destructive: true,
            ),
            onSelected: (_) => repo.delete(item.id),
          ),
        ],
      );
    }

    return EntityListPage(
      title: l10n.settingsMaintenance,
      sections: statuses.value == null
          ? null
          : [
              EntitySection(rows: [for (final s in statuses.value!) rowOf(s)]),
            ],
      failed: statuses.loadFailed,
      emptyIcon: Icons.build_outlined,
      emptyTitle: l10n.maintenanceEmptyTitle,
      emptyMessage: l10n.maintenanceEmptyMessage,
      addLabel: l10n.maintenanceAdd,
      onAdd: () => context.push(AppRoutes.maintenanceNew),
    );
  }
}

/// Due: the warning amber (error red once overdue by days); else primary.
Color? _barColor(ThemeData theme, AppColors colors, MaintenanceStatus s) {
  if (!s.due) return null;
  return (s.daysLeft ?? 0) < 0 ? theme.colorScheme.error : colors.warning;
}

String _everyLabel(AppLocalizations l10n, String locale, MaintenanceItem item) {
  final days = item.intervalDays;
  if (days != null) return l10n.maintenanceEveryDays(days);
  return l10n.maintenanceEveryKg(_kg(locale, item.intervalGrams! / 1000));
}

String _stateLabel(AppLocalizations l10n, MaintenanceStatus s) {
  final left = s.daysLeft;
  if (left != null) {
    return left >= 0
        ? l10n.maintenanceDueIn(left)
        : l10n.maintenanceOverdue(-left);
  }
  return l10n.maintenanceGround(
    formatMass(l10n, s.groundGrams),
    l10n.unitKilogramsDecimal(s.item.intervalGrams! / 1000),
  );
}

/// A kilogram interval for "every {kg} kg": up to one decimal.
String _kg(String locale, double kg) => NumberFormat('0.#', locale).format(kg);
