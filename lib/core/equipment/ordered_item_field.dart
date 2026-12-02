import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/choice_sheet.dart';
import '../ui/picker_field.dart';
import 'equipment_order.dart';
import 'ordered_item.dart';

/// An optional picker of an [OrderedItem] (grinder, water) with search and
/// create-on-the-spot (ADR-0039).
///
/// The sheet lists the active items plus the current one, even when archived,
/// in the user's order; "Not set" clears the choice.
class OrderedItemField<T extends OrderedItem> extends StatelessWidget {
  /// Creates the picker; [onChanged] gets the new id, or null for "Not set".
  const OrderedItemField({
    required this.label,
    required this.items,
    required this.selectedId,
    required this.onChanged,
    required this.onCreate,
    this.subtitleOf,
    this.tagOf,
    super.key,
  });

  /// Field label and sheet title.
  final String label;

  /// Every item, archived included (unsorted).
  final List<T> items;

  /// The chosen item id.
  final String? selectedId;

  /// Called after the sheet closes with a choice.
  final ValueChanged<String?> onChanged;

  /// Creates an item named by the search text and returns it.
  final Future<T> Function(String name) onCreate;

  /// A second line under an item in the sheet (null = none).
  final String? Function(T item)? subtitleOf;

  /// The source tag of an option (ADR-0043); none when null.
  final Widget? Function(T item)? tagOf;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final current = items.where((g) => g.id == selectedId).firstOrNull;
    final active = sortByUserOrder([
      for (final g in items)
        if (!g.archived || g.id == selectedId) g,
    ]);

    Future<void> open() async {
      final picked = await showChoiceSheet<T?>(
        context: context,
        title: label,
        options: [null, ...active],
        selected: current,
        labelOf: (g) => g?.name ?? l10n.commonNotSet,
        subtitleOf: switch (subtitleOf) {
          final of? => (g) => g == null ? null : of(g),
          null => null,
        },
        tagOf: switch (tagOf) {
          final of? => (g) => g == null ? null : of(g),
          null => null,
        },
        searchable: true,
        onCreate: onCreate,
      );
      if (picked != null) onChanged(picked.value?.id);
    }

    return PickerField(
      label: label,
      value: current?.name,
      onTap: open,
      onClear: current == null ? null : () => onChanged(null),
    );
  }
}
