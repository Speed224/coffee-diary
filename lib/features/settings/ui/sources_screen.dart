import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/sync/sync_button.dart';
import '../../../core/sync/sync_ids.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/sync/sync_report_sheet.dart';
import '../../../core/ui/entity_list_page.dart';
import '../../../core/ui/help_hint.dart';

/// The host and path of a source address, without the scheme.
String sourceDisplayUrl(String baseUrl) {
  final uri = Uri.parse(baseUrl);
  return '${uri.host}${uri.path}';
}

/// "Last sync 2 Dec 2026" / "Never synced" for [source].
String sourceLastSyncText(
  AppLocalizations l10n,
  String locale,
  SyncSource source,
) => switch (source.lastSyncedAt) {
  final at? => l10n.sourceLastSync(
    DateFormat.yMMMd(locale).format(at.toLocal()),
  ),
  null => l10n.sourceNeverSynced,
};

/// The Settings subtitle of the sources: the enabled ones and when they
/// last synced ("Coffee Diary · Last sync 2 Dec 2026"), or "Off".
String? sourcesSummary(
  AppLocalizations l10n,
  String locale,
  List<SyncSource>? sources,
) {
  if (sources == null) return null;
  final on = [
    for (final s in sources)
      if (s.enabled) s,
  ];
  if (on.isEmpty) return l10n.sourcesAllOff;
  final latest = on.reduce(
    (a, b) => (b.lastSyncedAt?.isAfter(a.lastSyncedAt ?? DateTime(0)) ?? false)
        ? b
        : a,
  );
  return '${on.map((s) => s.name).join(', ')} · '
      '${sourceLastSyncText(l10n, locale, latest)}';
}

/// The online sources (ADR-0043): add, edit, turn on/off, remove. Editing a
/// source never connects; the Sync button here syncs every list.
class SourcesScreen extends ConsumerWidget {
  const SourcesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final sources = ref.watch(syncSourcesProvider);
    final counts = ref.watch(syncLinkedCountsProvider).value ?? const {};
    final list = sources.value;
    final repo = ref.read(syncRepositoryProvider);
    final defaultMissing =
        list != null && !list.any((s) => s.id == defaultSourceId);
    return EntityListPage(
      title: l10n.sourcesTitle,
      actions: [
        const SyncButton(),
        HelpButton(
          tooltip: l10n.syncHelp,
          onPressed: () => showSyncHelp(context),
        ),
        if (defaultMissing)
          IconButton(
            icon: const Icon(Icons.settings_backup_restore),
            tooltip: l10n.sourcesAddDefault,
            onPressed: repo.addDefaultSource,
          ),
      ],
      sections: list == null
          ? null
          : [
              EntitySection(
                rows: [
                  for (final s in list)
                    EntityRow(
                      id: s.id,
                      title: s.name,
                      subtitle:
                          '${sourceDisplayUrl(s.baseUrl)}\n'
                          '${s.enabled ? sourceLastSyncText(l10n, locale, s) : l10n.sourceOff}',
                      icon: Icons.cloud_download_outlined,
                      trailing: Switch(
                        value: s.enabled,
                        onChanged: (on) => repo.setEnabled(s.id, on),
                      ),
                      onTap: () => context.push(AppRoutes.sourceEdit(s.id)),
                      actions: [
                        EntityAction(
                          icon: Icons.edit_outlined,
                          label: l10n.sourceEdit,
                          onSelected: (context) =>
                              context.push(AppRoutes.sourceEdit(s.id)),
                        ),
                        EntityAction(
                          icon: Icons.delete_outline,
                          label: l10n.sourceRemove,
                          confirm: EntityConfirm(
                            title: l10n.sourceRemoveTitle(s.name),
                            message: l10n.sourceRemoveBody(counts[s.id] ?? 0),
                            confirmLabel: l10n.sourceRemove,
                            destructive: true,
                          ),
                          onSelected: (_) => repo.removeSource(s.id),
                        ),
                      ],
                    ),
                ],
              ),
            ],
      failed: sources.hasError,
      emptyIcon: Icons.cloud_off_outlined,
      emptyTitle: l10n.sourcesTitle,
      addLabel: l10n.sourcesAdd,
      onAdd: () => context.push(AppRoutes.sourceNew),
    );
  }
}
