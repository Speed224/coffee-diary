import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import '../sync/source_tag.dart';
import '../sync/sync_targets.dart';
import '../ui/choice_sheet.dart';
import '../ui/picker_field.dart';
import 'catalog_kind.dart';
import 'catalog_labels.dart';
import 'catalog_providers.dart';

/// How a [CatalogField] looks.
enum CatalogFieldStyle {
  /// A text-field look with the label floating above the value.
  field,

  /// A pill: the value (outlined), or "+ Kind" while empty.
  chip,

  /// Like [chip], filled with ink when it has a value (the headline value of
  /// an origin card, the species).
  inkChip,
}

/// A picker for catalog values of one [kind]; opens a searchable sheet.
class CatalogField extends ConsumerWidget {
  /// Single-valued kinds use a radio sheet, multi-valued ones checkboxes.
  const CatalogField({
    required this.kind,
    required this.selectedIds,
    required this.onChanged,
    this.style = CatalogFieldStyle.field,
    super.key,
  });

  /// The look: a field, or a compact chip (R20 origin cards).
  final CatalogFieldStyle style;

  /// Which catalog to pick from.
  final CatalogKind kind;

  /// Ids of the chosen items (at most one for single-valued kinds).
  final List<String> selectedIds;

  /// Called with the new ids when the sheet closes with a different set.
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final items = sortCatalog(
      ref.watch(catalogItemsProvider(kind)).value ?? const [],
      l10n,
    );
    final selected = [
      for (final i in items)
        if (selectedIds.contains(i.id)) i,
    ];
    final value = selected.isEmpty
        ? null
        : selected.map((i) => catalogLabel(l10n, i)).join(', ');
    final title = catalogKindTitle(l10n, kind);
    final sourceTag = watchSourceTags(context, ref, catalogTargetKey(kind));
    Widget? tag(CatalogItem? i) =>
        i == null || i.builtInKey != null ? null : sourceTag(i.id);

    Future<void> open() async {
      final repo = ref.read(catalogRepositoryProvider);
      Future<CatalogItem> create(String text) => repo.createCustom(kind, text);
      final grouped = kind.builtInParents.isNotEmpty;
      if (kind.multiple) {
        final picked = await showMultiChoiceSheet<CatalogItem>(
          context: context,
          title: title,
          options: items,
          selected: selected,
          labelOf: (i) => catalogLabel(l10n, i),
          searchable: true,
          onCreate: create,
          tagOf: tag,
          groupOf: grouped ? (i) => catalogGroupLabel(l10n, i) : null,
        );
        final ids = [for (final i in picked) i.id];
        // Closing without a change is not an edit (no dirty flag, no rebuild).
        if (!_sameSet(ids, selectedIds)) onChanged(ids);
      } else {
        final picked = await showChoiceSheet<CatalogItem?>(
          context: context,
          title: title,
          options: [null, ...items],
          selected: selected.isEmpty ? null : selected.first,
          labelOf: (i) => i == null ? l10n.commonNotSet : catalogLabel(l10n, i),
          searchable: true,
          onCreate: create,
          tagOf: tag,
          groupOf: grouped
              ? (i) => i == null ? null : catalogGroupLabel(l10n, i)
              : null,
        );
        if (picked != null) {
          onChanged([if (picked.value != null) picked.value!.id]);
        }
      }
    }

    if (style != CatalogFieldStyle.field) {
      return _CatalogChip(
        label: value ?? '+ $title',
        filled: value != null && style == CatalogFieldStyle.inkChip,
        empty: value == null,
        semanticLabel: value == null ? title : '$title: $value',
        onTap: open,
      );
    }
    return PickerField(
      label: title,
      value: value,
      onTap: open,
      onClear: selected.isEmpty ? null : () => onChanged(const []),
    );
  }
}

bool _sameSet(List<String> a, List<String> b) =>
    a.length == b.length && a.toSet().containsAll(b);

class _CatalogChip extends StatelessWidget {
  const _CatalogChip({
    required this.label,
    required this.filled,
    required this.empty,
    required this.semanticLabel,
    required this.onTap,
  });

  final String label;
  final bool filled;
  final bool empty;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelLarge;
    return Semantics(
      label: semanticLabel,
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: ActionChip(
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        onPressed: onTap,
        // Ink on both themes; the label keeps full contrast.
        backgroundColor: filled ? scheme.inverseSurface : null,
        side: filled ? BorderSide.none : null,
        labelStyle: style?.copyWith(
          color: filled
              ? scheme.onInverseSurface
              : (empty ? scheme.onSurfaceVariant : scheme.onSurface),
        ),
      ),
    );
  }
}
