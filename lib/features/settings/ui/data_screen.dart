import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/backup/backup_providers.dart';
import '../../../core/backup/backup_state.dart';
import '../../../core/export/export_providers.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/action_tile.dart';
import '../../../core/ui/section_header.dart';
import 'backup_location_section.dart';
import 'data_actions.dart';
import 'reset_flow.dart';

/// Backup and export: export files, restore a backup, automatic backup,
/// reset the local data.
class DataScreen extends ConsumerWidget {
  /// Creates the screen.
  const DataScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final state = ref.watch(backupStateProvider).value ?? const BackupState();
    final snapshot = ref.watch(importSnapshotDateProvider).value;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.dataTitle)),
      body: ListView(
        children: [
          SectionHeader(l10n.dataSectionExport),
          ActionTile(
            icon: Icons.archive_outlined,
            title: l10n.dataExportBackup,
            subtitle: l10n.dataExportBackupHint,
            onTap: () => exportData(context, ref, csv: false),
          ),
          ActionTile(
            icon: Icons.table_chart_outlined,
            title: l10n.dataExportCsv,
            subtitle: l10n.dataExportCsvHint,
            onTap: () => exportData(context, ref, csv: true),
          ),
          SectionHeader(l10n.dataSectionRestore),
          ActionTile(
            icon: Icons.unarchive_outlined,
            title: l10n.dataImport,
            subtitle: l10n.dataImportHint,
            onTap: () => importBackup(context, ref),
          ),
          if (snapshot != null)
            ActionTile(
              icon: Icons.undo,
              title: l10n.dataUndoImport,
              subtitle: l10n.dataUndoImportHint(
                DateFormat.yMMMd(locale).add_Hm().format(snapshot),
              ),
              onTap: () => unawaited(
                confirmUndo(
                  context,
                  date: DateFormat.yMMMd(locale).add_Hm().format(snapshot),
                ),
              ),
            ),
          ...backupSection(context, ref, state, locale),
          ...resetSection(context, ref),
        ],
      ),
    );
  }
}
