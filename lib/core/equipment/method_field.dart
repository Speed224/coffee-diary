import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import '../sync/source_tag.dart';
import '../ui/choice_sheet.dart';
import '../ui/picker_field.dart';
import 'brew_method_config.dart';
import 'equipment_providers.dart';
import 'method_icon_view.dart';
import 'method_labels.dart';

/// A required picker for the brew method (recipe and brew forms).
///
/// The sheet lists the visible methods plus the current one, even when hidden,
/// and has no "Not set" option, in the user's order (ADR-0038).
class MethodField extends ConsumerWidget {
  /// Creates the picker; [onChanged] gets the chosen method id.
  const MethodField({
    required this.selectedId,
    required this.onChanged,
    this.enabled = true,
    super.key,
  });

  /// The chosen method id, or null when none yet.
  final String? selectedId;

  /// Called after the sheet closes with a choice.
  final ValueChanged<String> onChanged;

  /// False locks the field (e.g. while the brew timer runs).
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final all = ref.watch(brewMethodsProvider).value ?? const <BrewMethod>[];
    final current = all.where((m) => m.id == selectedId).firstOrNull;
    final options = sortMethods([
      for (final m in all)
        if (!m.archived || m.id == selectedId) m,
    ], l10n);
    String label(BrewMethod m) => methodLabel(l10n, m);
    Widget icon(BrewMethod m) => MethodIconView(m.methodIcon);
    final sourceTag = watchSourceTags(context, ref, 'methods');
    Widget? tag(BrewMethod m) => m.builtInKey == null ? sourceTag(m.id) : null;

    Future<void> open() async {
      final title = l10n.fieldMethod;
      final picked = current == null
          ? await showPickSheet<BrewMethod>(
              context: context,
              title: title,
              options: options,
              labelOf: label,
              leadingOf: icon,
              tagOf: tag,
            )
          : await showChoiceSheet<BrewMethod>(
              context: context,
              title: title,
              options: options,
              selected: current,
              labelOf: label,
              leadingOf: icon,
              tagOf: tag,
            );
      if (picked != null) onChanged(picked.value.id);
    }

    return PickerField(
      label: l10n.fieldMethod,
      value: current == null ? null : label(current),
      onTap: open,
      enabled: enabled,
    );
  }
}
