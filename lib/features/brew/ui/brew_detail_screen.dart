import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/brew/brew_labels.dart';
import '../../../core/brew/brew_providers.dart';
import '../../../core/brew/brew_timing.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/equipment/brew_field.dart';
import '../../../core/equipment/brew_values_format.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/ui/confirm_dialog.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/tokens.dart';
import '../../../core/utils/durations.dart';

enum _BrewAction { delete }

/// Everything stored about one brew; edit from the FAB, delete from the menu.
class BrewDetailScreen extends ConsumerWidget {
  const BrewDetailScreen({required this.brewId, super.key});

  final String brewId;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final repo = ref.read(brewsRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showConfirmDialog(
      context: context,
      title: l10n.brewDeleteTitle,
      message: l10n.brewDeleteMessage,
      confirmLabel: l10n.commonDelete,
      destructive: true,
    );
    if (!confirmed) return;
    try {
      // The screen leaves when the row disappears (see build).
      await repo.delete(brewId);
    } on Exception {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.commonSaveError)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    ref.listen(brewEntryProvider(brewId), (_, next) {
      if (next.hasValue && next.value == null) leaveMissing(context);
    });
    final entry = ref.watch(brewEntryProvider(brewId)).value;
    if (entry == null) return Scaffold(appBar: AppBar());
    return Scaffold(
      appBar: AppBar(
        title: Text(methodLabel(l10n, entry.method)),
        actions: [
          PopupMenuButton<_BrewAction>(
            onSelected: (_) => _delete(context, ref),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _BrewAction.delete,
                child: Text(l10n.commonDelete),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Sizes.fabClearance),
        children: _rows(context, entry),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => context.push(AppRoutes.brewEdit(brewId)),
        icon: const Icon(Icons.edit_outlined),
        label: Text(l10n.brewEdit),
      ),
      floatingActionButtonLocation: ref.watch(handednessProvider).fabLocation,
    );
  }
}

Widget _tile(String label, String value, {VoidCallback? onTap}) => ListTile(
  title: Text(label),
  subtitle: Text(value),
  onTap: onTap,
  trailing: onTap == null ? null : const Icon(Icons.chevron_right),
);

String _time(int ms) => formatBrewDuration(Duration(milliseconds: ms));

/// Every stored value, also those the method no longer lists (B14).
List<Widget> _rows(BuildContext context, BrewEntry e) {
  final l10n = context.l10n;
  final locale = Localizations.localeOf(context).toString();
  final brew = e.brew;
  final timing = brew.timing;
  final ratio = brewEntryRatio(e);
  final coffee = e.coffee;
  final bloom = timing.bloomEndMs;
  final total = timing.totalMs;
  return [
    ListTile(
      title: Text(
        DateFormat.yMMMEd(locale).add_Hm().format(brew.brewedAt.toLocal()),
      ),
    ),
    if (coffee != null)
      _tile(
        l10n.brewLotField,
        coffee.name,
        onTap: () => context.push(AppRoutes.coffee(coffee.id)),
      ),
    for (final f in BrewField.values)
      if (brewFieldValueText(
            l10n,
            brew.values,
            f,
            grinderLabel: e.grinder?.name,
          )
          case final text?)
        _tile(brewFieldLabel(l10n, f), text),
    if (ratio != null)
      ListTile(title: Text(l10n.brewRatioLabel(brewRatioText(l10n, ratio)))),
    if (e.recipe != null) _tile(l10n.brewRecipe, e.recipe!.name),
    if (total != null) _tile(l10n.brewTotalTime, _time(total)),
    if (bloom != null) _tile(l10n.brewBloomEnd, _time(bloom)),
    if (timing.pourMs.isNotEmpty)
      _tile(
        l10n.brewPours,
        [
          for (final (i, ms) in timing.pourMs.indexed)
            l10n.brewPourAt(i + 1, _time(ms)),
        ].join('\n'),
      ),
    if (brew.notes != null) _tile(l10n.fieldNotes, brew.notes!),
  ];
}
