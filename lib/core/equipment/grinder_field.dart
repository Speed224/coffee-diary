import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import '../ui/choice_sheet.dart';
import '../ui/picker_field.dart';
import 'brew_field.dart';
import 'equipment_providers.dart';
import 'grinders_repository.dart';
import 'method_labels.dart';

/// An optional grinder picker with search and create-on-the-spot.
///
/// The sheet lists the active grinders plus the current one, even when
/// archived, sorted by name; "Not set" clears the choice.
class GrinderField extends ConsumerWidget {
  /// Creates the picker; [onChanged] gets the new id, or null for "Not set".
  const GrinderField({
    required this.selectedId,
    required this.onChanged,
    super.key,
  });

  /// The chosen grinder id.
  final String? selectedId;

  /// Called after the sheet closes with a choice.
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final all = ref.watch(grindersProvider).value ?? const <Grinder>[];
    final current = all.where((g) => g.id == selectedId).firstOrNull;
    final active = sortGrinders([
      for (final g in all)
        if (!g.archived || g.id == selectedId) g,
    ]);

    Future<void> open() async {
      final repo = ref.read(grindersRepositoryProvider);
      final picked = await showChoiceSheet<Grinder?>(
        context: context,
        title: brewFieldLabel(l10n, BrewField.grinder),
        options: [null, ...active],
        selected: current,
        labelOf: (g) => g?.name ?? l10n.commonNotSet,
        searchable: true,
        onCreate: (text) => repo.create(GrinderDraft(name: text)),
      );
      if (picked != null) onChanged(picked.value?.id);
    }

    return PickerField(
      label: brewFieldLabel(l10n, BrewField.grinder),
      value: current?.name,
      onTap: open,
      onClear: current == null ? null : () => onChanged(null),
    );
  }
}

/// The icon used for grinders everywhere.
const IconData grinderIcon = Icons.grain_outlined;

/// Sorts [grinders] by lower-cased name.
List<Grinder> sortGrinders(List<Grinder> grinders) =>
    [...grinders]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
